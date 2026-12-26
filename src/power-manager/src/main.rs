//! Halcyon Auto power manager.
//!
//! Wakes every 15 s (or immediately when a second instance pings the lock socket, or when the charger is plugged / unplugged: a kernel uevent), works out the
//! right power mode from AC state, temperature, CPU/GPU load, input activity and what is on screen,
//! and applies it: power-profiles-daemon profile, Hyprland refresh rate, NVIDIA runtime PM and the
//! gaming tweaks. The current mode is published to `$XDG_RUNTIME_DIR/power-manager.state` for the island.
//!
//! Design notes (why it is cheap):
//!   * one thread, one `poll(2)` sleep that also watches the IPC socket and a signalfd
//!   * sysfs paths (AC, temperature) are discovered once and cached, not rescanned every poll
//!   * `/proc/stat` is only read for its first line; all small reads use stack buffers
//!   * Hyprland JSON is scanned in place (no parser, no allocation per field) and only queried
//!     when the answer can still change the decision
//!   * child processes (`powerprofilesctl`, `nvidia-smi`) are spawned only when really needed
//!   * only dependency is `libc`

use std::collections::HashMap;
use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::os::fd::{AsRawFd, RawFd};
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

// ---------------------------------------------------------------------------------------------
// Tunables
// ---------------------------------------------------------------------------------------------


const THERMAL_THROTTLE_TEMP: f64 = 85.0;
const GAMING_THROTTLE_TEMP: f64 = 92.0;
const THERMAL_RECOVER_TEMP: f64 = 78.0;
const THERMAL_PROFILE: &str = "balanced";

// Load-sensing: jump to performance when busy, settle to power-saver when idle.
// Calibrated on this machine: idle ~19% CPU / 0% GPU, LLM generation ~48% / 24%.
const CPU_HEAVY_PCT: f64 = 40.0;
const CPU_IDLE_PCT: f64 = 25.0;
const GPU_HEAVY_PCT: f64 = 20.0;
const GPU_IDLE_PCT: f64 = 5.0;

/// Consecutive quiet polls before dropping to Idle (~2 min).
const IDLE_POLLS_REQUIRED: u32 = 8;
/// Consecutive busy polls on AC before going to performance (~30 s), so one short spike changes nothing.
const HEAVY_POLLS_REQUIRED: u32 = 2;
/// After heavy load ends on AC, stay in performance this many more polls (~2 min) so a short pause between two bursts does not flap the profile.
const PERF_HOLD_POLLS: u32 = 8;
/// A charger reading that differs from the last one is read again after this long before it is believed.
/// For this long after plugging / unplugging, a profile changed by something else is the firmware or a system service
/// reacting to the charger, not you: Auto sets its own again and does not step aside.
/// Re-enumerate input devices every N polls (~5 min) so hot-plugged mice/keyboards are picked up.
const RESCAN_POLLS: u32 = 20;
/// Ignore CPU deltas covering fewer than this many jiffies (an early wake-up would give noisy percentages).
const MIN_CPU_TICKS: u64 = 100;
/// nvidia-smi costs ~0.2 s of CPU per start: ask every Nth poll and reuse the answer.
const GPU_QUERY_EVERY: u32 = 3;


const GAMEMODE_FLAG: &str = "/dev/shm/halcyon-gamemode";
const DIM_FLAG: &str = "/dev/shm/halcyon-dim";


// ---------------------------------------------------------------------------------------------
// Modes
// ---------------------------------------------------------------------------------------------

#[derive(PartialEq, Clone, Copy, Debug)]
enum PowerMode {
    Battery,
    ACBalanced,
    ACPerformance,
    Idle,
    Gaming,
    /// Gamemoded says a game runs, but the charger is out and Gaming mode was not asked for by hand: balanced, not performance.
    GamingBattery,
    Thermal,
    /// On battery and low (or critical): the saver profile and the low refresh rate, whatever else is going on.
    LowBattery,
}

impl PowerMode {
    /// Short name the island shows next to "auto".
    fn name(self) -> &'static str {
        match self {
            PowerMode::Battery => "battery",
            PowerMode::ACBalanced => "ac-balanced",
            PowerMode::ACPerformance => "ac-performance",
            PowerMode::Idle => "idle",
            PowerMode::Gaming => "gaming",
            PowerMode::GamingBattery => "gaming-battery",
            PowerMode::Thermal => "thermal",
            PowerMode::LowBattery => "low-battery",
        }
    }

    /// The power-profiles-daemon profile this mode asserts.
    fn profile(self, ac: bool) -> &'static str {
        match self {
            PowerMode::Battery | PowerMode::LowBattery => "power-saver",
            // on the charger an idle pause stays balanced: saver <-> balanced on every touch of the mouse was the flapping
            PowerMode::Idle => {
                if ac {
                    "balanced"
                } else {
                    "power-saver"
                }
            }
            PowerMode::ACBalanced | PowerMode::GamingBattery => "balanced",
            PowerMode::ACPerformance | PowerMode::Gaming => "performance",
            PowerMode::Thermal => {
                if ac {
                    THERMAL_PROFILE
                } else {
                    "power-saver"
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Settings: ~/.config/Halcyon/power.conf
// ---------------------------------------------------------------------------------------------

/// Every number that used to be a constant, now a setting. The defaults are the old constants, so with no file nothing changes.
/// The file is `key = value` lines (`#` starts a comment) and is read again, without a restart, whenever it changes.
#[derive(Clone, Debug, PartialEq)]
struct Config {
    thermal_throttle: f64,
    gaming_throttle: f64,
    thermal_recover: f64,
    cpu_heavy: f64,
    cpu_idle: f64,
    gpu_heavy: f64,
    gpu_idle: f64,
    /// quiet polls (15 s each) before Idle
    idle_polls: u32,
    heavy_polls: u32,
    perf_hold_polls: u32,
    /// battery percentage that starts the low-battery saver, and the one that warns "critical"; 0 turns the saver off
    low_battery: u32,
    critical_battery: u32,
    /// seconds between two looks at the machine
    poll_seconds: u32,
    /// how long a charger change is waited out before it is believed, and how long after one a changed profile is still "ours"
    ac_confirm_ms: u32,
    ac_grace_s: u32,
    /// "" = the internal panel (or the first screen); a name like eDP-1 picks another
    monitor: String,
    /// refresh rates in Hz for the two states; 0 = the highest the panel offers / 60, or the lowest if it has no 60
    refresh_high: u32,
    refresh_low: u32,
    /// programs to freeze on battery when idle (names as `ps` shows them); none unless you list them
    pause_apps: Vec<String>,
    /// window classes that count as heavy work (a part of the class is enough)
    heavy_classes: Vec<String>,
    /// stop charging at this percentage to spare the battery (50..100; 100 puts the limit back to none); 0 = leave it alone
    charge_limit: u32,
    /// learn from how the machine is used and adjust the numbers above (and the heavy-window list) by itself
    adaptive: bool,
}

impl Default for Config {
    fn default() -> Self {
        Config {
            thermal_throttle: THERMAL_THROTTLE_TEMP,
            gaming_throttle: GAMING_THROTTLE_TEMP,
            thermal_recover: THERMAL_RECOVER_TEMP,
            cpu_heavy: CPU_HEAVY_PCT,
            cpu_idle: CPU_IDLE_PCT,
            gpu_heavy: GPU_HEAVY_PCT,
            gpu_idle: GPU_IDLE_PCT,
            idle_polls: IDLE_POLLS_REQUIRED,
            heavy_polls: HEAVY_POLLS_REQUIRED,
            perf_hold_polls: PERF_HOLD_POLLS,
            low_battery: 20,
            critical_battery: 8,
            poll_seconds: 15,
            ac_confirm_ms: 2000,
            ac_grace_s: 40,
            monitor: String::new(),
            refresh_high: 0,
            refresh_low: 0,
            pause_apps: Vec::new(),
            charge_limit: 0,
            adaptive: true,
            heavy_classes: ["steam_app", "gamescope", "Lutris", "heroic", "Minecraft", "Blender"].iter().map(|s| s.to_string()).collect(),
        }
    }
}

impl Config {
    /// Parse the text of a config file over the defaults. A bad line is skipped, a number outside a sane range is ignored:
    /// a typo can never push the machine into a nonsense state.
    fn parse(text: &str) -> Config {
        let mut c = Config::default();
        for line in text.lines() {
            let line = line.split('#').next().unwrap_or("").trim();
            let Some((k, v)) = line.split_once('=') else { continue };
            let (k, v) = (k.trim(), v.trim());
            let list = || v.split(',').map(|x| x.trim().to_string()).filter(|x| !x.is_empty()).collect::<Vec<_>>();
            match k {
                "monitor" => {
                    c.monitor = v.to_string();
                    continue;
                }
                "pause_apps" => {
                    c.pause_apps = list();
                    continue;
                }
                "heavy_classes" => {
                    c.heavy_classes = list();
                    continue;
                }
                _ => {}
            }
            let Ok(n) = v.parse::<f64>() else { continue };
            let pct = (0.0..=100.0).contains(&n);
            let temp = (40.0..=110.0).contains(&n);
            let polls = (1.0..=240.0).contains(&n);
            match k {
                "thermal_throttle" if temp => c.thermal_throttle = n,
                "gaming_throttle" if temp => c.gaming_throttle = n,
                "thermal_recover" if temp => c.thermal_recover = n,
                "cpu_heavy" if pct => c.cpu_heavy = n,
                "cpu_idle" if pct => c.cpu_idle = n,
                "gpu_heavy" if pct => c.gpu_heavy = n,
                "gpu_idle" if pct => c.gpu_idle = n,
                "idle_polls" if polls => c.idle_polls = n as u32,
                "heavy_polls" if polls => c.heavy_polls = n as u32,
                "perf_hold_polls" if polls => c.perf_hold_polls = n as u32,
                "low_battery" if pct => c.low_battery = n as u32,
                "critical_battery" if pct => c.critical_battery = n as u32,
                "adaptive" if n == 0.0 || n == 1.0 => c.adaptive = n == 1.0,
                "charge_limit" if n == 0.0 || (50.0..=100.0).contains(&n) => c.charge_limit = n as u32,
                "poll_seconds" if (5.0..=300.0).contains(&n) => c.poll_seconds = n as u32,
                "ac_confirm_ms" if (200.0..=10000.0).contains(&n) => c.ac_confirm_ms = n as u32,
                "ac_grace_s" if (5.0..=600.0).contains(&n) => c.ac_grace_s = n as u32,
                "refresh_high" if (24.0..=500.0).contains(&n) => c.refresh_high = n as u32,
                "refresh_low" if (24.0..=500.0).contains(&n) => c.refresh_low = n as u32,
                _ => {}
            }
        }
        // the recovery temperature must sit below the limit, or Thermal could never end
        if c.thermal_recover >= c.thermal_throttle {
            c.thermal_recover = c.thermal_throttle - 5.0;
        }
        // critical is part of low: it cannot be above it
        if c.critical_battery > c.low_battery {
            c.critical_battery = c.low_battery;
        }
        c
    }
}

/// Where on its way down the battery is. Low and Critical come back to Ok only 5 points higher, so a reading that
/// hovers around the limit does not flip the mode every poll.
#[derive(Clone, Copy, PartialEq, Debug)]
enum Level {
    Ok,
    Low,
    Critical,
}

fn battery_level(pct: u32, was: Level, cfg: &Config) -> Level {
    if cfg.low_battery == 0 {
        return Level::Ok;
    }
    let (low, crit) = (cfg.low_battery, cfg.critical_battery);
    match was {
        Level::Critical if pct <= crit + 5 => Level::Critical,
        _ if pct <= crit && crit > 0 => Level::Critical,
        Level::Low | Level::Critical if pct <= low + 5 => Level::Low,
        _ if pct <= low => Level::Low,
        _ => Level::Ok,
    }
}

/// The first battery's charge in percent (None: no battery, a desktop). The path is found once and kept.
struct Bat {
    path: Option<PathBuf>,
    searched: bool,
}

impl Bat {
    fn capacity(&mut self) -> Option<u32> {
        if !self.searched {
            self.searched = true;
            self.path = fs::read_dir("/sys/class/power_supply")
                .ok()?
                .flatten()
                .map(|e| e.path())
                .find(|p| {
                    let mut b = [0u8; 16];
                    read_trim(p.join("type"), &mut b) == Some("Battery")
                })
                .map(|p| p.join("capacity"));
        }
        let mut b = [0u8; 16];
        read_trim(self.path.as_ref()?, &mut b)?.parse().ok()
    }
}

// ---------------------------------------------------------------------------------------------
// Adaptive: the daemon learns how this machine is used and adjusts its own settings
// ---------------------------------------------------------------------------------------------

/// Change one `key = value` line of the config file (add it if it is not there), keeping every other line and comment.
fn update_conf(path: &str, key: &str, val: &str) -> io::Result<()> {
    let old = fs::read_to_string(path).unwrap_or_default();
    let mut out = String::new();
    let mut done = false;
    for line in old.lines() {
        let bare = line.split('#').next().unwrap_or("");
        if bare.split_once('=').is_some_and(|(k, _)| k.trim() == key) {
            if !done {
                out.push_str(&format!("{key} = {val}\n"));
                done = true;
            }
            continue;
        }
        out.push_str(line);
        out.push('\n');
    }
    if !done {
        out.push_str(&format!("{key} = {val}\n"));
    }
    if let Some(dir) = Path::new(path).parent() {
        fs::create_dir_all(dir)?;
    }
    let tmp = format!("{path}.tmp");
    fs::write(&tmp, out)?;
    fs::rename(&tmp, path)
}

/// The load level (0..100) below which `p` of the samples fall, from a histogram of 5-point buckets.
fn percentile(hist: &[u32; 20], p: f64) -> f64 {
    let total: u32 = hist.iter().sum();
    if total == 0 {
        return 0.0;
    }
    let want = (total as f64 * p).ceil() as u32;
    let mut seen = 0;
    for (i, n) in hist.iter().enumerate() {
        seen += n;
        if seen >= want {
            return (i as f64 + 1.0) * 5.0;
        }
    }
    100.0
}

/// What the quiet and busy levels should be for this machine: the quiet level sits near where the load usually is, the busy level
/// near where it only sometimes is. Both stay in a sane band and at least 10 points apart.
fn learned_levels(hist: &[u32; 20]) -> (f64, f64) {
    let idle = percentile(hist, 0.40).clamp(8.0, 35.0);
    let heavy = percentile(hist, 0.85).clamp(30.0, 70.0).max(idle + 10.0);
    (idle, heavy)
}

struct Learner {
    path: String,
    /// CPU load on the charger, in 5-point buckets (what "heavy" and "quiet" are for this machine)
    hist: [u32; 20],
    /// window class -> polls it was the focused window under heavy load on the charger
    heavy: HashMap<String, u32>,
    /// the values this learner last wrote; if the config differs from them, the person moved the slider and it is left alone
    applied: HashMap<String, f64>,
    last_run: u64,
    unsaved: u32,
}

const LEARN_MIN_SAMPLES: u32 = 2880; // 12 hours of 15 s polls on the charger before the first adjustment
const LEARN_EVERY_SECS: u64 = 86_400;
const LEARN_CLASS_POLLS: u32 = 40; // 10 minutes in the foreground under heavy load

impl Learner {
    fn load(path: String) -> Learner {
        let mut l = Learner { path, hist: [0; 20], heavy: HashMap::new(), applied: HashMap::new(), last_run: 0, unsaved: 0 };
        for line in fs::read_to_string(&l.path).unwrap_or_default().lines() {
            let mut f = line.split_whitespace();
            match (f.next(), f.next(), f.next()) {
                (Some("h"), Some(i), Some(n)) => {
                    if let (Ok(i), Ok(n)) = (i.parse::<usize>(), n.parse::<u32>()) {
                        if i < 20 {
                            l.hist[i] = n;
                        }
                    }
                }
                (Some("c"), Some(c), Some(n)) => {
                    if let Ok(n) = n.parse() {
                        l.heavy.insert(c.to_string(), n);
                    }
                }
                (Some("a"), Some(k), Some(v)) => {
                    if let Ok(v) = v.parse() {
                        l.applied.insert(k.to_string(), v);
                    }
                }
                (Some("t"), Some(t), _) => l.last_run = t.parse().unwrap_or(0),
                _ => {}
            }
        }
        l
    }

    fn save(&mut self) {
        let mut out = format!("t {}\n", self.last_run);
        for (i, n) in self.hist.iter().enumerate() {
            out.push_str(&format!("h {i} {n}\n"));
        }
        for (c, n) in &self.heavy {
            if !c.contains(char::is_whitespace) {
                out.push_str(&format!("c {c} {n}\n"));
            }
        }
        for (k, v) in &self.applied {
            out.push_str(&format!("a {k} {v}\n"));
        }
        if let Some(dir) = Path::new(&self.path).parent() {
            let _ = fs::create_dir_all(dir);
        }
        let tmp = format!("{}.tmp", self.path);
        if fs::write(&tmp, out).is_ok() {
            let _ = fs::rename(&tmp, &self.path);
        }
        self.unsaved = 0;
    }

    fn total(&self) -> u32 {
        self.hist.iter().sum()
    }
}

// ---------------------------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------------------------

/// Read a small file into a caller-provided buffer (no heap allocation) and return it trimmed.
fn read_trim(path: impl AsRef<Path>, buf: &mut [u8]) -> Option<&str> {
    let n = File::open(path).ok()?.read(buf).ok()?;
    std::str::from_utf8(&buf[..n]).ok().map(str::trim)
}

/// A sysfs millidegree file as degrees C, if it parses and is plausible.
fn read_milli_c(path: &Path) -> Option<f64> {
    let mut b = [0u8; 32];
    let milli: i64 = read_trim(path, &mut b)?.parse().ok()?;
    (milli > 0 && milli < 150_000).then(|| milli as f64 / 1000.0)
}

fn write_sysfs(path: &str, val: &str) {
    if let Ok(mut f) = OpenOptions::new().write(true).open(path) {
        let _ = f.write_all(val.as_bytes());
    }
}

/// XDG_RUNTIME_DIR, or /run/user/<this user's uid> when the service did not inherit it.
fn runtime_dir() -> String {
    std::env::var("XDG_RUNTIME_DIR")
        // SAFETY: getuid / geteuid take no arguments, cannot fail and touch no memory.
        .unwrap_or_else(|_| format!("/run/user/{}", unsafe { libc::getuid() }))
}

/// First PID whose /proc/<pid>/comm equals `name`.
fn find_pid(name: &str) -> Option<i32> {
    let mut b = [0u8; 32];
    for e in fs::read_dir("/proc").ok()?.flatten() {
        let fname = e.file_name();
        let Some(pid) = fname.to_str().and_then(|s| s.parse::<i32>().ok()) else {
            continue;
        };
        if read_trim(e.path().join("comm"), &mut b) == Some(name) {
            return Some(pid);
        }
    }
    None
}

/// Send `sig` to every process of ours whose name is in `apps` (Config.pause_apps) (one /proc pass, no pkill spawns).
/// `comm` is truncated to 15 bytes by the kernel, so long names are compared truncated too.
fn signal_apps(sig: i32, apps: &[String]) {
    if apps.is_empty() {
        return;
    }
    // SAFETY: getuid / geteuid take no arguments, cannot fail and touch no memory.
    let uid = unsafe { libc::getuid() };
    let Ok(rd) = fs::read_dir("/proc") else {
        return;
    };
    let mut b = [0u8; 32];
    for e in rd.flatten() {
        let fname = e.file_name();
        let Some(pid) = fname.to_str().and_then(|s| s.parse::<i32>().ok()) else {
            continue;
        };
        let Some(comm) = read_trim(e.path().join("comm"), &mut b) else {
            continue;
        };
        if !apps.iter().any(|a| comm == &a[..a.len().min(15)]) {
            continue;
        }
        if e.metadata().is_ok_and(|m| m.uid() == uid) {
            // SAFETY: kill() only sends a signal (0 = does the process exist); no memory is shared.
            unsafe { libc::kill(pid, sig) };
        }
    }
}

fn set_profile(profile: &str) {
    let _ = Command::new("powerprofilesctl")
        .args(["set", profile])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .status();
}

/// What power-profiles-daemon itself says (one short process: only used to confirm a suspected outside change).
fn ppd_get() -> Option<String> {
    let o = Command::new("powerprofilesctl")
        .arg("get")
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .ok()
        .filter(|o| o.status.success())?;
    let t = String::from_utf8_lossy(&o.stdout).trim().to_string();
    (!t.is_empty()).then_some(t)
}

fn notify(body: &str) {
    let _ = Command::new("notify-send")
        .args(["-a", "Halcyon", "-i", "battery", "Power manager", body])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}

/// The profile the kernel is running right now (ACPI platform_profile, which power-profiles-daemon drives),
/// as a power-profiles-daemon name. None when the machine has no such file.
fn active_profile() -> Option<&'static str> {
    let mut b = [0u8; 32];
    match read_trim("/sys/firmware/acpi/platform_profile", &mut b)? {
        "low-power" | "quiet" | "cool" => Some("power-saver"),
        "balanced" | "balanced-performance" => Some("balanced"),
        "performance" => Some("performance"),
        _ => None,
    }
}

// ---------------------------------------------------------------------------------------------
// Minimal JSON scanning for Hyprland replies (their shape is fixed; a full parser is overkill)
// ---------------------------------------------------------------------------------------------

/// Next string value of `"key": "value"` at/after `*pos` (`pat` is the quoted key, e.g. `"\"class\""`).
fn next_str<'a>(json: &'a str, pat: &str, pos: &mut usize) -> Option<&'a str> {
    loop {
        let i = json.get(*pos..)?.find(pat)? + *pos;
        *pos = i + pat.len();
        let rest = json[*pos..].trim_start();
        let Some(rest) = rest.strip_prefix(':') else {
            continue;
        };
        let Some(rest) = rest.trim_start().strip_prefix('"') else {
            continue;
        };
        let end = rest.find('"')?;
        return Some(&rest[..end]);
    }
}

fn first_str<'a>(json: &'a str, key: &str) -> Option<&'a str> {
    let mut pos = 0;
    next_str(json, &format!("\"{key}\""), &mut pos)
}

fn num_field(obj: &str, key: &str) -> Option<f64> {
    let pat = format!("\"{key}\"");
    let rest = obj[obj.find(&pat)? + pat.len()..]
        .trim_start()
        .strip_prefix(':')?
        .trim_start();
    let end = rest
        .find(|c: char| !(c.is_ascii_digit() || c == '.' || c == '-'))
        .unwrap_or(rest.len());
    rest[..end].parse().ok()
}

/// The top-level `{...}` objects of a JSON array (string- and escape-aware).
fn top_objects(json: &str) -> Vec<&str> {
    let mut out = Vec::new();
    let (mut depth, mut start, mut in_str, mut esc) = (0usize, 0usize, false, false);
    for (i, &c) in json.as_bytes().iter().enumerate() {
        if in_str {
            if esc {
                esc = false;
            } else if c == b'\\' {
                esc = true;
            } else if c == b'"' {
                in_str = false;
            }
            continue;
        }
        match c {
            b'"' => in_str = true,
            b'{' => {
                if depth == 0 {
                    start = i;
                }
                depth += 1;
            }
            b'}' if depth > 0 => {
                depth -= 1;
                if depth == 0 {
                    out.push(&json[start..=i]);
                }
            }
            _ => {}
        }
    }
    out
}

/// `j/clients`: is any window one of the heavy classes?
fn heavy_class_present(json: &str, classes: &[String]) -> bool {
    let mut pos = 0;
    while let Some(class) = next_str(json, "\"class\"", &mut pos) {
        if classes.iter().any(|h| class.contains(h.as_str())) {
            return true;
        }
    }
    false
}

/// `j/monitors`: is any monitor showing a single (fullscreen) window?
fn any_solitary(json: &str) -> bool {
    let mut pos = 0;
    while let Some(v) = next_str(json, "\"solitary\"", &mut pos) {
        if v != "0" {
            return true;
        }
    }
    false
}

/// `j/monitors` -> (name, "WxH@maxHz", "WxH@60") for the internal panel (or the first monitor).
#[cfg(test)]
fn parse_monitor_config(json: &str) -> Option<(String, String, String)> {
    let (name, high, low, _, _) = parse_monitor_detail(json, &Config::default())?;
    Some((name, high, low))
}

/// `j/monitors` -> (name, "WxH@maxHz", "WxH@60", "XxY", scale) preserving multi-monitor position and HiDPI scale.
fn parse_monitor_detail(json: &str, cfg: &Config) -> Option<(String, String, String, String, f64)> {
    let objs = top_objects(json);
    let m = objs
        .iter()
        .copied()
        .find(|o| !cfg.monitor.is_empty() && first_str(o, "name") == Some(cfg.monitor.as_str()))
        .or_else(|| objs.iter().copied().find(|o| first_str(o, "name").is_some_and(|n| n.starts_with("eDP"))))
        .or_else(|| objs.first().copied())?;

    let name = first_str(m, "name")?;
    let w = num_field(m, "width")? as u64;
    let h = num_field(m, "height")? as u64;
    let x = num_field(m, "x").unwrap_or(0.0) as i64;
    let y = num_field(m, "y").unwrap_or(0.0) as i64;
    let scale = num_field(m, "scale").unwrap_or(1.0);

    // Highest refresh rate offered at the current resolution ("1920x1080@144.00Hz" -> 144).
    let prefix = format!("{w}x{h}@");
    let modes = m
        .find("\"availableModes\"")
        .and_then(|i| {
            let s = &m[i..];
            s.get(s.find('[')?..s.find(']')?)
        })
        .unwrap_or("");
    let mut rates: Vec<u64> = modes
        .split('"')
        .skip(1)
        .step_by(2)
        .filter_map(|s| s.strip_prefix(prefix.as_str()))
        .filter_map(|r| {
            let end = r.find(|c: char| !c.is_ascii_digit()).unwrap_or(r.len());
            r[..end].parse::<u64>().ok()
        })
        .collect();
    if rates.is_empty() {
        // no mode list: all we know is what it runs at now
        rates.push(num_field(m, "refreshRate")?.round() as u64);
    }
    rates.sort_unstable();
    let (hi, lo) = pick_rates(&rates, cfg.refresh_high, cfg.refresh_low);
    let (max_hz, low_hz) = (hi, lo);

    Some((
        name.to_string(),
        format!("{w}x{h}@{max_hz}"),
        format!("{w}x{h}@{low_hz}"),
        format!("{x}x{y}"),
        scale,
    ))
}

/// The two refresh rates to switch between, from what the panel offers (`rates`, ascending, never empty).
/// Asked-for rates (not 0) win; otherwise the highest it has, and 60 when it offers 60, else its lowest.
fn pick_rates(rates: &[u64], want_high: u32, want_low: u32) -> (u64, u64) {
    let hi = if want_high > 0 { want_high as u64 } else { *rates.last().unwrap_or(&60) };
    let lo = if want_low > 0 {
        want_low as u64
    } else if rates.contains(&60) {
        60
    } else {
        *rates.first().unwrap_or(&60)
    };
    (hi, lo)
}

// ---------------------------------------------------------------------------------------------
// Hyprland socket
// ---------------------------------------------------------------------------------------------

fn find_hypr_socket(runtime: &str) -> Option<String> {
    let bases = [format!("{runtime}/hypr"), "/tmp/hypr".to_string()];
    if let Ok(sig) = std::env::var("HYPRLAND_INSTANCE_SIGNATURE") {
        for base in &bases {
            let p = format!("{base}/{sig}/.socket.sock");
            if UnixStream::connect(&p).is_ok() {
                return Some(p);
            }
        }
    }
    for base in &bases {
        let Ok(rd) = fs::read_dir(base) else { continue };
        for e in rd.flatten() {
            let p = format!("{}/{}/.socket.sock", base, e.file_name().to_string_lossy());
            if UnixStream::connect(&p).is_ok() {
                return Some(p);
            }
        }
    }
    None
}

fn hypr_send(path: &str, cmd: &str) -> io::Result<String> {
    let mut s = UnixStream::connect(path)?;
    s.set_read_timeout(Some(Duration::from_secs(2)))?;
    s.set_write_timeout(Some(Duration::from_secs(2)))?;
    s.write_all(cmd.as_bytes())?;
    let mut out = String::new();
    s.read_to_string(&mut out)?;
    Ok(out)
}

struct Hypr {
    runtime: String,
    path: Option<String>,
    monitor_cfg: Option<(String, String, String, String, f64)>,
    /// what Config says about the screen and heavy windows (copied in by the daemon whenever the config is read)
    cfg: Config,
}

impl Hypr {
    /// Send a command; on failure forget the socket path (Hyprland may have restarted) and retry once.
    fn query(&mut self, cmd: &str) -> Option<String> {
        for _ in 0..2 {
            if self.path.is_none() {
                self.path = find_hypr_socket(&self.runtime);
            }
            let path = self.path.as_deref()?;
            match hypr_send(path, cmd) {
                Ok(r) => return Some(r),
                Err(_) => self.path = None,
            }
        }
        None
    }

    /// The focused window's class (None: nothing focused, or Hyprland did not answer).
    fn active_class(&mut self) -> Option<String> {
        let j = self.query("j/activewindow")?;
        first_str(&j, "class").filter(|c| !c.is_empty()).map(|c| c.to_string())
    }

    fn heavy_window(&mut self) -> bool {
        let classes = self.cfg.heavy_classes.clone();
        self.query("j/clients")
            .is_some_and(|j| heavy_class_present(&j, &classes))
    }

    fn fullscreen(&mut self) -> bool {
        self.query("j/monitors").is_some_and(|j| any_solitary(&j))
    }

    fn set_refresh(&mut self, high: bool) {
        // Disabled by default: changing monitor refresh rate triggers a full kernel DRM modeset,
        // which blanks/blacks out the screen for 1-2 seconds every time the system transitions
        // between idle and active modes. Enabled only when explicitly requested via HALCYON_DYNAMIC_REFRESH=1.
        if std::env::var("HALCYON_DYNAMIC_REFRESH")
            .map(|v| v == "1")
            .unwrap_or(false)
        {
            if let Some(cfg) = self
                .query("j/monitors")
                .and_then(|j| parse_monitor_detail(&j, &self.cfg))
            {
                self.monitor_cfg = Some(cfg);
            }
            // no screen found (Hyprland not answering yet): nothing to switch, and nothing is guessed
            let Some((name, res_high, res_low, pos, scale)) = self.monitor_cfg.as_ref().cloned() else {
                return;
            };
            let res = if high { res_high } else { res_low };
            let cmd = format!(
                "eval hl.monitor({{ output = '{name}', mode = '{res}', position = '{pos}', scale = {scale} }})"
            );
            if self.query(&cmd).is_none() {
                eprintln!("Failed to set monitor mode via socket");
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Sensors (all cached / allocation-free on the hot path)
// ---------------------------------------------------------------------------------------------

/// Is the machine on mains power? The battery's own status is asked first: it cannot be fooled, while a USB-C port
/// (`ucsi-source-psy-*`, type USB) can report `online = 1` with nothing charging the laptop, which used to make Auto
/// believe in a charger and pick Performance on battery. Only when the battery says Full / Not charging (or there is
/// none to ask) do the adapter files decide: Mains first, USB / USB-PD ones only on a laptop that has no Mains adapter at all.
/// A machine with no battery of its own (a desktop) is always on mains.
struct Ac {
    mains: Vec<PathBuf>,
    usb: Vec<PathBuf>,
    /// `status` of the machine's own batteries (not a wireless mouse's: those have scope = Device)
    bats: Vec<PathBuf>,
    scanned: bool,
}

impl Ac {
    fn new() -> Self {
        Ac {
            mains: Vec::new(),
            usb: Vec::new(),
            bats: Vec::new(),
            scanned: false,
        }
    }

    fn discover(&mut self) {
        self.mains.clear();
        self.usb.clear();
        self.bats.clear();
        self.scanned = true;
        let Ok(rd) = fs::read_dir("/sys/class/power_supply") else {
            return;
        };
        let mut b = [0u8; 16];
        for e in rd.flatten() {
            let dir = e.path();
            let name = e.file_name().to_string_lossy().into_owned();
            let kind = read_trim(dir.join("type"), &mut b)
                .map(|t| t.to_ascii_lowercase())
                .unwrap_or_default();
            if kind == "battery" {
                let device_scope = read_trim(dir.join("scope"), &mut b)
                    .is_some_and(|s| s.eq_ignore_ascii_case("device"));
                let status = dir.join("status");
                if !device_scope && status.exists() {
                    self.bats.push(status);
                }
                continue;
            }
            let online = dir.join("online");
            if !online.exists() {
                continue;
            }
            if kind == "mains" || name.starts_with("AC") || name.starts_with("ADP") {
                self.mains.push(online);
            } else if kind.starts_with("usb") || name.starts_with("ucsi") {
                self.usb.push(online);
            }
        }
    }

    fn online(&mut self) -> bool {
        if !self.scanned {
            self.discover();
        }
        let mut b = [0u8; 16];

        // 1. the battery knows best
        let (mut charging, mut discharging, mut readable) = (false, false, false);
        for f in &self.bats {
            if let Some(s) = read_trim(f, &mut b) {
                readable = true;
                match s {
                    "Charging" => charging = true,
                    "Discharging" => discharging = true,
                    _ => {}
                }
            }
        }
        if charging {
            return true;
        }
        if discharging {
            return false;
        }
        if self.bats.is_empty() {
            return true; // no battery of its own: always on mains
        }
        if !readable {
            self.scanned = false; // the battery vanished (or was hot-plugged): look again next time
        }

        // 2. battery says Full / Not charging / unknown: the adapters decide
        for f in &self.mains {
            if read_trim(f, &mut b) == Some("1") {
                return true;
            }
        }
        if !self.mains.is_empty() {
            return false;
        }
        self.usb
            .iter()
            .any(|f| read_trim(f, &mut b) == Some("1"))
    }
}

/// CPU package temperature. The sensor file(s) are found once; hot path is one tiny read.
struct Temp {
    files: Vec<PathBuf>,
}

impl Temp {
    fn discover(&mut self) {
        self.files.clear();
        let mut b = [0u8; 64];

        // 1. dedicated CPU drivers (AMD k10temp, Intel coretemp)
        if let Ok(rd) = fs::read_dir("/sys/class/hwmon") {
            for e in rd.flatten() {
                let dir = e.path();
                let Some(name) = read_trim(dir.join("name"), &mut b) else {
                    continue;
                };
                if name == "k10temp" || name == "coretemp" {
                    for t in ["temp1_input", "temp2_input"] {
                        let p = dir.join(t);
                        if read_milli_c(&p).is_some() {
                            self.files.push(p);
                            return;
                        }
                    }
                }
            }
        }

        // 2. thermal zones: a package sensor wins outright, otherwise the hottest of the candidates
        let Ok(rd) = fs::read_dir("/sys/class/thermal") else {
            return;
        };
        let mut others = Vec::new();
        for e in rd.flatten() {
            let dir = e.path();
            let Some(t) = read_trim(dir.join("type"), &mut b) else {
                continue;
            };
            let preferred = matches!(t, "x86_pkg_temp" | "k10temp" | "Tctl");
            if preferred || t == "acpitz" || t.contains("cpu") {
                let p = dir.join("temp");
                if read_milli_c(&p).is_some() {
                    if preferred {
                        self.files = vec![p];
                        return;
                    }
                    others.push(p);
                }
            }
        }
        self.files = others;
    }

    fn read(&mut self) -> Option<f64> {
        if self.files.is_empty() {
            self.discover();
        }
        let hottest = self
            .files
            .iter()
            .filter_map(|p| read_milli_c(p))
            .fold(None, |acc: Option<f64>, c| {
                Some(acc.map_or(c, |m| m.max(c)))
            });
        if hottest.is_none() {
            self.files.clear(); // sensor vanished: rediscover next poll
        }
        hottest
    }
}

/// (busy, total) jiffies from the first line of /proc/stat.
fn parse_cpu_line(line: &str) -> Option<(u64, u64)> {
    let (mut busy, mut total, mut n) = (0u64, 0u64, 0usize);
    for f in line.split_ascii_whitespace().skip(1) {
        if let Ok(v) = f.parse::<u64>() {
            if n < 3 {
                busy += v; // user + nice + system
            }
            total += v;
            n += 1;
        }
    }
    (n >= 4).then_some((busy, total))
}

fn cpu_snapshot() -> Option<(u64, u64)> {
    let mut b = [0u8; 512]; // the first line is ~100 bytes; the rest of /proc/stat (huge "intr" line) is never read
    parse_cpu_line(read_trim("/proc/stat", &mut b)?.lines().next()?)
}

struct Cpu {
    prev: Option<(u64, u64)>,
    last_pct: f64,
}

impl Cpu {
    /// Busy % since the previous accepted sample (no sleeping, deltas across poll intervals).
    fn usage(&mut self) -> f64 {
        let Some((busy2, total2)) = cpu_snapshot() else {
            return 0.0;
        };
        let Some((busy1, total1)) = self.prev else {
            self.prev = Some((busy2, total2));
            return 0.0;
        };
        let dt = total2.saturating_sub(total1);
        if dt < MIN_CPU_TICKS {
            return self.last_pct;
        }
        self.prev = Some((busy2, total2));
        self.last_pct = busy2.saturating_sub(busy1) as f64 / dt as f64 * 100.0;
        self.last_pct
    }
}

/// Dynamically locate the NVIDIA display controller (0x10de, class 0x03*) and its companion audio function.
fn discover_nvidia_pci() -> (Option<PathBuf>, Vec<PathBuf>) {
    let mut status_path = None;
    let mut control_paths = Vec::new();
    let mut b = [0u8; 32];
    if let Ok(rd) = fs::read_dir("/sys/bus/pci/devices") {
        for e in rd.flatten() {
            let p = e.path();
            if read_trim(p.join("vendor"), &mut b) == Some("0x10de") {
                let ctrl = p.join("power/control");
                if ctrl.exists() {
                    control_paths.push(ctrl);
                }
                if status_path.is_none()
                    && read_trim(p.join("class"), &mut b).is_some_and(|c| c.starts_with("0x03"))
                {
                    let st = p.join("power/runtime_status");
                    if st.exists() {
                        status_path = Some(st);
                    }
                }
            }
        }
    }
    (status_path, control_paths)
}

/// True when there is no NVIDIA GPU or when the NVIDIA dGPU is runtime-suspended.
fn dgpu_asleep() -> bool {
    let mut b = [0u8; 32];
    let (status_path, _) = discover_nvidia_pci();
    match status_path {
        Some(st) => read_trim(&st, &mut b).is_some_and(|s| s.starts_with("suspend")),
        None => true, // no discrete GPU found: nothing there that could be awake
    }
}

fn query_nvidia() -> f64 {
    Command::new("nvidia-smi")
        .args([
            "--query-gpu=utilization.gpu",
            "--format=csv,noheader,nounits",
        ])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .ok()
        .filter(|o| o.status.success())
        .and_then(|o| {
            String::from_utf8_lossy(&o.stdout)
                .lines()
                .next()?
                .trim()
                .parse()
                .ok()
        })
        .unwrap_or(0.0)
}

struct Gpu {
    phase: u32,
    last: f64,
}

impl Gpu {
    fn util(&mut self) -> f64 {
        if dgpu_asleep() {
            self.phase = 0;
            self.last = 0.0;
            return 0.0;
        }
        if self.phase == 0 {
            self.last = query_nvidia();
        }
        self.phase = (self.phase + 1) % GPU_QUERY_EVERY;
        self.last
    }
}

/// Keyboard / mouse / touchpad activity. Descriptors stay open (non-blocking) across polls, all are
/// checked with a single poll(2), and pending events are drained so each poll only sees new input.
struct Input {
    devs: Vec<File>,
    pfds: Vec<libc::pollfd>,
    polls: u32,
}

impl Input {
    fn scan(&mut self) {
        self.devs.clear();
        if let Ok(rd) = fs::read_dir("/dev/input") {
            let mut b = [0u8; 128];
            for e in rd.flatten() {
                let fname = e.file_name();
                let Some(fname) = fname.to_str() else {
                    continue;
                };
                if !fname.starts_with("event") {
                    continue;
                }
                // same string EVIOCGNAME returns, without opening the device just to ask
                let Some(name) = read_trim(format!("/sys/class/input/{fname}/device/name"), &mut b)
                else {
                    continue;
                };
                let n = name.to_ascii_lowercase();
                let keyboard = n.contains("keyboard") || n.contains("kbd");
                let pointer = n.contains("mouse")
                    || n.contains("logitech")
                    || n.contains("bcm5974")
                    || n.contains("touchpad");
                if !(keyboard || pointer) {
                    continue;
                }
                if let Ok(f) = OpenOptions::new()
                    .read(true)
                    .custom_flags(libc::O_NONBLOCK)
                    .open(e.path())
                {
                    self.devs.push(f);
                }
            }
        }
        self.pfds = self
            .devs
            .iter()
            .map(|f| libc::pollfd {
                fd: f.as_raw_fd(),
                events: libc::POLLIN,
                revents: 0,
            })
            .collect();
    }

    fn active(&mut self) -> bool {
        // If hypridle dimmed the screen, we are definitely idle
        if Path::new(DIM_FLAG).exists() {
            return false;
        }
        if self.polls == 0 {
            self.scan();
        }
        self.polls = self.polls.wrapping_add(1);

        let (mut activity, mut broken) = (false, false);
        if !self.pfds.is_empty() {
            for p in self.pfds.iter_mut() {
                p.revents = 0;
            }
            // SAFETY: pointer and length come from the same live pollfd array.
            let n =
                unsafe { libc::poll(self.pfds.as_mut_ptr(), self.pfds.len() as libc::nfds_t, 0) };
            if n > 0 {
                for (i, p) in self.pfds.iter().enumerate() {
                    if p.revents & (libc::POLLERR | libc::POLLHUP | libc::POLLNVAL) != 0 {
                        broken = true;
                    }
                    if p.revents & libc::POLLIN != 0 {
                        activity = true;
                        let mut buf = [0u8; 1536];
                        while let Ok(got) = self.devs[i].read(&mut buf) {
                            if got < buf.len() {
                                break;
                            }
                        }
                    }
                }
            }
        }
        // rescan after a device error (unplug) and periodically (hot-plug); after draining, so nothing is lost
        if broken || self.polls.is_multiple_of(RESCAN_POLLS) {
            self.scan();
        }
        activity
    }
}

// ---------------------------------------------------------------------------------------------
// The daemon
// ---------------------------------------------------------------------------------------------

/// The integer of a Hyprland `j/getoption` reply, e.g. `{"option": "animations:enabled", "int": 1, ...}`.
/// Newer Hyprland builds answer on / off options with `"bool": true|false` instead of `"int": 1|0`; both give 1 / 0.
fn json_int(j: &str) -> Option<i64> {
    if let Some(i) = j.find("\"int\"") {
        let r = j[i + 5..].trim_start().strip_prefix(':')?.trim_start();
        let end = r
            .find(|c: char| !(c.is_ascii_digit() || c == '-'))
            .unwrap_or(r.len());
        return r[..end].parse().ok();
    }
    let i = j.find("\"bool\"")?;
    let r = j[i + 6..].trim_start().strip_prefix(':')?.trim_start();
    if r.starts_with("true") {
        Some(1)
    } else if r.starts_with("false") {
        Some(0)
    } else {
        None
    }
}

#[derive(PartialEq, Clone, Copy)]
enum GameSrc {
    Flag,
    Gamemoded,
}

struct Daemon {
    mode: Option<PowerMode>,
    idle_streak: u32,
    prof_tick: u32,
    /// the profile this daemon last asked for, the kernel's reading right after, and whether somebody else changed it since
    last_set: Option<&'static str>,
    kernel_after_set: Option<&'static str>,
    /// somebody else (you, a terminal, sysmode) changed the profile: Auto steps aside and exits, it never takes it back
    yielded: bool,
    perf_hold: u32,
    heavy_streak: u32,
    last_ac: Option<bool>,
    ac_since: Option<Instant>,
    gamemoded_pid: Option<i32>,
    state_path: String,
    state_tmp: String,
    dgpu_mode_file: String,
    hypr: Hypr,
    ac: Ac,
    temp: Temp,
    cpu: Cpu,
    gpu: Gpu,
    input: Input,
    cfg: Config,
    cfg_stamp: Option<SystemTime>,
    cfg_path: String,
    bat: Bat,
    level: Level,
    told: Level,
    /// the charge limit that halcyon-tune last accepted (None: not yet, or the machine cannot do it)
    charge_set: Option<u32>,
    charge_tried: bool,
    learner: Learner,
    last_pct: Option<u32>,
    reason: String,
}

impl Daemon {
    fn new(runtime: &str) -> Self {
        let home = std::env::var("HOME").unwrap_or_default();
        let state_path = format!("{runtime}/power-manager.state");
        Daemon {
            mode: None,
            idle_streak: 0,
            prof_tick: 0,
            last_set: None,
            kernel_after_set: None,
            yielded: false,
            perf_hold: 0,
            heavy_streak: 0,
            last_ac: None,
            ac_since: None,
            gamemoded_pid: None,
            state_tmp: format!("{state_path}.tmp"),
            state_path,
            dgpu_mode_file: format!("{home}/.config/Halcyon/gpu-mode"),
            hypr: Hypr {
                cfg: Config::default(),
                runtime: runtime.to_string(),
                path: None,
                monitor_cfg: None,
            },
            ac: Ac::new(),
            temp: Temp { files: Vec::new() },
            cpu: Cpu {
                prev: cpu_snapshot(),
                last_pct: 0.0,
            },
            gpu: Gpu {
                phase: 0,
                last: 0.0,
            },
            input: Input {
                devs: Vec::new(),
                pfds: Vec::new(),
                polls: 0,
            },
            cfg: Config::default(),
            cfg_stamp: None,
            cfg_path: format!("{home}/.config/Halcyon/power.conf"),
            bat: Bat { path: None, searched: false },
            level: Level::Ok,
            told: Level::Ok,
            charge_set: None,
            charge_tried: false,
            learner: Learner::load(format!("{home}/.local/state/Halcyon/power-learn")),
            last_pct: None,
            reason: String::new(),
        }
    }

    /// Read power.conf again when it changed (one stat per poll).
    fn reload_config(&mut self) {
        let stamp = fs::metadata(&self.cfg_path).and_then(|m| m.modified()).ok();
        if stamp == self.cfg_stamp {
            return;
        }
        self.cfg_stamp = stamp;
        self.cfg = match fs::read_to_string(&self.cfg_path) {
            Ok(t) => Config::parse(&t),
            Err(_) => Config::default(),
        };
        if self.cfg.charge_limit != self.charge_set.unwrap_or(0) {
            self.charge_tried = false; // the wish changed: try again
        }
        if self.hypr.cfg != self.cfg {
            self.hypr.cfg = self.cfg.clone();
            self.hypr.monitor_cfg = None; // read the screen again with the new choices
        }
    }

    /// "<mode> <profile> <unix-epoch>", rewritten every poll. The island reads it (via
    /// island/scripts/stats.sh) to know Auto is on and what it is doing; a file older than
    /// ~a minute counts as "daemon not running". Removed on clean exit.
    fn write_state(&self, mode: &str, profile: &str) {
        let epoch = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_or(0, |d| d.as_secs());
        // write + rename so a reader never sees a half-written file
        if fs::write(&self.state_tmp, format!("{mode} {profile} {epoch}\n")).is_ok() {
            let _ = fs::rename(&self.state_tmp, &self.state_path);
        }
    }

    /// One notification when the battery falls to Low and one at Critical, none while it stays there; plugging in re-arms them.
    /// Ask halcyon-tune (the one root helper; the sudo rule names exactly it) to set the charge limit. Once per wish, and again after
    /// the charger is (un)plugged, because some firmware forgets it then. A machine that cannot do it answers "unsupported": it is left alone.
    fn apply_charge_limit(&mut self, ac_changed: bool) {
        let want = self.cfg.charge_limit;
        if want == 0 || (self.charge_tried && !ac_changed) {
            return;
        }
        self.charge_tried = true;
        let out = Command::new("sudo")
            .args(["-n", "/usr/local/bin/halcyon-tune", "charge-limit", &want.to_string()])
            .stdin(Stdio::null())
            .stderr(Stdio::null())
            .output();
        let ok = out.as_ref().is_ok_and(|o| o.status.success());
        self.charge_set = if ok { Some(want) } else { None };
        if !ok && !ac_changed {
            eprintln!("power-manager: charge limit {want}% not set (no helper, no sudo rule, or the firmware cannot)");
        }
    }

    /// One look at how the machine is being used. Collects every poll; adjusts the settings at most once a day, and only after
    /// 12 hours of use on the charger. A number the person has moved since the last adjustment is never touched.
    fn learn(&mut self, ac: bool, cpu: f64) {
        if !self.cfg.adaptive || !ac {
            return;
        }
        let b = ((cpu / 5.0) as usize).min(19);
        self.learner.hist[b] += 1;
        if cpu > self.cfg.cpu_heavy {
            if let Some(class) = self.hypr.active_class() {
                let known = self.cfg.heavy_classes.iter().any(|h| class.contains(h.as_str()));
                if !known {
                    *self.learner.heavy.entry(class).or_insert(0) += 1;
                }
            }
        }
        self.learner.unsaved += 1;
        let now = SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0);
        if self.learner.total() >= LEARN_MIN_SAMPLES && now.saturating_sub(self.learner.last_run) >= LEARN_EVERY_SECS {
            self.learner.last_run = now;
            self.adjust_from_learning();
        } else if self.learner.heavy.values().any(|&n| n >= LEARN_CLASS_POLLS) {
            self.learn_heavy_classes();
        }
        if self.learner.unsaved >= 20 {
            self.learner.save();
        }
    }

    /// Write a learned number into power.conf unless the person has moved it away from what was last written.
    fn set_learned(&mut self, key: &str, current: f64, new: f64) {
        let mine = self.learner.applied.get(key).copied();
        let moved_by_hand = mine.is_some_and(|m| (m - current).abs() > 0.5);
        if moved_by_hand || (new - current).abs() < 3.0 {
            return;
        }
        if update_conf(&self.cfg_path, key, &format!("{}", new as i64)).is_ok() {
            self.learner.applied.insert(key.to_string(), new);
        }
    }

    fn adjust_from_learning(&mut self) {
        let (idle, heavy) = learned_levels(&self.learner.hist);
        let (ci, ch) = (self.cfg.cpu_idle, self.cfg.cpu_heavy);
        self.set_learned("cpu_idle", ci, idle);
        self.set_learned("cpu_heavy", ch, heavy);
        self.learn_heavy_classes();
        // follow the recent weeks, not the whole history
        for n in self.learner.hist.iter_mut() {
            *n /= 2;
        }
        self.learner.save();
    }

    fn learn_heavy_classes(&mut self) {
        let ready: Vec<String> = self.learner.heavy.iter().filter(|(_, &n)| n >= LEARN_CLASS_POLLS).map(|(c, _)| c.clone()).collect();
        if ready.is_empty() {
            return;
        }
        let mut list = self.cfg.heavy_classes.clone();
        for c in &ready {
            self.learner.heavy.remove(c);
            if !list.contains(c) {
                list.push(c.clone());
                notify(&format!("Learned that {c} is heavy work: Auto will use Performance for it"));
            }
        }
        let _ = update_conf(&self.cfg_path, "heavy_classes", &list.join(", "));
    }

    fn tell_battery(&mut self) {
        if self.level == self.told {
            return;
        }
        let pct = self.last_pct.unwrap_or(0);
        match (self.told, self.level) {
            (_, Level::Low) if self.told == Level::Ok => notify(&format!("Battery at {pct}%: saving power")),
            (_, Level::Critical) => notify(&format!("Battery critical, {pct}%: plug in soon")),
            _ => {}
        }
        self.told = self.level;
    }

    /// One line for the island's tooltip: why the mode is what it is. Next to the state file, never inside it
    /// (the state file's three fields are parsed by others).
    fn write_reason(&mut self, mode: PowerMode, ac: bool) {
        let why = match mode {
            PowerMode::LowBattery => self.reason.clone(),
            PowerMode::Battery => "on battery".to_string(),
            PowerMode::ACBalanced => "plugged in, light use".to_string(),
            PowerMode::ACPerformance => "plugged in, heavy load".to_string(),
            PowerMode::Idle => (if ac { "plugged in, nothing happening" } else { "on battery, nothing happening" }).to_string(),
            PowerMode::Gaming => "gaming".to_string(),
            PowerMode::GamingBattery => "a game on battery".to_string(),
            PowerMode::Thermal => "too hot: cooling down".to_string(),
        };
        let path = self.state_path.replace(".state", ".reason");
        let tmp = format!("{path}.tmp");
        if fs::write(&tmp, format!("{why}\n")).is_ok() {
            let _ = fs::rename(&tmp, &path);
        }
    }

    fn gaming_active(&mut self) -> bool {
        self.gaming_source().is_some()
    }

    /// Why we think a game is on: Halcyon's Gaming mode (asked for by hand) or only Feral's gamemoded (a launcher option).
    fn gaming_source(&mut self) -> Option<GameSrc> {
        // Halcyon's own gamemode flag: instant, no process lookup
        if Path::new(GAMEMODE_FLAG).exists() {
            return Some(GameSrc::Flag);
        }
        self.gamemoded_running().then_some(GameSrc::Gamemoded)
    }

    fn gamemoded_running(&mut self) -> bool {
        // gamemoded (Steam/Lutris launch options, `gamemoderun`) works under any shell
        let mut b = [0u8; 32];
        let running = match self.gamemoded_pid {
            Some(pid) if read_trim(format!("/proc/{pid}/comm"), &mut b) == Some("gamemoded") => {
                true
            }
            _ => {
                self.gamemoded_pid = find_pid("gamemoded");
                self.gamemoded_pid.is_some()
            }
        };
        if !running {
            return false;
        }
        let need_check = matches!(self.mode, Some(PowerMode::Gaming | PowerMode::GamingBattery))
            || self.prof_tick.is_multiple_of(4);
        if !need_check {
            return false;
        }
        Command::new("gamemoded")
            .arg("-s")
            .stdin(Stdio::null())
            .stderr(Stdio::null())
            .output()
            .is_ok_and(|o| {
                String::from_utf8_lossy(&o.stdout)
                    .to_lowercase()
                    .contains("is active")
            })
    }

    fn determine_mode(&mut self, ac: bool) -> PowerMode {
        let game = self.gaming_source();
        let gaming = game.is_some();

        // Thermal guard: hold throttled while hot, with hysteresis
        if let Some(t) = self.temp.read() {
            let limit = if gaming {
                self.cfg.gaming_throttle
            } else {
                self.cfg.thermal_throttle
            };
            let holding = self.mode == Some(PowerMode::Thermal) && t > self.cfg.thermal_recover;
            if holding || t > limit {
                return PowerMode::Thermal;
            }
        }

        // Low battery: the saver wins over everything but heat, except a game started by hand, until the level is critical.
        let pct = if ac { None } else { self.bat.capacity() };
        self.last_pct = pct;
        self.level = match pct {
            Some(p) => battery_level(p, self.level, &self.cfg),
            None => Level::Ok,
        };
        if self.level == Level::Critical || (self.level == Level::Low && game != Some(GameSrc::Flag)) {
            self.idle_streak = 0;
            self.perf_hold = 0;
            self.reason = format!("battery at {}%: saving power", pct.unwrap_or(0));
            return PowerMode::LowBattery;
        }

        if gaming {
            self.idle_streak = 0;
            self.perf_hold = 0;
            // Gaming mode switched on by hand = performance, as asked. A game that only gamemoded noticed gets performance
            // on the charger and a balanced profile on battery (power-saver would make it unplayable, performance drains it).
            return if game == Some(GameSrc::Flag) || ac {
                PowerMode::Gaming
            } else {
                PowerMode::GamingBattery
            };
        }

        // Cheap telemetry every poll (the CPU delta and the input queue must be consumed each cycle) ...
        let cpu = self.cpu.usage();
        let gpu = self.gpu.util();
        self.learn(ac, cpu);
        let input = self.input.active();
        let quiet = cpu < self.cfg.cpu_idle && gpu < self.cfg.gpu_idle;

        // ... Hyprland is only asked when its answer can still change the outcome.
        if !ac {
            // Only enter Idle (dimmed) after sustained inactivity on battery
            if !input && quiet && !self.hypr.heavy_window() {
                self.idle_streak = (self.idle_streak + 1).min(self.cfg.idle_polls);
                if self.idle_streak >= self.cfg.idle_polls {
                    return PowerMode::Idle;
                }
            } else {
                self.idle_streak = 0;
            }
            self.perf_hold = 0;
            return PowerMode::Battery;
        }

        // AC: heavy AI/compile/video work -> performance. (If we get past this, no heavy window exists.)
        let busy = cpu > self.cfg.cpu_heavy || gpu > self.cfg.gpu_heavy;
        self.heavy_streak = if busy {
            (self.heavy_streak + 1).min(self.cfg.heavy_polls)
        } else {
            0
        };
        let sustained = busy
            && (self.heavy_streak >= self.cfg.heavy_polls
                || self.mode == Some(PowerMode::ACPerformance));
        if sustained || self.hypr.heavy_window() {
            self.idle_streak = 0;
            self.perf_hold = self.cfg.perf_hold_polls;
            return PowerMode::ACPerformance;
        }
        // load just ended: hold performance a little so two bursts close together do not flap the profile
        if self.mode == Some(PowerMode::ACPerformance) && self.perf_hold > 0 {
            self.perf_hold -= 1;
            return PowerMode::ACPerformance;
        }
        if !input && quiet && !self.hypr.fullscreen() {
            self.idle_streak = (self.idle_streak + 1).min(self.cfg.idle_polls);
            if self.idle_streak >= self.cfg.idle_polls {
                return PowerMode::Idle;
            }
            return PowerMode::ACBalanced;
        }
        // Middle ground: active but not heavy
        self.idle_streak = 0;
        PowerMode::ACBalanced
    }

    /// Keep the power-profiles-daemon profile in line with the mode, and never fight you for it.
    ///   * `powerprofilesctl` (a Python script, ~100 ms of CPU) only runs when the wanted profile changes, not every poll.
    ///   * If the profile is no longer what this daemon set (you picked one, a terminal or sysmode changed it), that is
    ///     YOUR decision: Auto does not put its own back. It steps aside (`yielded`) and exits; the island then shows Auto
    ///     off and the profile that is really active. Turn Auto on again to hand control back.
    fn sync_profile(&mut self, target: &'static str) {
        self.prof_tick = self.prof_tick.wrapping_add(1);
        if self.yielded {
            return;
        }
        if let Some(set) = self.last_set {
            if self.externally_changed(set) {
                if self.ac_since.is_some_and(|t| t.elapsed() < Duration::from_secs(self.cfg.ac_grace_s as u64)) {
                    eprintln!("Profile changed right after the charger did: setting {target} again.");
                    set_profile(target);
                    self.last_set = Some(target);
                    self.kernel_after_set = active_profile();
                    return;
                }
                self.yielded = true;
                eprintln!("Profile changed from outside (was {set}): Auto steps aside.");
                notify("Auto stepped aside: the power profile was changed by you, so it stays as you set it. Turn Auto on again to hand control back.");
                return;
            }
            if set == target {
                return;
            }
        }
        set_profile(target);
        self.last_set = Some(target);
        self.kernel_after_set = active_profile();
    }

    /// Has anything but this daemon changed the profile since it last set one? The kernel's reading is compared with the
    /// one taken right after our own change (free); only when that moved is power-profiles-daemon asked to confirm. Without
    /// a kernel file, it is asked every 8th poll.
    fn externally_changed(&mut self, set: &str) -> bool {
        match (active_profile(), self.kernel_after_set) {
            (Some(now), Some(then)) => now != then && ppd_get().is_some_and(|p| p != set),
            _ => self.prof_tick.is_multiple_of(8) && ppd_get().is_some_and(|p| p != set),
        }
    }

    /// `~/.config/Halcyon/gpu-mode` says `dgpu` (scripts/gpu-mode.sh): the NVIDIA GPU draws the desktop,
    /// so it must never be runtime-suspended, on battery or not.
    fn dgpu_forced(&self) -> bool {
        let mut b = [0u8; 16];
        read_trim(&self.dgpu_mode_file, &mut b) == Some("dgpu")
    }

    fn gpu_runtime_pm(&self, allow_sleep: bool) {
        let val = if allow_sleep && !self.dgpu_forced() {
            "auto"
        } else {
            "on"
        };
        let (_, control_paths) = discover_nvidia_pci();
        for ctrl in control_paths {
            if let Some(s) = ctrl.to_str() {
                write_sysfs(s, val);
            }
        }
    }

    /// Where the effect settings from BEFORE gaming mode are kept (in the runtime dir, so they survive a daemon crash).
    fn gaming_saved_path(&self) -> String {
        format!("{}.gaming", self.state_path)
    }

    fn option_int(&mut self, name: &str) -> i64 {
        self.hypr
            .query(&format!("j/getoption {name}"))
            .and_then(|j| json_int(&j))
            .unwrap_or(-1)
    }

    fn gaming_tweaks(&mut self, on: bool) {
        let saved = self.gaming_saved_path();
        if on {
            // Halcyon's gaming mode (scripts/gamemode.sh) switches the effects itself and reloads Hyprland when it ends: a snapshot
            // taken now would hold its "off" values, and restoring them later would leave animations and blur off for good
            if Path::new(GAMEMODE_FLAG).exists() {
                signal_apps(libc::SIGSTOP, &self.cfg.pause_apps);
                return;
            }
            // remember what the user actually had (animations / blur / shadow can be off in their preset); never overwrite
            // an existing snapshot, it holds the real values if we were restarted while gaming
            if !Path::new(&saved).exists() {
                let a = self.option_int("animations:enabled");
                let b = self.option_int("decoration:blur:enabled");
                let s = self.option_int("decoration:shadow:enabled");
                let _ = fs::write(&saved, format!("{a} {b} {s}\n"));
            }
            let _ = self.hypr.query("eval hl.config({ animations = { enabled = false }, decoration = { blur = { enabled = false }, shadow = { enabled = false } }, misc = { vrr = 1 }, render = { direct_scanout = true } })");
            signal_apps(libc::SIGSTOP, &self.cfg.pause_apps);
        } else {
            self.restore_effects();
            signal_apps(libc::SIGCONT, &self.cfg.pause_apps);
        }
    }

    /// Put animations / blur / shadow back the way they were before gaming mode (not simply "on").
    fn restore_effects(&mut self) {
        let saved = self.gaming_saved_path();
        let Ok(raw) = fs::read_to_string(&saved) else {
            return;
        };
        let v: Vec<i64> = raw
            .split_whitespace()
            .filter_map(|x| x.parse().ok())
            .collect();
        if v.len() == 3 && v.iter().all(|&x| x == 0 || x == 1) {
            let b = |x: i64| if x == 1 { "true" } else { "false" };
            let cmd = format!(
                "eval hl.config({{ animations = {{ enabled = {} }}, decoration = {{ blur = {{ enabled = {} }}, shadow = {{ enabled = {} }} }} }})",
                b(v[0]), b(v[1]), b(v[2])
            );
            let _ = self.hypr.query(&cmd);
        } else {
            // a value could not be read earlier: let Hyprland re-apply the config files instead of guessing
            let _ = self.hypr.query("reload");
        }
        let _ = fs::remove_file(&saved);
    }

    /// After a crash / SIGKILL while gaming: apps may still be stopped and effects off. Undo that once at startup
    /// (the first tick puts gaming mode back right away if it is still wanted).
    fn recover(&mut self) {
        signal_apps(libc::SIGCONT, &self.cfg.pause_apps);
        if Path::new(&self.gaming_saved_path()).exists() && !self.gaming_active() {
            self.restore_effects();
        }
    }

    fn apply_mode(&mut self, mode: PowerMode) {
        let last = self.mode;
        println!("Switching to {} mode", mode.name());
        match mode {
            PowerMode::Battery | PowerMode::LowBattery => {
                self.hypr.set_refresh(false);
                self.gpu_runtime_pm(true);
            }
            PowerMode::ACBalanced
            | PowerMode::ACPerformance
            | PowerMode::Gaming
            | PowerMode::GamingBattery => {
                self.hypr.set_refresh(true);
                self.gpu_runtime_pm(false);
            }
            PowerMode::Idle => {
                self.hypr.set_refresh(false);
                self.gpu_runtime_pm(true);
            }
            PowerMode::Thermal => {} // just the profile: leave refresh rate and GPU alone
        }
        if last == Some(PowerMode::Gaming) && mode != PowerMode::Gaming {
            self.gaming_tweaks(false);
        }
        if mode == PowerMode::Gaming {
            self.gaming_tweaks(true);
        }
    }

    fn tick(&mut self) {
        self.reload_config();
        let mut ac = self.ac.online();
        if self.last_ac.is_some_and(|was| was != ac) {
            std::thread::sleep(Duration::from_millis(self.cfg.ac_confirm_ms as u64));
            ac = self.ac.online();
        }
        if self.last_ac.is_some_and(|was| was != ac) {
            self.ac_since = Some(Instant::now());
            self.last_set = None; // apply the profile for the new power source, whatever is set now
            self.idle_streak = 0;
            self.heavy_streak = 0;
            self.perf_hold = 0;
        }
        let mode = self.determine_mode(ac);
        let changed = self.mode != Some(mode);
        let profile = mode.profile(ac);
        let changed_ac = self.last_ac.is_some_and(|was| was != ac);
        self.last_ac = Some(ac);

        self.sync_profile(profile);
        if self.yielded {
            return;
        }
        if changed {
            self.apply_mode(mode);
            self.mode = Some(mode);
        }
        self.tell_battery();
        self.apply_charge_limit(changed_ac);
        self.write_state(mode.name(), profile);
        self.write_reason(mode, ac);
    }

    /// Did the charger go in or out since the last tick? (checked on every power-supply uevent; costs a few tiny reads)
    fn ac_changed(&mut self) -> bool {
        let now = self.ac.online();
        self.last_ac != Some(now)
    }

    /// Never leave apps frozen / animations off if we are stopped while gaming.
    fn shutdown(&mut self) {
        if self.mode == Some(PowerMode::Gaming) {
            self.gaming_tweaks(false);
        }
        let _ = fs::remove_file(&self.state_path);
    }
}

// ---------------------------------------------------------------------------------------------
// main: single instance + one poll() loop (IPC wake-up, SIGTERM/SIGINT/SIGHUP, 15 s timer)
// ---------------------------------------------------------------------------------------------

/// A signalfd for the termination signals (replaces a signal-handler thread). Signals are only
/// blocked once the fd exists, so a failure here leaves default signal handling intact.
fn termination_signalfd() -> RawFd {
    // SAFETY: set is zeroed and then initialised by sigemptyset; every pointer is to a live local.
    unsafe {
        let mut set: libc::sigset_t = std::mem::zeroed();
        libc::sigemptyset(&mut set);
        for s in [libc::SIGTERM, libc::SIGINT, libc::SIGHUP] {
            libc::sigaddset(&mut set, s);
        }
        let fd = libc::signalfd(-1, &set, libc::SFD_NONBLOCK | libc::SFD_CLOEXEC);
        if fd >= 0 {
            libc::sigprocmask(libc::SIG_BLOCK, &set, std::ptr::null_mut());
        }
        fd
    }
}

/// Kernel uevents (netlink group 1, readable without root): the charger going in or out arrives as a `power_supply`
/// event, so Auto reacts at once instead of up to 15 s later, and the poll timer can stay slow. -1 when unavailable
/// (poll() ignores a negative fd, and the timer alone still works).
fn uevent_socket() -> RawFd {
    // SAFETY: socket/bind are given a zeroed sockaddr_nl of the right size; the fd is closed again if bind fails.
    unsafe {
        let fd = libc::socket(
            libc::AF_NETLINK,
            libc::SOCK_DGRAM | libc::SOCK_CLOEXEC | libc::SOCK_NONBLOCK,
            libc::NETLINK_KOBJECT_UEVENT,
        );
        if fd < 0 {
            return -1;
        }
        let mut addr: libc::sockaddr_nl = std::mem::zeroed();
        addr.nl_family = libc::AF_NETLINK as libc::sa_family_t;
        addr.nl_groups = 1;
        let rc = libc::bind(
            fd,
            &addr as *const libc::sockaddr_nl as *const libc::sockaddr,
            std::mem::size_of::<libc::sockaddr_nl>() as libc::socklen_t,
        );
        if rc < 0 {
            libc::close(fd);
            return -1;
        }
        fd
    }
}

/// Read every queued uevent; true if any of them was about a power supply.
fn drain_power_uevents(fd: RawFd) -> bool {
    const NEEDLE: &[u8] = b"SUBSYSTEM=power_supply";
    let mut buf = [0u8; 2048];
    let mut seen = false;
    for _ in 0..256 {
        // SAFETY: the pointer and length describe the live `buf`.
        let n = unsafe { libc::recv(fd, buf.as_mut_ptr().cast(), buf.len(), libc::MSG_DONTWAIT) };
        if n < 0 {
            // a queue overflow (ENOBUFS) may have eaten a power event: assume one; anything else (EAGAIN) = drained
            if io::Error::last_os_error().raw_os_error() == Some(libc::ENOBUFS) {
                seen = true;
                continue;
            }
            break;
        }
        if n == 0 {
            break;
        }
        if buf[..n as usize].windows(NEEDLE.len()).any(|w| w == NEEDLE) {
            seen = true;
        }
    }
    seen
}

fn main() {
    let runtime = runtime_dir();
    let lock_path = format!("{runtime}/power-manager.lock.sock");

    // Another instance running? Poke it so it re-evaluates now, then exit.
    if let Ok(mut s) = UnixStream::connect(&lock_path) {
        let _ = s.write_all(b"wakeup");
        println!("Another instance is running, sent wakeup signal.");
        return;
    }
    let _ = fs::remove_file(&lock_path); // stale socket left by a crash
    let listener = match UnixListener::bind(&lock_path) {
        Ok(l) => l,
        Err(e) => {
            eprintln!("Failed to bind lock socket ({e}). Exiting.");
            return;
        }
    };
    let _ = listener.set_nonblocking(true);

    let sfd = termination_signalfd();
    let ufd = uevent_socket();
    let mut pfds = [
        libc::pollfd {
            fd: listener.as_raw_fd(),
            events: libc::POLLIN,
            revents: 0,
        },
        libc::pollfd {
            fd: sfd,
            events: libc::POLLIN,
            revents: 0,
        }, // a negative fd is ignored by poll()
        libc::pollfd {
            fd: ufd,
            events: libc::POLLIN,
            revents: 0,
        },
    ];

    println!("Power Manager Daemon started...");
    let mut daemon = Daemon::new(&runtime);
    daemon.recover();
    daemon.write_state("starting", "-");

    let mut next_tick = Instant::now();
    loop {
        if Instant::now() >= next_tick {
            daemon.tick();
            if daemon.yielded {
                break; // you changed the profile yourself: Auto leaves it alone and exits (see sync_profile)
            }
            next_tick = Instant::now() + Duration::from_secs(daemon.cfg.poll_seconds as u64);
        }

        for p in pfds.iter_mut() {
            p.revents = 0;
        }
        let wait = next_tick.saturating_duration_since(Instant::now());
        let wait_ms = wait.as_millis().min(daemon.cfg.poll_seconds as u128 * 1000) as i32;
        // SAFETY: pointer and length come from the same live pollfd array.
        let n = unsafe { libc::poll(pfds.as_mut_ptr(), pfds.len() as libc::nfds_t, wait_ms) };
        if n > 0 {
            if pfds[1].revents & libc::POLLIN != 0 {
                println!("Received termination signal, cleaning up...");
                break;
            }
            if pfds[0].revents & libc::POLLIN != 0 {
                // any connection is a wake-up; drain them all
                while let Ok((mut s, _)) = listener.accept() {
                    let _ = s.set_nonblocking(true);
                    let _ = s.read(&mut [0u8; 8]);
                }
                next_tick = Instant::now();
            }
            if pfds[2].revents & libc::POLLIN != 0 {
                // a charger plugged / unplugged: look again now. Battery-percentage events change nothing and cost only this check.
                if drain_power_uevents(ufd) && daemon.ac_changed() {
                    next_tick = Instant::now();
                }
            } else if pfds[2].revents & (libc::POLLERR | libc::POLLHUP | libc::POLLNVAL) != 0 {
                pfds[2].fd = -1; // a broken socket must not spin the loop: the timer alone carries on
            }
        }
    }

    daemon.shutdown();
    let _ = fs::remove_file(&lock_path);
    // SAFETY: both fds were opened above and are closed exactly once here.
    unsafe {
        if sfd >= 0 {
            libc::close(sfd);
        }
        if ufd >= 0 {
            libc::close(ufd);
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Tests (cargo test): the parsing that replaced serde_json
// ---------------------------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;

    const MONITORS: &str = r#"[{
	"id": 0,
	"name": "eDP-1",
	"description": "Some Panel \"quoted\"",
	"width": 1920,
	"height": 1080,
	"refreshRate": 143.99800,
	"activeWorkspace": {"id": 1, "name": "1"},
	"solitary": "0",
	"availableModes": ["1920x1080@144.00Hz","1920x1080@60.00Hz","1280x720@240.00Hz"]
},{
	"id": 1,
	"name": "HDMI-A-1",
	"width": 3840,
	"height": 2160,
	"solitary": "0x55d1c0a8b2f0",
	"availableModes": ["3840x2160@60.00Hz"]
}]"#;

    #[test]
    fn monitor_config_picks_internal_panel_and_max_hz_at_current_resolution() {
        let (name, high, low) = parse_monitor_config(MONITORS).unwrap();
        assert_eq!(name, "eDP-1");
        assert_eq!(high, "1920x1080@144"); // not 240: that is another resolution
        assert_eq!(low, "1920x1080@60");
    }

    #[test]
    fn idle_is_balanced_on_the_charger_and_saver_on_battery() {
        assert_eq!(PowerMode::Idle.profile(true), "balanced");
        assert_eq!(PowerMode::Idle.profile(false), "power-saver");
        assert_eq!(PowerMode::Battery.profile(false), "power-saver");
    }

    #[test]
    fn solitary_detects_fullscreen() {
        assert!(any_solitary(MONITORS));
        assert!(!any_solitary(r#"[{"solitary": "0"}]"#));
        assert!(!any_solitary("[]"));
    }

    #[test]
    fn heavy_classes_match_by_substring() {
        let d = Config::default().heavy_classes;
        assert!(heavy_class_present(r#"[{"class": "zen"},{"class": "steam_app_1245620"}]"#, &d));
        assert!(!heavy_class_present(r#"[{"class": "zen","initialClass": "Blender"}]"#, &d));
        assert!(!heavy_class_present("[]", &d));
        assert!(heavy_class_present(r#"[{"class": "mygame"}]"#, &["mygame".to_string()]), "the list is yours to change");
    }

    #[test]
    fn getoption_int_parses() {
        assert_eq!(
            json_int(r#"{"option": "animations:enabled", "int": 1, "set": true}"#),
            Some(1)
        );
        assert_eq!(json_int(r#"{"option":"x","int":0}"#), Some(0));
        assert_eq!(json_int(r#"{"option": "x", "float": 1.0}"#), None);
        assert_eq!(
            json_int(r#"{"option": "animations:enabled", "bool": true, "set": true}"#),
            Some(1)
        );
        assert_eq!(json_int(r#"{"option":"x","bool":false}"#), Some(0));
    }

    #[test]
    fn cpu_line_parses() {
        assert_eq!(
            parse_cpu_line("cpu  100 20 30 800 10 0 0 0 0 0"),
            Some((150, 960))
        );
        assert_eq!(parse_cpu_line("cpu  1 2"), None);
    }

    #[test]
    fn top_objects_ignores_braces_in_strings() {
        let objs = top_objects(r#"[{"a": "}{"},{"b": {"c": 1}}]"#);
        assert_eq!(objs.len(), 2);
    }
}

#[cfg(test)]
mod config_tests {
    use super::*;

    #[test]
    fn defaults_are_the_old_constants() {
        let c = Config::default();
        assert_eq!(c.cpu_heavy, CPU_HEAVY_PCT);
        assert_eq!(c.idle_polls, IDLE_POLLS_REQUIRED);
        assert_eq!(c.thermal_throttle, THERMAL_THROTTLE_TEMP);
    }

    #[test]
    fn config_parses_and_ignores_nonsense() {
        let c = Config::parse("# comment\ncpu_heavy = 55\nidle_polls=4 # two minutes\nlow_battery = 30\nbogus = 1\nthermal_throttle = 999\ncpu_idle = abc\n");
        assert_eq!(c.cpu_heavy, 55.0);
        assert_eq!(c.idle_polls, 4);
        assert_eq!(c.low_battery, 30);
        assert_eq!(c.thermal_throttle, THERMAL_THROTTLE_TEMP, "out of range is ignored");
        assert_eq!(c.cpu_idle, CPU_IDLE_PCT, "not a number is ignored");
    }

    #[test]
    fn config_keeps_thermal_recovery_below_the_limit() {
        let c = Config::parse("thermal_throttle = 70\nthermal_recover = 80\n");
        assert!(c.thermal_recover < c.thermal_throttle);
        let c = Config::parse("low_battery = 10\ncritical_battery = 30\n");
        assert_eq!(c.critical_battery, 10);
    }

    #[test]
    fn battery_level_has_hysteresis() {
        let c = Config::default(); // low 20, critical 8
        assert_eq!(battery_level(50, Level::Ok, &c), Level::Ok);
        assert_eq!(battery_level(20, Level::Ok, &c), Level::Low);
        assert_eq!(battery_level(24, Level::Low, &c), Level::Low, "stays low until 5 points above");
        assert_eq!(battery_level(26, Level::Low, &c), Level::Ok);
        assert_eq!(battery_level(8, Level::Low, &c), Level::Critical);
        assert_eq!(battery_level(12, Level::Critical, &c), Level::Critical);
        assert_eq!(battery_level(14, Level::Critical, &c), Level::Low);
        let off = Config::parse("low_battery = 0");
        assert_eq!(battery_level(3, Level::Ok, &off), Level::Ok, "0 turns the saver off");
    }

    #[test]
    fn config_reads_names_lists_and_timings() {
        let c = Config::parse("monitor = DP-2\npause_apps = spotify, firefox ,\nheavy_classes = blender\npoll_seconds = 30\nrefresh_low = 48\nac_grace_s = 2\n");
        assert_eq!(c.monitor, "DP-2");
        assert_eq!(c.pause_apps, vec!["spotify", "firefox"]);
        assert_eq!(c.heavy_classes, vec!["blender"]);
        assert_eq!(c.poll_seconds, 30);
        assert_eq!(c.refresh_low, 48);
        assert_eq!(c.ac_grace_s, 40, "out of range (2 < 5) is ignored");
    }

    #[test]
    fn charge_limit_is_off_until_asked_and_checked() {
        assert_eq!(Config::default().charge_limit, 0);
        assert_eq!(Config::parse("charge_limit = 80").charge_limit, 80);
        assert_eq!(Config::parse("charge_limit = 100").charge_limit, 100);
        assert_eq!(Config::parse("charge_limit = 20").charge_limit, 0, "below 50 is refused, not applied");
        assert_eq!(Config::parse("charge_limit = 130").charge_limit, 0);
    }

    #[test]
    fn update_conf_keeps_everything_else() {
        let dir = std::env::temp_dir().join(format!("pm-test-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let f = dir.join("power.conf");
        let f = f.to_str().unwrap();
        fs::write(f, "# mine\ncpu_heavy = 50 # busy\nlow_battery = 30\n").unwrap();
        update_conf(f, "cpu_heavy", "62").unwrap();
        update_conf(f, "cpu_idle", "18").unwrap();
        let t = fs::read_to_string(f).unwrap();
        assert!(t.contains("# mine") && t.contains("low_battery = 30") && t.contains("cpu_heavy = 62") && t.contains("cpu_idle = 18"));
        assert!(!t.contains("= 50"));
        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn learned_levels_follow_the_load_and_stay_sane() {
        let mut quiet = [0u32; 20];
        quiet[0] = 800; // 0..5 %
        quiet[1] = 150;
        quiet[6] = 50; // sometimes 30..35 %
        let (idle, heavy) = learned_levels(&quiet);
        assert!((8.0..=35.0).contains(&idle) && idle <= 10.0, "mostly idle machine: low quiet level, got {idle}");
        assert!(heavy >= idle + 10.0 && heavy >= 30.0);
        let mut busy = [0u32; 20];
        busy[10] = 500; // 50..55 %
        busy[16] = 500; // 80..85 %
        let (idle, heavy) = learned_levels(&busy);
        assert_eq!(idle, 35.0, "clamped");
        assert_eq!(heavy, 70.0, "clamped");
        assert_eq!(learned_levels(&[0; 20]).0, 8.0, "no data: the lowest sane value, never a crash");
    }

    #[test]
    fn adaptive_is_on_unless_switched_off() {
        assert!(Config::default().adaptive);
        assert!(!Config::parse("adaptive = 0").adaptive);
    }

    #[test]
    fn nothing_is_frozen_unless_asked() {
        assert!(Config::default().pause_apps.is_empty());
    }

    #[test]
    fn refresh_rates_come_from_the_panel() {
        assert_eq!(pick_rates(&[60, 144], 0, 0), (144, 60));
        assert_eq!(pick_rates(&[48, 120], 0, 0), (120, 48), "no 60 offered: the lowest");
        assert_eq!(pick_rates(&[60], 0, 0), (60, 60), "a fixed-rate panel just stays");
        assert_eq!(pick_rates(&[60, 165], 144, 40), (144, 40), "asked-for rates win");
    }

    #[test]
    fn a_screen_with_no_size_is_not_guessed() {
        assert!(parse_monitor_detail("[{\"name\": \"eDP-1\"}]", &Config::default()).is_none());
    }
}
