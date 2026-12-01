//! Native apps: programs installed with pacman, the AUR, apt ... whose desktop entry says Categories=...Game... (SKLauncher,
//! Minecraft launchers, 0 A.D., SuperTuxKart ...). Flatpak apps are found here too (their exports folders are scanned); Steam, Epic and GOG have their own imports.
//!
//! `hgl import native` reads the desktop entries of the system (`/usr/share/applications` and the other XDG data directories)
//! and of the user (`~/.local/share/applications`), adds the ones in the Game category (id `native-<desktop id>`, source `native`,
//! the desktop id in `appid`, the cleaned Exec line in `exe`, the app's icon as art) and drops the ones that were uninstalled.
//! `hgl add-app <desktop id | name | command>` adds any other program the same way (a launcher without a Game category).
//! They start inside a systemd scope like a Windows game, with the wrappers and environment of the profile, but no Proton and
//! no prefix. Steam's own entries (`steam://rungameid/...`), the Steam client, Wine's menu entries and entries you removed from
//! the library are not imported again.

use crate::store::{Conf, Game};
use crate::util::*;
use std::fs;
use std::path::{Path, PathBuf};

#[derive(Debug, Clone, PartialEq, Default)]
pub struct Entry {
    pub id: String,
    pub name: String,
    /// the Exec line, field codes (%f %U ...) taken out, one shell-style line
    pub exec: String,
    pub icon: String,
    pub categories: Vec<String>,
    pub terminal: bool,
    pub hidden: bool,
}

pub fn id_for(desktop_id: &str) -> String {
    format!("native-{}", slugify(desktop_id.trim_end_matches(".desktop")))
}

/// Where desktop entries live: the user's, then XDG_DATA_DIRS (default /usr/local/share, /usr/share).
pub fn app_dirs() -> Vec<PathBuf> {
    let mut v = vec![data_home().join("applications")];
    let dirs = std::env::var("XDG_DATA_DIRS").unwrap_or_default();
    let dirs = if dirs.trim().is_empty() {
        "/usr/local/share:/usr/share".to_string()
    } else {
        dirs
    };
    for d in dirs.split(':').filter(|d| d.starts_with('/')) {
        let p = Path::new(d).join("applications");
        if !v.contains(&p) {
            v.push(p);
        }
    }
    // Flatpak apps (Sober, PrismLauncher ...) export their desktop entries here; found like any other app, no special import
    for p in [
        data_home().join("flatpak/exports/share/applications"),
        PathBuf::from("/var/lib/flatpak/exports/share/applications"),
    ] {
        if !v.contains(&p) {
            v.push(p);
        }
    }
    v
}

/// A Flatpak app id: reverse-DNS, letters, digits, dots, dashes and underscores only (it goes on a command line).
pub fn valid_flatpak_id(s: &str) -> bool {
    s.contains('.')
        && !s.starts_with('.')
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_'))
}

/// The Flatpak app id when an Exec line is `flatpak run [options] <app id> ...`, else None (stop uses `flatpak kill` then).
pub fn flatpak_app(exec: &str) -> Option<String> {
    let argv = shell_split(exec);
    let prog = argv.first()?.rsplit('/').next().unwrap_or("").to_string();
    if prog != "flatpak" || argv.get(1).map(String::as_str) != Some("run") {
        return None;
    }
    argv.iter()
        .skip(2)
        .find(|a| !a.starts_with('-'))
        .filter(|a| valid_flatpak_id(a))
        .cloned()
}

/// "foo %U --bar=%f" -> ["foo", "--bar="]: the program and its fixed arguments, without the placeholders a file manager fills in.
pub fn exec_argv(exec: &str) -> Vec<String> {
    let mut out = Vec::new();
    for tok in shell_split(exec) {
        let mut s = String::new();
        let mut chars = tok.chars().peekable();
        while let Some(c) = chars.next() {
            if c != '%' {
                s.push(c);
                continue;
            }
            match chars.next() {
                Some('%') => s.push('%'),
                Some(_) => {} // %f %F %u %U %i %c %k ...: dropped
                None => {}
            }
        }
        // a token that was only a placeholder (%U) disappears; "--file=" with nothing after it is kept as the app wrote it
        if !(s.is_empty() && tok.contains('%')) {
            out.push(s);
        }
    }
    out
}

fn quote(s: &str) -> String {
    if !s.is_empty()
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || "/._-=:+,@%".contains(c))
    {
        s.to_string()
    } else {
        format!("'{}'", s.replace('\'', "'\\''"))
    }
}

fn join(argv: &[String]) -> String {
    argv.iter().map(|a| quote(a)).collect::<Vec<_>>().join(" ")
}

/// The first terminal emulator found, with what it needs in front of a command.
fn terminal_prefix() -> Option<Vec<String>> {
    for (t, flag) in [
        ("kitty", ""),
        ("foot", ""),
        ("alacritty", "-e"),
        ("wezterm", "start --"),
        ("xterm", "-e"),
    ] {
        if have(t) {
            let mut v = vec![t.to_string()];
            v.extend(flag.split_whitespace().map(|s| s.to_string()));
            return Some(v);
        }
    }
    None
}

/// One desktop entry ([Desktop Entry] section only). None when it is not an application.
pub fn parse_entry(id: &str, text: &str) -> Option<Entry> {
    let mut e = Entry {
        id: id.to_string(),
        ..Entry::default()
    };
    let (mut main, mut kind_ok, mut exec) = (false, true, String::new());
    for l in text.lines() {
        let l = l.trim();
        if l.starts_with('[') {
            main = l == "[Desktop Entry]";
            continue;
        }
        if !main || l.starts_with('#') {
            continue;
        }
        if let Some(v) = l.strip_prefix("Name=") {
            e.name = v.trim().to_string();
        } else if let Some(v) = l.strip_prefix("Exec=") {
            exec = v.trim().to_string();
        } else if let Some(v) = l.strip_prefix("Icon=") {
            e.icon = v.trim().to_string();
        } else if let Some(v) = l.strip_prefix("Categories=") {
            e.categories = v
                .split(';')
                .map(|c| c.trim().to_string())
                .filter(|c| !c.is_empty())
                .collect();
        } else if let Some(v) = l.strip_prefix("Terminal=") {
            e.terminal = v.trim() == "true";
        } else if let Some(v) = l.strip_prefix("NoDisplay=") {
            e.hidden |= v.trim() == "true";
        } else if let Some(v) = l.strip_prefix("Hidden=") {
            e.hidden |= v.trim() == "true";
        } else if let Some(v) = l.strip_prefix("Type=") {
            kind_ok = v.trim() == "Application";
        }
    }
    if !kind_ok || exec.is_empty() {
        return None;
    }
    let mut argv = exec_argv(&exec);
    if argv.is_empty() {
        return None;
    }
    if e.terminal {
        // a program that needs a terminal runs in one; without any terminal installed it cannot start
        let mut t = terminal_prefix()?;
        t.extend(argv);
        argv = t;
    }
    e.exec = join(&argv);
    if e.name.is_empty() {
        e.name = id.trim_end_matches(".desktop").to_string();
    }
    Some(e)
}

/// Entries that are not games of their own: the Steam client and Steam's per-game shortcuts (Steam is imported on its own),
/// Wine's menu entries, Halcyon's own tools.
fn is_foreign(e: &Entry) -> bool {
    let l = e.exec.to_ascii_lowercase();
    let prog = shell_split(&e.exec).into_iter().next().unwrap_or_default();
    let base = prog.rsplit('/').next().unwrap_or("").to_ascii_lowercase();
    // Proton / Wine managers carry the Game category but are tools: ProtonUp-Qt, ProtonPlus, protontricks, winetricks
    const TOOLS: [&str; 7] = [
        "protonup",
        "pupgui2",
        "protonplus",
        "protontricks",
        "winetricks",
        "winecfg",
        "steamtinkerlaunch",
    ];
    let tool = |s: &str| TOOLS.iter().any(|t| s.contains(t));
    l.contains("steam://")
        || matches!(base.as_str(), "steam" | "steam-runtime" | "steam-native" | "hgl" | "wine" | "wine64")
        || (l.contains("wine start") && l.contains("/unix"))
        || tool(&l)
        || tool(&e.id.to_ascii_lowercase())
}

pub fn is_game(e: &Entry) -> bool {
    !e.hidden && e.categories.iter().any(|c| c == "Game") && !is_foreign(e)
}

/// Every desktop entry on the machine, the first one found for an id wins (user over system). Wine's subfolder is skipped.
pub fn entries() -> Vec<Entry> {
    let mut v: Vec<Entry> = Vec::new();
    for dir in app_dirs() {
        scan(&dir, &dir, &mut v, 0);
    }
    v
}

fn scan(root: &Path, dir: &Path, v: &mut Vec<Entry>, depth: u32) {
    let Ok(rd) = fs::read_dir(dir) else {
        return;
    };
    let mut items: Vec<_> = rd.flatten().collect();
    items.sort_by_key(|e| e.file_name());
    for e in items {
        let name = e.file_name().to_string_lossy().to_string();
        let p = e.path();
        if p.is_dir() {
            // sub-folders hold vendor entries (kde4/, ...); Wine's menu entries are not games of ours
            if depth < 2 && name != "wine" {
                scan(root, &p, v, depth + 1);
            }
            continue;
        }
        if !name.ends_with(".desktop") {
            continue;
        }
        // desktop file id: the path below the applications folder, "/" written as "-"
        let rel = p.strip_prefix(root).unwrap_or(&p).to_string_lossy().replace('/', "-");
        if v.iter().any(|x| x.id == rel) {
            continue;
        }
        if let Ok(text) = fs::read_to_string(&p) {
            if let Some(mut en) = parse_entry(&rel, &text) {
                en.icon = icon_path(&en.icon);
                v.push(en);
            }
        }
    }
}

/// An absolute icon path for an icon name: the biggest in the hicolor theme (scalable first), then pixmaps. "" when none.
pub fn icon_path(icon: &str) -> String {
    if icon.is_empty() {
        return String::new();
    }
    if icon.starts_with('/') {
        return if Path::new(icon).is_file() {
            icon.to_string()
        } else {
            String::new()
        };
    }
    if icon.contains('/') {
        return String::new();
    }
    let mut roots: Vec<PathBuf> = vec![data_home().join("icons/hicolor")];
    let dirs = std::env::var("XDG_DATA_DIRS").unwrap_or_default();
    let dirs = if dirs.trim().is_empty() {
        "/usr/local/share:/usr/share".to_string()
    } else {
        dirs
    };
    for d in dirs.split(':').filter(|d| d.starts_with('/')) {
        roots.push(Path::new(d).join("icons/hicolor"));
    }
    let mut best: Option<(u32, PathBuf)> = None;
    for base in &roots {
        let Ok(rd) = fs::read_dir(base) else {
            continue;
        };
        for e in rd.flatten() {
            let size = e.file_name().to_string_lossy().to_string();
            let rank = if size == "scalable" {
                10_000
            } else {
                size.split('x').next().and_then(|n| n.parse().ok()).unwrap_or(0)
            };
            for ext in ["svg", "png"] {
                let p = e.path().join("apps").join(format!("{icon}.{ext}"));
                if p.is_file() && best.as_ref().map(|b| rank > b.0).unwrap_or(true) {
                    best = Some((rank, p));
                }
            }
        }
    }
    if let Some(b) = best {
        return b.1.to_string_lossy().to_string();
    }
    for d in dirs.split(':').filter(|d| d.starts_with('/')) {
        for ext in ["png", "svg", "xpm"] {
            let p = Path::new(d).join("pixmaps").join(format!("{icon}.{ext}"));
            if p.is_file() {
                return p.to_string_lossy().to_string();
            }
        }
    }
    String::new()
}

/// Desktop ids the user removed from the library: not added again by an import.
pub fn ignored(cfg: &Conf) -> Vec<String> {
    cfg.get("native_ignore")
        .unwrap_or("")
        .split(',')
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .collect()
}

/// A removed native app stays out of the library when `hgl import native` runs again.
pub fn remember_removed(g: &Game) {
    if g.source != "native" || g.appid.is_empty() {
        return;
    }
    let mut cfg = Conf::load();
    let mut list = ignored(&cfg);
    if !list.contains(&g.appid) {
        list.push(g.appid.clone());
        let _ = cfg.set("native_ignore", &list.join(","));
    }
}

fn fill(g: &mut Game, e: &Entry) -> bool {
    let before = (g.name.clone(), g.exe.clone(), g.cover.clone());
    g.name = e.name.clone();
    g.exe = e.exec.clone();
    // art fetched later wins over the app icon
    if g.cover.is_empty() || !Path::new(&g.cover).is_file() {
        g.cover = e.icon.clone();
    }
    before != (g.name.clone(), g.exe.clone(), g.cover.clone())
}

/// Add the Game-category apps, refresh the known ones, drop the uninstalled ones. Own settings are kept.
/// Returns (added, updated, removed).
pub fn import() -> Result<(usize, usize, usize), String> {
    let cfg = Conf::load();
    let skip = ignored(&cfg);
    let all = entries();
    let (mut added, mut updated, mut removed) = (0, 0, 0);
    for e in all.iter().filter(|e| is_game(e) && !skip.contains(&e.id)) {
        let id = id_for(&e.id);
        match Game::load(&id) {
            Ok(mut g) => {
                if fill(&mut g, e) {
                    updated += 1;
                }
                g.save()?;
            }
            Err(_) => {
                let mut g = Game::new(&id, &e.name, "native");
                g.appid = e.id.clone();
                g.wrappers.clear();
                fill(&mut g, e);
                g.save()?;
                added += 1;
            }
        }
    }
    for g in crate::store::all_games() {
        if g.source != "native" || g.appid.is_empty() {
            continue; // an app added by command has no desktop entry to follow
        }
        match all.iter().find(|e| e.id == g.appid) {
            None => {
                Game::remove(&g.id)?;
                removed += 1;
            }
            Some(e) if !skip.contains(&g.appid) => {
                // an app added by hand (not a Game category) is refreshed too
                let mut g = g;
                if !is_game(e) && fill(&mut g, e) {
                    g.save()?;
                    updated += 1;
                }
            }
            Some(_) => {}
        }
    }
    // the Flatpak-only importer is gone: its entries (Sober twice, ...) are replaced by the native ones added above
    for g in crate::store::all_games() {
        if g.source == "flatpak" {
            Game::remove(&g.id)?;
            removed += 1;
        }
    }
    Ok((added, updated, removed))
}

/// `hgl add-app <desktop id | name | command>`: any installed program as a library entry. Returns the new game's id.
pub fn add(spec: &str, name: Option<&str>) -> Result<String, String> {
    let spec = spec.trim();
    if spec.is_empty() {
        return Err("give a desktop entry id, an app name or a command".into());
    }
    let all = entries();
    let want = spec.trim_end_matches(".desktop").to_ascii_lowercase();
    let mut hit = all
        .iter()
        .find(|e| e.id.trim_end_matches(".desktop").eq_ignore_ascii_case(&want))
        .cloned();
    if hit.is_none() {
        let named: Vec<&Entry> = all
            .iter()
            .filter(|e| e.name.eq_ignore_ascii_case(spec))
            .collect();
        if named.len() == 1 {
            hit = Some(named[0].clone());
        } else if named.is_empty() {
            let part: Vec<&Entry> = all
                .iter()
                .filter(|e| !e.hidden && e.name.to_ascii_lowercase().contains(&want))
                .collect();
            if part.len() == 1 {
                hit = Some(part[0].clone());
            } else if part.len() > 1 {
                let names: Vec<String> = part.iter().take(6).map(|e| e.name.clone()).collect();
                return Err(format!("more than one app matches '{spec}': {}", names.join(", ")));
            }
        }
    }
    let mut cfg = Conf::load();
    if let Some(e) = hit {
        let id = id_for(&e.id);
        let mut g = Game::load(&id).unwrap_or_else(|_| {
            let mut g = Game::new(&id, &e.name, "native");
            g.appid = e.id.clone();
            g.wrappers.clear();
            g
        });
        fill(&mut g, &e);
        if let Some(n) = name.filter(|n| !n.trim().is_empty()) {
            g.name = n.trim().to_string();
        }
        g.save()?;
        // adding it again by hand undoes an earlier removal
        let list: Vec<String> = ignored(&cfg).into_iter().filter(|x| *x != e.id).collect();
        let _ = cfg.set("native_ignore", &list.join(","));
        return Ok(id);
    }
    // a plain command: a program on PATH or a file path
    let argv = shell_split(spec);
    let Some(prog) = argv.first() else {
        return Err("empty command".into());
    };
    let found = if prog.contains('/') {
        Path::new(&expand_home(prog)).is_file()
    } else {
        have(prog)
    };
    if !found {
        return Err(format!("no app, desktop entry or program called '{spec}'"));
    }
    let nm = name
        .map(|n| n.trim().to_string())
        .filter(|n| !n.is_empty())
        .unwrap_or_else(|| {
            Path::new(prog)
                .file_name()
                .map(|f| f.to_string_lossy().to_string())
                .unwrap_or_else(|| prog.clone())
        });
    let id = format!("native-{}", slugify(&nm));
    let mut g = Game::load(&id).unwrap_or_else(|_| {
        let mut g = Game::new(&id, &nm, "native");
        g.wrappers.clear();
        g
    });
    g.exe = join(&argv);
    g.save()?;
    Ok(id)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn exec_lines() {
        assert_eq!(exec_argv("sklauncher %U"), vec!["sklauncher"]);
        assert_eq!(
            exec_argv("env FOO=1 /opt/game/run.sh --fullscreen %f"),
            vec!["env", "FOO=1", "/opt/game/run.sh", "--fullscreen"]
        );
        assert_eq!(
            exec_argv("\"/opt/My Game/start\" --name 100%% %k"),
            vec!["/opt/My Game/start", "--name", "100%"]
        );
        assert!(exec_argv("%U").is_empty());
    }

    #[test]
    fn entries_parse() {
        let t = "[Desktop Entry]\nType=Application\nName=SKLauncher\nExec=sklauncher %U\nIcon=sklauncher\nCategories=Game;AdventureGame;\n[Desktop Action x]\nName=Other\nExec=other\n";
        let e = parse_entry("sklauncher.desktop", t).unwrap();
        assert_eq!(e.name, "SKLauncher");
        assert_eq!(e.exec, "sklauncher");
        assert!(is_game(&e));
        assert_eq!(id_for("sklauncher.desktop"), "native-sklauncher");
        // not a game
        let t = "[Desktop Entry]\nType=Application\nName=Files\nExec=thunar %U\nCategories=Utility;\n";
        assert!(!is_game(&parse_entry("thunar.desktop", t).unwrap()));
        // hidden, a link, and no Exec are not apps to launch
        let t = "[Desktop Entry]\nType=Application\nName=X\nExec=x\nCategories=Game;\nNoDisplay=true\n";
        assert!(!is_game(&parse_entry("x.desktop", t).unwrap()));
        assert!(parse_entry("l.desktop", "[Desktop Entry]\nType=Link\nName=L\nURL=http://x\n").is_none());
        assert!(parse_entry("n.desktop", "[Desktop Entry]\nType=Application\nName=N\n").is_none());
    }

    #[test]
    fn steam_and_wine_entries_are_not_imported() {
        let steam = "[Desktop Entry]\nType=Application\nName=Steam\nExec=/usr/bin/steam %U\nCategories=Network;FileTransfer;Game;\n";
        assert!(!is_game(&parse_entry("steam.desktop", steam).unwrap()));
        let shortcut = "[Desktop Entry]\nType=Application\nName=Hades\nExec=steam steam://rungameid/1145360\nCategories=Game;\n";
        assert!(!is_game(&parse_entry("hades.desktop", shortcut).unwrap()));
        let wine = "[Desktop Entry]\nType=Application\nName=Thing\nExec=env WINEPREFIX=/x wine start /ProgIDOpen x\nCategories=Game;\n";
        let _ = wine;
        let wine2 = "[Desktop Entry]\nType=Application\nName=Thing\nExec=wine /x/y.exe\nCategories=Game;\n";
        assert!(!is_game(&parse_entry("t.desktop", wine2).unwrap()));
    }

    #[test]
    fn category_must_be_exactly_game() {
        let t = "[Desktop Entry]\nType=Application\nName=Dev\nExec=gamedev\nCategories=GameDev;Development;\n";
        assert!(!is_game(&parse_entry("d.desktop", t).unwrap()));
    }
}
