//! Steam library: read libraryfolders.vdf + appmanifest_*.acf, find cover art in Steam's local cache, import into the library.

use crate::store::{self, Game};
use crate::util::*;
use crate::vdf;
use std::fs;
use std::path::{Path, PathBuf};

pub struct SteamApp {
    pub appid: String,
    pub name: String,
    pub last_played: u64,
}

/// Steam install roots that exist on this machine (native, the ~/.steam symlinks, Flatpak).
pub fn roots() -> Vec<PathBuf> {
    let h = home();
    let cands = [
        data_home().join("Steam"),
        h.join(".steam/steam"),
        h.join(".steam/root"),
        h.join(".var/app/com.valvesoftware.Steam/.local/share/Steam"),
    ];
    let mut out: Vec<PathBuf> = Vec::new();
    for c in cands {
        if c.join("steamapps").is_dir() {
            let real = fs::canonicalize(&c).unwrap_or(c);
            if !out.contains(&real) {
                out.push(real);
            }
        }
    }
    out
}

/// Every library folder (the Steam root itself plus the extra drives in libraryfolders.vdf).
pub fn libraries() -> Vec<PathBuf> {
    let mut libs: Vec<PathBuf> = Vec::new();
    for root in roots() {
        if !libs.contains(&root) {
            libs.push(root.clone());
        }
        let text =
            fs::read_to_string(root.join("steamapps/libraryfolders.vdf")).unwrap_or_default();
        let v = vdf::parse(&text);
        if let Some(lf) = v.get("libraryfolders") {
            for (_, f) in lf.entries() {
                if let Some(p) = f.str("path") {
                    let p = PathBuf::from(p);
                    if p.is_absolute() && p.join("steamapps").is_dir() && !libs.contains(&p) {
                        libs.push(p);
                    }
                }
            }
        }
    }
    libs
}

/// Steam's own tools show up as "apps": not games.
fn is_tool(name: &str) -> bool {
    let n = name.to_ascii_lowercase();
    n.starts_with("proton ")
        || n == "proton"
        || n.starts_with("steam linux runtime")
        || n.starts_with("steamworks common")
        || n.starts_with("steam controller")
        || n.contains("redistributable")
}

pub fn parse_manifest(text: &str) -> Option<SteamApp> {
    let v = vdf::parse(text);
    let a = v.get("AppState")?;
    let appid = a.str("appid")?.to_string();
    if appid.is_empty() || !appid.chars().all(|c| c.is_ascii_digit()) {
        return None;
    }
    let name = a.str("name")?.to_string();
    // StateFlags bit 4 = fully installed
    let flags: u64 = a
        .str("StateFlags")
        .and_then(|s| s.parse().ok())
        .unwrap_or(0);
    if flags & 4 == 0 || is_tool(&name) {
        return None;
    }
    Some(SteamApp {
        appid,
        name,
        last_played: a
            .str("LastPlayed")
            .and_then(|s| s.parse().ok())
            .unwrap_or(0),
    })
}

pub fn installed_apps() -> Vec<SteamApp> {
    let mut apps: Vec<SteamApp> = Vec::new();
    for lib in libraries() {
        if let Ok(rd) = fs::read_dir(lib.join("steamapps")) {
            for e in rd.flatten() {
                let n = e.file_name().to_string_lossy().to_string();
                if n.starts_with("appmanifest_") && n.ends_with(".acf") {
                    if let Ok(t) = fs::read_to_string(e.path()) {
                        if let Some(a) = parse_manifest(&t) {
                            if !apps.iter().any(|x| x.appid == a.appid) {
                                apps.push(a);
                            }
                        }
                    }
                }
            }
        }
    }
    apps.sort_by_cached_key(|a| a.name.to_lowercase());
    apps
}

/// Portrait art from Steam's local library cache. Old layout: <appid>_library_600x900.jpg; new layout: <appid>/<hash>/library_600x900.jpg.
pub fn find_cover(appid: &str) -> Option<PathBuf> {
    if !appid.chars().all(|c| c.is_ascii_digit()) {
        return None;
    }
    for root in roots() {
        let cache = root.join("appcache/librarycache");
        for name in [
            format!("{appid}_library_600x900.jpg"),
            format!("{appid}_library_capsule.jpg"),
            format!("{appid}_header.jpg"),
        ] {
            let p = cache.join(&name);
            if p.is_file() {
                return Some(p);
            }
        }
        let dir = cache.join(appid);
        if dir.is_dir() {
            for want in ["library_600x900.jpg", "library_capsule.jpg", "header.jpg"] {
                if let Some(p) = find_file(&dir, want, 2) {
                    return Some(p);
                }
            }
        }
    }
    None
}

fn find_file(dir: &Path, name: &str, depth: u32) -> Option<PathBuf> {
    let rd = fs::read_dir(dir).ok()?;
    let mut subs = Vec::new();
    for e in rd.flatten() {
        let p = e.path();
        if p.is_file() && p.file_name().map(|n| n == name).unwrap_or(false) {
            return Some(p);
        }
        if p.is_dir() {
            subs.push(p);
        }
    }
    if depth > 0 {
        for s in subs {
            if let Some(f) = find_file(&s, name, depth - 1) {
                return Some(f);
            }
        }
    }
    None
}

pub fn id_for(appid: &str) -> String {
    format!("steam-{appid}")
}

/// Add new Steam games, refresh names and art, drop entries whose game was uninstalled. Own settings are kept.
pub fn import() -> Result<(usize, usize, usize), String> {
    if roots().is_empty() {
        return Err(
            "no Steam installation found (looked in ~/.local/share/Steam, ~/.steam, Flatpak)"
                .into(),
        );
    }
    let apps = installed_apps();
    let (mut added, mut updated, mut removed) = (0, 0, 0);
    for a in &apps {
        let id = id_for(&a.appid);
        let cover = find_cover(&a.appid)
            .map(|p| p.to_string_lossy().to_string())
            .unwrap_or_default();
        match Game::load(&id) {
            Ok(mut g) => {
                let before = (g.name.clone(), g.cover.clone());
                g.name = a.name.clone();
                // Steam's cache has no art for this game: keep the art `hgl art` fetched earlier instead of wiping it
                let keep = cover.is_empty() && !g.cover.is_empty() && Path::new(&g.cover).is_file();
                if !keep {
                    g.cover = cover;
                }
                g.last_played = g.last_played.max(a.last_played);
                if before != (g.name.clone(), g.cover.clone()) {
                    updated += 1;
                }
                g.save()?;
            }
            Err(_) => {
                let mut g = Game::new(&id, &a.name, "steam");
                g.appid = a.appid.clone();
                g.cover = cover;
                g.last_played = a.last_played;
                g.wrappers.clear();
                g.save()?;
                added += 1;
            }
        }
    }
    for g in store::all_games() {
        if g.source == "steam" && !apps.iter().any(|a| a.appid == g.appid) {
            Game::remove(&g.id)?;
            removed += 1;
        }
    }
    Ok((added, updated, removed))
}

/// The wine/game processes Steam started for this app: they carry SteamGameId in their environment.
pub fn game_pids(appid: &str) -> Vec<u32> {
    let want = format!("SteamGameId={appid}");
    let mut v = Vec::new();
    for (pid, _) in processes() {
        if let Ok(env) = fs::read(format!("/proc/{pid}/environ")) {
            if env.split(|b| *b == 0).any(|e| e == want.as_bytes()) {
                v.push(pid);
            }
        }
    }
    v
}

// ---------------------------------------------------------------- Proton per game (Steam's CompatToolMapping)

/// Steam keeps "which compatibility tool does this game use" in <root>/config/config.vdf, under
/// InstallConfigStore > Software > Valve > Steam > CompatToolMapping > <appid> > name. Steam holds that file in memory and
/// rewrites it when it exits, so it is only edited while Steam is not running.
pub fn config_paths() -> Vec<PathBuf> {
    roots()
        .into_iter()
        .map(|r| r.join("config/config.vdf"))
        .filter(|p| p.is_file())
        .collect()
}

/// The Steam client itself is running (its process is called `steam`).
pub fn steam_running() -> bool {
    // a finished process that nobody has collected yet (state Z) is not a running Steam
    processes().iter().any(|(pid, c)| {
        c == "steam"
            && fs::read_to_string(format!("/proc/{pid}/stat"))
                .ok()
                .and_then(|t| t.rsplit_once(')').map(|r| r.1.trim_start().starts_with('Z')))
                != Some(true)
    })
}

/// The tool Steam has set for this game right now ("" when none: Steam decides by itself).
pub fn compat_tool(appid: &str) -> String {
    for p in config_paths() {
        let Ok(text) = fs::read_to_string(&p) else {
            continue;
        };
        if let Some(n) = mapping_in(&text, appid) {
            return n;
        }
    }
    String::new()
}

fn mapping_in(text: &str, appid: &str) -> Option<String> {
    let v = vdf::parse(text);
    let steam = v
        .get("InstallConfigStore")?
        .get("Software")?
        .get("Valve")?
        .get("Steam")?;
    steam
        .get("CompatToolMapping")?
        .get(appid)?
        .str("name")
        .map(|s| s.to_string())
        .filter(|s| !s.is_empty())
}

/// The quoted words on a line (a key line has one, a key-value line two).
fn quoted(line: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut cur = String::new();
    let mut inside = false;
    let mut chars = line.trim().chars();
    while let Some(c) = chars.next() {
        match (inside, c) {
            (false, '"') => inside = true,
            (true, '"') => {
                out.push(std::mem::take(&mut cur));
                inside = false;
            }
            (true, '\\') => {
                if let Some(n) = chars.next() {
                    cur.push(n);
                }
            }
            (true, c) => cur.push(c),
            _ => {}
        }
    }
    out
}

/// (line of the key, line of "{", line of the matching "}") of the direct child block `key` inside lines[from..to].
fn child_block(lines: &[String], from: usize, to: usize, key: &str) -> Option<(usize, usize, usize)> {
    let mut depth = 0i32;
    let mut i = from;
    while i < to {
        let t = lines[i].trim();
        if t == "{" {
            depth += 1;
        } else if t == "}" {
            depth -= 1;
        } else if depth == 0 {
            let q = quoted(t);
            if q.len() == 1 && q[0].eq_ignore_ascii_case(key) {
                let mut o = i + 1;
                while o < to && lines[o].trim().is_empty() {
                    o += 1;
                }
                if o < to && lines[o].trim() == "{" {
                    let mut d = 1i32;
                    let mut j = o + 1;
                    while j < to {
                        match lines[j].trim() {
                            "{" => d += 1,
                            "}" => {
                                d -= 1;
                                if d == 0 {
                                    return Some((i, o, j));
                                }
                            }
                            _ => {}
                        }
                        j += 1;
                    }
                    return None;
                }
            }
        }
        i += 1;
    }
    None
}

fn indent_of(line: &str) -> String {
    line.chars().take_while(|c| *c == '\t' || *c == ' ').collect()
}

/// Valve's tool names: letters, digits, dot, dash, underscore (the name goes into a text file).
pub fn valid_tool_name(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 120
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_'))
}

/// config.vdf's text with the compatibility tool of `appid` set to `tool` (None: the entry removed). Only that entry changes.
pub fn set_mapping(text: &str, appid: &str, tool: Option<&str>) -> Result<String, String> {
    if !appid.chars().all(|c| c.is_ascii_digit()) || appid.is_empty() {
        return Err("not a Steam appid".into());
    }
    if let Some(t) = tool {
        if !valid_tool_name(t) {
            return Err(format!("not a usable tool name: {t}"));
        }
    }
    let had_nl = text.ends_with('\n');
    let mut lines: Vec<String> = text.lines().map(|l| l.to_string()).collect();
    let n = lines.len();
    let bad = || "config.vdf has a layout hgl does not recognise".to_string();
    let (_, o1, c1) = child_block(&lines, 0, n, "InstallConfigStore").ok_or_else(bad)?;
    let (_, o2, c2) = child_block(&lines, o1 + 1, c1, "Software").ok_or_else(bad)?;
    let (_, o3, c3) = child_block(&lines, o2 + 1, c2, "Valve").ok_or_else(bad)?;
    let (_, o4, c4) = child_block(&lines, o3 + 1, c3, "Steam").ok_or_else(bad)?;
    let base = indent_of(&lines[o4]);
    let one = "\t";
    let map = child_block(&lines, o4 + 1, c4, "CompatToolMapping");
    let (mk, mo, mc) = match map {
        Some(m) => m,
        None => {
            let Some(t) = tool else {
                return Ok(text.to_string()); // nothing to remove
            };
            let ins = vec![
                format!("{base}{one}\"CompatToolMapping\""),
                format!("{base}{one}{{"),
                format!("{base}{one}{one}\"{appid}\""),
                format!("{base}{one}{one}{{"),
                format!("{base}{one}{one}{one}\"name\"\t\t\"{t}\""),
                format!("{base}{one}{one}{one}\"config\"\t\t\"\""),
                format!("{base}{one}{one}{one}\"priority\"\t\t\"250\""),
                format!("{base}{one}{one}}}"),
                format!("{base}{one}}}"),
            ];
            for (k, l) in ins.into_iter().enumerate() {
                lines.insert(c4 + k, l);
            }
            return finish_text(lines, had_nl);
        }
    };
    let mind = indent_of(&lines[mk]);
    match child_block(&lines, mo + 1, mc, appid) {
        Some((ek, eo, ec)) => match tool {
            None => {
                lines.drain(ek..=ec);
            }
            Some(t) => {
                let mut done = false;
                for l in eo + 1..ec {
                    let q = quoted(&lines[l]);
                    if q.len() == 2 && q[0].eq_ignore_ascii_case("name") {
                        lines[l] = format!("{}\"name\"\t\t\"{t}\"", indent_of(&lines[l]));
                        done = true;
                        break;
                    }
                }
                if !done {
                    let ind = format!("{}{one}", indent_of(&lines[eo]));
                    lines.insert(eo + 1, format!("{ind}\"name\"\t\t\"{t}\""));
                }
            }
        },
        None => {
            let Some(t) = tool else {
                return Ok(text.to_string());
            };
            let e = format!("{mind}{one}");
            let ins = vec![
                format!("{e}\"{appid}\""),
                format!("{e}{{"),
                format!("{e}{one}\"name\"\t\t\"{t}\""),
                format!("{e}{one}\"config\"\t\t\"\""),
                format!("{e}{one}\"priority\"\t\t\"250\""),
                format!("{e}}}"),
            ];
            for (k, l) in ins.into_iter().enumerate() {
                lines.insert(mc + k, l);
            }
        }
    }
    finish_text(lines, had_nl)
}

fn finish_text(lines: Vec<String>, nl: bool) -> Result<String, String> {
    let mut t = lines.join("\n");
    if nl {
        t.push('\n');
    }
    Ok(t)
}

/// Set (or with None: clear) the game's compatibility tool in every Steam install's config.vdf. Steam must not be running.
/// The edit is checked by reading the result back before it replaces the file; the first time, the original is kept as
/// config.vdf.hgl-bak.
pub fn write_compat_tool(appid: &str, tool: Option<&str>) -> Result<usize, String> {
    if steam_running() {
        return Err("Steam is running".into());
    }
    let paths = config_paths();
    if paths.is_empty() {
        return Err("Steam's config.vdf was not found: start Steam once, then try again".into());
    }
    let mut n = 0;
    for p in paths {
        let text = fs::read_to_string(&p).map_err(|e| format!("cannot read {}: {e}", p.display()))?;
        let new = set_mapping(&text, appid, tool)?;
        if new == text {
            continue;
        }
        let back = mapping_in(&new, appid);
        if back.as_deref() != tool {
            return Err("the edited config.vdf did not read back right; nothing was written".into());
        }
        let bak = p.with_extension("vdf.hgl-bak");
        if !bak.exists() {
            let _ = fs::copy(&p, &bak);
        }
        let tmp = p.with_extension("vdf.hgl-tmp");
        fs::write(&tmp, &new).map_err(|e| format!("cannot write {}: {e}", tmp.display()))?;
        fs::rename(&tmp, &p).map_err(|e| format!("cannot replace {}: {e}", p.display()))?;
        n += 1;
    }
    Ok(n)
}

// ---------------------------------------------------------------- Steam LaunchOptions (userdata/*/config/localconfig.vdf)

pub fn localconfig_paths() -> Vec<PathBuf> {
    let mut out = Vec::new();
    for root in roots() {
        let ud = root.join("userdata");
        let Ok(rd) = fs::read_dir(&ud) else {
            continue;
        };
        for e in rd.flatten() {
            let p = e.path().join("config/localconfig.vdf");
            if p.is_file() && !out.contains(&p) {
                out.push(p);
            }
        }
    }
    out
}

pub fn launch_options_in(text: &str, appid: &str) -> Option<String> {
    let v = vdf::parse(text);
    v.get("UserLocalConfigStore")?
        .get("Software")?
        .get("Valve")?
        .get("Steam")?
        .get("apps")?
        .get(appid)?
        .str("LaunchOptions")
        .map(|s| s.to_string())
}

pub fn current_launch_options(appid: &str) -> String {
    for p in localconfig_paths() {
        if let Ok(text) = fs::read_to_string(&p) {
            if let Some(o) = launch_options_in(&text, appid) {
                return o;
            }
        }
    }
    String::new()
}

/// True if `g` has any launch-option overrides (env, wayland, wrappers, gamescope, args).
pub fn has_launch_overrides(g: &Game) -> bool {
    !g.env.is_empty()
        || g.wayland
        || !g.wrappers.is_empty()
        || !g.gamescope.is_empty()
        || !g.args.is_empty()
}

/// Merge `hgl` settings on top of `existing` Steam LaunchOptions:
/// - Steam-only env vars (not set in `hgl`) are kept.
/// - Any env var, wrapper, gamescope, or args set in `hgl` overrides Steam's.
pub fn merge_launch_options(existing: &str, g: &Game) -> String {
    if !has_launch_overrides(g) {
        return existing.to_string();
    }
    let tokens = shell_split(existing);
    let cmd_idx = tokens.iter().position(|t| t == "%command%");
    let (prefix, suffix) = match cmd_idx {
        Some(i) => (&tokens[..i], &tokens[i + 1..]),
        None => (&tokens[..], &[][..]),
    };

    // Strip any existing `gamescope ... --` from Steam prefix if hgl sets gamescope
    let prefix_slice: &[String] = if !g.gamescope.is_empty() {
        if let Some(gs) = prefix.iter().position(|t| t == "gamescope") {
            if let Some(dd) = prefix[gs..].iter().position(|t| t == "--") {
                // Keep tokens before gamescope + after `--` (simple approach: skip gamescope..=--)
                // Since env vars usually precede gamescope, we filter below instead
                let _ = dd;
            }
        }
        prefix
    } else {
        prefix
    };

    let mut steam_envs: Vec<(String, String)> = Vec::new();
    let mut steam_other: Vec<String> = Vec::new();
    let mut in_gamescope = false;
    for t in prefix_slice {
        if !g.gamescope.is_empty() && t == "gamescope" {
            in_gamescope = true;
            continue;
        }
        if in_gamescope {
            if t == "--" {
                in_gamescope = false;
            }
            continue;
        }
        if t == "gamemoderun" || t == "mangohud" {
            if !g.wrappers.is_empty() {
                continue; // hgl wrappers override Steam wrappers
            }
        }
        if let Some((k, v)) = t.split_once('=') {
            if !k.is_empty()
                && k.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
                && !k.starts_with('-')
            {
                let overridden = g.env.iter().any(|(hk, _)| hk == k)
                    || (g.wayland && k == "PROTON_ENABLE_WAYLAND");
                if !overridden {
                    steam_envs.push((k.to_string(), v.to_string()));
                }
                continue;
            }
        }
        steam_other.push(t.clone());
    }

    let mut out: Vec<String> = Vec::new();
    for (k, v) in steam_envs {
        out.push(format!("{k}={}", quote_arg(&v)));
    }
    for (k, v) in &g.env {
        out.push(format!("{k}={}", quote_arg(v)));
    }
    if g.wayland && !g.env.iter().any(|(k, _)| k == "PROTON_ENABLE_WAYLAND") {
        out.push("PROTON_ENABLE_WAYLAND=1".into());
    }

    let mango = g.wrapper_on("mangohud") && have("mangohud");
    if !g.gamescope.is_empty() && have("gamescope") {
        out.push("gamescope".into());
        out.extend(crate::run::gamescope_args(&g.gamescope));
        if mango {
            out.push("--mangoapp".into());
        }
        out.push("--".into());
    } else if mango {
        out.push("mangohud".into());
    }
    if g.wrapper_on("gamemode") && have("gamemoderun") {
        out.push("gamemoderun".into());
    }
    out.extend(steam_other);
    out.push("%command%".into());
    if !g.args.is_empty() {
        out.extend(shell_split(&g.args));
    } else {
        out.extend(suffix.iter().cloned());
    }
    out.join(" ")
}

fn quote_arg(s: &str) -> String {
    if !s.is_empty()
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || "/._-=:+,@%".contains(c))
    {
        s.to_string()
    } else {
        format!("'{}'", s.replace('\'', "'\\''"))
    }
}

fn escape_vdf(s: &str) -> String {
    s.replace('\\', "\\\\").replace('"', "\\\"")
}

pub fn set_launch_options(text: &str, appid: &str, opts: &str) -> Result<String, String> {
    if !appid.chars().all(|c| c.is_ascii_digit()) || appid.is_empty() {
        return Err("not a Steam appid".into());
    }
    let had_nl = text.ends_with('\n');
    let mut lines: Vec<String> = text.lines().map(|l| l.to_string()).collect();
    let n = lines.len();
    let bad = || "localconfig.vdf has a layout hgl does not recognise".to_string();
    let (_, o1, c1) = child_block(&lines, 0, n, "UserLocalConfigStore").ok_or_else(bad)?;
    let (_, o2, c2) = child_block(&lines, o1 + 1, c1, "Software").ok_or_else(bad)?;
    let (_, o3, c3) = child_block(&lines, o2 + 1, c2, "Valve").ok_or_else(bad)?;
    let (_, o4, c4) = child_block(&lines, o3 + 1, c3, "Steam").ok_or_else(bad)?;
    let (_, o5, c5) = child_block(&lines, o4 + 1, c4, "apps").ok_or_else(bad)?;
    let escaped = escape_vdf(opts);
    match child_block(&lines, o5 + 1, c5, appid) {
        Some((_, eo, ec)) => {
            let mut done = false;
            for l in eo + 1..ec {
                let q = quoted(&lines[l]);
                if q.len() == 2 && q[0].eq_ignore_ascii_case("LaunchOptions") {
                    lines[l] = format!("{}\"LaunchOptions\"\t\t\"{escaped}\"", indent_of(&lines[l]));
                    done = true;
                    break;
                }
            }
            if !done {
                let ind = format!("{}\t", indent_of(&lines[eo]));
                lines.insert(eo + 1, format!("{ind}\"LaunchOptions\"\t\t\"{escaped}\""));
            }
        }
        None => {
            let ind = format!("{}\t", indent_of(&lines[o5]));
            let ins = vec![
                format!("{ind}\"{appid}\""),
                format!("{ind}{{"),
                format!("{ind}\t\"LaunchOptions\"\t\t\"{escaped}\""),
                format!("{ind}}}"),
            ];
            for (k, l) in ins.into_iter().enumerate() {
                lines.insert(c5 + k, l);
            }
        }
    }
    finish_text(lines, had_nl)
}

pub fn write_launch_options(g: &Game) -> Result<usize, String> {
    if !has_launch_overrides(g) {
        return Ok(0);
    }
    if steam_running() {
        return Err("Steam is running".into());
    }
    let paths = localconfig_paths();
    let mut n = 0;
    for p in paths {
        let Ok(text) = fs::read_to_string(&p) else {
            continue;
        };
        let existing = launch_options_in(&text, &g.appid).unwrap_or_default();
        let merged = merge_launch_options(&existing, g);
        if merged == existing {
            continue;
        }
        let new = set_launch_options(&text, &g.appid, &merged)?;
        if new == text {
            continue;
        }
        let bak = p.with_extension("vdf.hgl-bak");
        if !bak.exists() {
            let _ = fs::copy(&p, &bak);
        }
        let tmp = p.with_extension("vdf.hgl-tmp");
        fs::write(&tmp, &new).map_err(|e| format!("cannot write {}: {e}", tmp.display()))?;
        fs::rename(&tmp, &p).map_err(|e| format!("cannot replace {}: {e}", p.display()))?;
        n += 1;
    }
    Ok(n)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn manifests() {
        let ok = "\"AppState\" { \"appid\" \"1145360\" \"name\" \"Hades\" \"StateFlags\" \"4\" \"LastPlayed\" \"1700000000\" }";
        let a = parse_manifest(ok);
        assert!(a.is_some());
        assert_eq!(a.map(|a| a.last_played), Some(1_700_000_000));
        // still downloading
        assert!(parse_manifest(
            "\"AppState\" { \"appid\" \"1\" \"name\" \"X\" \"StateFlags\" \"1026\" }"
        )
        .is_none());
        // Steam's own tools are not games
        assert!(parse_manifest("\"AppState\" { \"appid\" \"1493710\" \"name\" \"Proton Experimental\" \"StateFlags\" \"4\" }").is_none());
        assert!(parse_manifest("\"AppState\" { \"appid\" \"1628350\" \"name\" \"Steam Linux Runtime 3.0 (sniper)\" \"StateFlags\" \"4\" }").is_none());
        // appid must be numeric: it ends up in a command line and a file name
        assert!(parse_manifest(
            "\"AppState\" { \"appid\" \"1;rm\" \"name\" \"X\" \"StateFlags\" \"4\" }"
        )
        .is_none());
    }

    const CFG: &str = "\"InstallConfigStore\"\n{\n\t\"Software\"\n\t{\n\t\t\"Valve\"\n\t\t{\n\t\t\t\"Steam\"\n\t\t\t{\n\t\t\t\t\"CompatToolMapping\"\n\t\t\t\t{\n\t\t\t\t\t\"570\"\n\t\t\t\t\t{\n\t\t\t\t\t\t\"name\"\t\t\"proton_experimental\"\n\t\t\t\t\t\t\"config\"\t\t\"\"\n\t\t\t\t\t\t\"priority\"\t\t\"250\"\n\t\t\t\t\t}\n\t\t\t\t}\n\t\t\t\t\"Other\"\t\t\"x\"\n\t\t\t}\n\t\t}\n\t}\n}\n";
    const CFG_NONE: &str = "\"InstallConfigStore\"\n{\n\t\"Software\"\n\t{\n\t\t\"Valve\"\n\t\t{\n\t\t\t\"Steam\"\n\t\t\t{\n\t\t\t\t\"Other\"\t\t\"x\"\n\t\t\t}\n\t\t}\n\t}\n}\n";

    #[test]
    fn compat_tool_reads_back() {
        assert_eq!(mapping_in(CFG, "570").as_deref(), Some("proton_experimental"));
        assert_eq!(mapping_in(CFG, "440"), None);
    }

    #[test]
    fn compat_tool_change_existing() {
        let t = set_mapping(CFG, "570", Some("GE-Proton10-4")).unwrap();
        assert_eq!(mapping_in(&t, "570").as_deref(), Some("GE-Proton10-4"));
        assert!(t.contains("\"Other\"\t\t\"x\""));
        assert!(t.contains("\"priority\"\t\t\"250\""));
        assert_eq!(t.lines().count(), CFG.lines().count());
    }

    #[test]
    fn compat_tool_add_new_game() {
        let t = set_mapping(CFG, "440", Some("GE-Proton10-4")).unwrap();
        assert_eq!(mapping_in(&t, "440").as_deref(), Some("GE-Proton10-4"));
        assert_eq!(mapping_in(&t, "570").as_deref(), Some("proton_experimental"));
    }

    #[test]
    fn compat_tool_add_when_no_mapping_block() {
        let t = set_mapping(CFG_NONE, "440", Some("GE-Proton10-4")).unwrap();
        assert_eq!(mapping_in(&t, "440").as_deref(), Some("GE-Proton10-4"));
        assert!(t.contains("\"Other\"\t\t\"x\""));
        // clearing something that is not there changes nothing
        assert_eq!(set_mapping(CFG_NONE, "440", None).unwrap(), CFG_NONE);
    }

    #[test]
    fn compat_tool_remove() {
        let t = set_mapping(CFG, "570", None).unwrap();
        assert_eq!(mapping_in(&t, "570"), None);
        assert!(t.contains("\"CompatToolMapping\""));
        assert!(t.contains("\"Other\"\t\t\"x\""));
    }

    #[test]
    fn compat_tool_refuses_odd_input() {
        assert!(set_mapping(CFG, "57x", Some("a")).is_err());
        assert!(set_mapping(CFG, "570", Some("a\"b")).is_err());
        assert!(set_mapping("garbage", "570", Some("a")).is_err());
    }

    #[test]
    fn merge_launch_options_hgl_overrides_steam() {
        let mut g = Game::new("steam-3513350", "Wuthering Waves", "steam");
        g.env.push(("PROTON_NO_NTSYNC".into(), "1".into()));
        g.env.push(("PROTON_ENABLE_NVAPI".into(), "1".into()));
        let merged = merge_launch_options(
            "STEAM_KEEP=yes PROTON_NO_NTSYNC=0 %command% -dx11",
            &g,
        );
        assert!(merged.contains("STEAM_KEEP=yes"));
        assert!(merged.contains("PROTON_NO_NTSYNC=1"));
        assert!(!merged.contains("PROTON_NO_NTSYNC=0"));
        assert!(merged.contains("PROTON_ENABLE_NVAPI=1"));
        assert!(merged.ends_with("%command% -dx11"));
    }
}
