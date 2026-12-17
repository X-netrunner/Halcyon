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

const DEFAULT_MONITOR: &str = "eDP-1";
const DEFAULT_RES_HIGH: &str = "1920x1080@144";
const DEFAULT_RES_LOW: &str = "1920x1080@60";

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
const POLL_MS: i32 = 15_000;
/// After heavy load ends on AC, stay in performance this many more polls (~2 min) so a short pause between two bursts does not flap the profile.
const PERF_HOLD_POLLS: u32 = 8;
/// A charger reading that differs from the last one is read again after this long before it is believed.
const AC_CONFIRM: Duration = Duration::from_secs(2);
/// For this long after plugging / unplugging, a profile changed by something else is the firmware or a system service
/// reacting to the charger, not you: Auto sets its own again and does not step aside.
const AC_GRACE: Duration = Duration::from_secs(40);
/// Re-enumerate input devices every N polls (~5 min) so hot-plugged mice/keyboards are picked up.
const RESCAN_POLLS: u32 = 20;
/// Ignore CPU deltas covering fewer than this many jiffies (an early wake-up would give noisy percentages).
const MIN_CPU_TICKS: u64 = 100;
/// nvidia-smi costs ~0.2 s of CPU per start: ask every Nth poll and reuse the answer.
const GPU_QUERY_EVERY: u32 = 3;

const PAUSE_APPS: &[&str] = &[
    "zen-bin",
    "spotify",
    "qbittorrent",
    "telegram-desktop",
    "code",
];
const HEAVY_CLASSES: &[&str] = &[
    "steam_app",
    "gamescope",
    "Lutris",
    "heroic",
    "Minecraft",
    "Blender",
];

const GAMEMODE_FLAG: &str = "/dev/shm/halcyon-gamemode";
const DIM_FLAG: &str = "/dev/shm/halcyon-dim";

const DGPU_CONTROL: [&str; 2] = [
    "/sys/bus/pci/devices/0000:01:00.0/power/control",
    "/sys/bus/pci/devices/0000:01:00.1/power/control",
];
const DGPU_STATUS: &str = "/sys/bus/pci/devices/0000:01:00.0/power/runtime_status";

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
        }
    }

    /// The power-profiles-daemon profile this mode asserts.
    fn profile(self, ac: bool) -> &'static str {
        match self {
            PowerMode::Battery => "power-saver",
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

/// Send `sig` to every process of ours whose name is in PAUSE_APPS (one /proc pass, no pkill spawns).
/// `comm` is truncated to 15 bytes by the kernel, so long names are compared truncated too.
fn signal_apps(sig: i32) {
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
        if !PAUSE_APPS.iter().any(|a| comm == &a[..a.len().min(15)]) {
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
fn heavy_class_present(json: &str) -> bool {
    let mut pos = 0;
    while let Some(class) = next_str(json, "\"class\"", &mut pos) {
        if HEAVY_CLASSES.iter().any(|h| class.contains(h)) {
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
    let (name, high, low, _, _) = parse_monitor_detail(json)?;
    Some((name, high, low))
}

/// `j/monitors` -> (name, "WxH@maxHz", "WxH@60", "XxY", scale) preserving multi-monitor position and HiDPI scale.
fn parse_monitor_detail(json: &str) -> Option<(String, String, String, String, f64)> {
    let objs = top_objects(json);
    let m = objs
        .iter()
        .copied()
        .find(|o| first_str(o, "name").is_some_and(|n| n.starts_with("eDP")))
        .or_else(|| objs.first().copied())?;

    let name = first_str(m, "name").unwrap_or(DEFAULT_MONITOR);
    let w = num_field(m, "width").unwrap_or(1920.0) as u64;
    let h = num_field(m, "height").unwrap_or(1080.0) as u64;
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
    let max_hz = modes
        .split('"')
        .skip(1)
        .step_by(2)
        .filter_map(|s| s.strip_prefix(prefix.as_str()))
        .filter_map(|r| {
            let end = r.find(|c: char| !c.is_ascii_digit()).unwrap_or(r.len());
            r[..end].parse::<u64>().ok()
        })
        .max()
        .or_else(|| num_field(m, "refreshRate").map(|r| r.round() as u64))
        .unwrap_or(144);

    Some((
        name.to_string(),
        format!("{w}x{h}@{max_hz}"),
        format!("{w}x{h}@60"),
        format!("{x}x{y}"),
        scale,
    ))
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

    fn heavy_window(&mut self) -> bool {
        self.query("j/clients")
            .is_some_and(|j| heavy_class_present(&j))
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
                .and_then(|j| parse_monitor_detail(&j))
            {
                self.monitor_cfg = Some(cfg);
            }
            let (name, res_high, res_low, pos, scale) =
                self.monitor_cfg.as_ref().cloned().unwrap_or_else(|| {
                    (
                        DEFAULT_MONITOR.to_string(),
                        DEFAULT_RES_HIGH.to_string(),
                        DEFAULT_RES_LOW.to_string(),
                        "0x0".to_string(),
                        1.0,
                    )
                });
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
        None => {
            !Path::new(DGPU_STATUS).exists()
                || read_trim(DGPU_STATUS, &mut b).is_none_or(|s| s.starts_with("suspend"))
        }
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
                GAMING_THROTTLE_TEMP
            } else {
                THERMAL_THROTTLE_TEMP
            };
            let holding = self.mode == Some(PowerMode::Thermal) && t > THERMAL_RECOVER_TEMP;
            if holding || t > limit {
                return PowerMode::Thermal;
            }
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
        let input = self.input.active();
        let quiet = cpu < CPU_IDLE_PCT && gpu < GPU_IDLE_PCT;

        // ... Hyprland is only asked when its answer can still change the outcome.
        if !ac {
            // Only enter Idle (dimmed) after sustained inactivity on battery
            if !input && quiet && !self.hypr.heavy_window() {
                self.idle_streak = (self.idle_streak + 1).min(IDLE_POLLS_REQUIRED);
                if self.idle_streak >= IDLE_POLLS_REQUIRED {
                    return PowerMode::Idle;
                }
            } else {
                self.idle_streak = 0;
            }
            self.perf_hold = 0;
            return PowerMode::Battery;
        }

        // AC: heavy AI/compile/video work -> performance. (If we get past this, no heavy window exists.)
        let busy = cpu > CPU_HEAVY_PCT || gpu > GPU_HEAVY_PCT;
        self.heavy_streak = if busy {
            (self.heavy_streak + 1).min(HEAVY_POLLS_REQUIRED)
        } else {
            0
        };
        let sustained = busy
            && (self.heavy_streak >= HEAVY_POLLS_REQUIRED
                || self.mode == Some(PowerMode::ACPerformance));
        if sustained || self.hypr.heavy_window() {
            self.idle_streak = 0;
            self.perf_hold = PERF_HOLD_POLLS;
            return PowerMode::ACPerformance;
        }
        // load just ended: hold performance a little so two bursts close together do not flap the profile
        if self.mode == Some(PowerMode::ACPerformance) && self.perf_hold > 0 {
            self.perf_hold -= 1;
            return PowerMode::ACPerformance;
        }
        if !input && quiet && !self.hypr.fullscreen() {
            self.idle_streak = (self.idle_streak + 1).min(IDLE_POLLS_REQUIRED);
            if self.idle_streak >= IDLE_POLLS_REQUIRED {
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
                if self.ac_since.is_some_and(|t| t.elapsed() < AC_GRACE) {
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
        if !control_paths.is_empty() {
            for ctrl in control_paths {
                if let Some(s) = ctrl.to_str() {
                    write_sysfs(s, val);
                }
            }
        } else {
            for p in DGPU_CONTROL {
                write_sysfs(p, val);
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
                signal_apps(libc::SIGSTOP);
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
            signal_apps(libc::SIGSTOP);
        } else {
            self.restore_effects();
            signal_apps(libc::SIGCONT);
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
        signal_apps(libc::SIGCONT);
        if Path::new(&self.gaming_saved_path()).exists() && !self.gaming_active() {
            self.restore_effects();
        }
    }

    fn apply_mode(&mut self, mode: PowerMode) {
        let last = self.mode;
        println!("Switching to {} mode", mode.name());
        match mode {
            PowerMode::Battery => {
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
        let mut ac = self.ac.online();
        if self.last_ac.is_some_and(|was| was != ac) {
            std::thread::sleep(AC_CONFIRM);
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
        self.last_ac = Some(ac);

        self.sync_profile(profile);
        if self.yielded {
            return;
        }
        if changed {
            self.apply_mode(mode);
            self.mode = Some(mode);
        }
        self.write_state(mode.name(), profile);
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

    let poll_every = Duration::from_millis(POLL_MS as u64);
    let mut next_tick = Instant::now();
    loop {
        if Instant::now() >= next_tick {
            daemon.tick();
            if daemon.yielded {
                break; // you changed the profile yourself: Auto leaves it alone and exits (see sync_profile)
            }
            next_tick = Instant::now() + poll_every;
        }

        for p in pfds.iter_mut() {
            p.revents = 0;
        }
        let wait = next_tick.saturating_duration_since(Instant::now());
        let wait_ms = wait.as_millis().min(POLL_MS as u128) as i32;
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
        assert!(heavy_class_present(
            r#"[{"class": "zen"},{"class": "steam_app_1245620"}]"#
        ));
        assert!(!heavy_class_present(
            r#"[{"class": "zen","initialClass": "Blender"}]"#
        ));
        assert!(!heavy_class_present("[]"));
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
