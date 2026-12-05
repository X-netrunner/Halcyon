//! hal ws-guard : stops a closing popup from dragging you back to the workspace it was opened on.
//!
//! The bug: open the launcher (or the notes box, Settings, the clipboard ... any island window that takes the keyboard) on
//! workspace 1, switch to workspace 2 while it is still open, then close it. Hyprland hands the keyboard back to the window that
//! had it before the popup opened, that window lives on workspace 1, and focusing it switches you there.
//!
//! The guard watches the Hyprland event socket:
//!   - `openlayer>>NAMESPACE`   remember the workspace the popup was opened on;
//!   - `workspacev2>>ID,NAME`   remember where you are (and where you were just before);
//!   - `closelayer>>NAMESPACE`  if you are NOT on the workspace that popup was opened on, a jump back to that workspace in the next
//!                              moment is not yours: it is put right again (`hl.dsp.focus({ workspace = N })`).
//! It never touches a switch you make yourself: only a jump TO the popup's origin workspace, within 700 ms of the popup closing,
//! from the workspace you were on when it closed. It costs nothing while nothing happens (it sleeps on the socket).
//!
//! `~/.local/state/island/ws-guard` containing 0 switches it off (1 = on again).
//!   hal ws-guard          run the watcher (started by hyprland/execs.lua through scripts/ws-guard.sh; one copy only)

use crate::util;
use std::collections::HashMap;
use std::io::Read;
use std::os::unix::net::UnixStream;
use std::time::{Duration, Instant};

/// How long after a popup closed a jump to its origin workspace still counts as the compositor's doing.
const WINDOW: Duration = Duration::from_millis(700);
/// A switch this recent when the popup closes (the events arrived the other way round) is also undone.
const BEFORE: Duration = Duration::from_millis(120);

#[derive(Debug, PartialEq)]
pub enum Action {
    None,
    /// put the user back on this workspace
    Back(i64),
}

/// The pure part: what is known about workspaces and popups, and what to do about each event. Kept free of I/O so it can be tested.
#[derive(Default)]
pub struct Guard {
    cur: i64,                        // the workspace you are on now (0 = not known yet)
    prev: i64,                       // the one you were on before the last switch
    switched_at: Option<Instant>,    // when the last switch happened
    origin: HashMap<String, i64>,    // popup namespace -> the workspace it was opened on
    armed: Option<(i64, i64, Instant)>, // (origin that must not be jumped to, where you are, until)
}

impl Guard {
    pub fn new(cur: i64) -> Self {
        Guard { cur, ..Default::default() }
    }

    pub fn open_layer(&mut self, ns: &str) {
        if self.cur > 0 {
            self.origin.insert(ns.to_string(), self.cur);
        }
    }

    pub fn close_layer(&mut self, ns: &str, now: Instant) -> Action {
        let Some(from) = self.origin.remove(ns) else { return Action::None };
        if self.cur <= 0 || from == self.cur {
            return Action::None; // you are still where it was opened: nothing to undo
        }
        self.armed = Some((from, self.cur, now + WINDOW));
        Action::None
    }

    /// Order the other way round: the jump to the origin was reported just BEFORE the close event.
    pub fn close_layer_late(&mut self, ns: &str, now: Instant) -> Action {
        let from = match self.origin.get(ns) {
            Some(f) => *f,
            None => return Action::None,
        };
        let fresh = self.switched_at.map(|t| now.duration_since(t) <= BEFORE).unwrap_or(false);
        if fresh && self.cur == from && self.prev > 0 && self.prev != from {
            self.origin.remove(ns);
            let back = self.prev;
            self.cur = back;
            return Action::Back(back);
        }
        Action::None
    }

    pub fn workspace(&mut self, id: i64, now: Instant) -> Action {
        if id <= 0 {
            return Action::None; // special workspaces are not tracked
        }
        let mut act = Action::None;
        if let Some((from, was, until)) = self.armed {
            if now <= until && id == from && was != from {
                act = Action::Back(was);
            }
            self.armed = None; // one chance: any switch ends the guard window
        }
        if let Action::Back(b) = act {
            // we are about to undo the jump: keep the tracked workspace where the user really is
            self.cur = b;
            return act;
        }
        if id != self.cur {
            self.prev = self.cur;
            self.cur = id;
            self.switched_at = Some(now);
        }
        act
    }
}

fn enabled() -> bool {
    util::first_line(&util::state_dir().join("ws-guard")).as_deref() != Some("0")
}

fn socket2() -> Option<UnixStream> {
    let rt = std::env::var("XDG_RUNTIME_DIR").ok()?;
    let sig = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").ok()?;
    UnixStream::connect(format!("{}/hypr/{}/.socket2.sock", rt, sig)).ok()
}

/// One copy only: true when another guard is already running.
fn already_running() -> bool {
    let rt = std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".into());
    let pidf = format!("{}/halcyon-ws-guard.pid", rt);
    if let Ok(s) = std::fs::read_to_string(&pidf) {
        if let Ok(p) = s.trim().parse::<u32>() {
            if p != std::process::id() {
                if let Ok(cmd) = std::fs::read(format!("/proc/{}/cmdline", p)) {
                    if String::from_utf8_lossy(&cmd).contains("ws-guard") {
                        return true;
                    }
                }
            }
        }
    }
    let _ = std::fs::write(&pidf, std::process::id().to_string());
    false
}

/// The active workspace id from `hyprctl activeworkspace` ("workspace ID 2 (2) on monitor ...").
fn active_workspace() -> i64 {
    util::out("hyprctl", &["activeworkspace"])
        .lines()
        .next()
        .and_then(|l| l.split_whitespace().nth(2))
        .and_then(|x| x.parse::<i64>().ok())
        .unwrap_or(0)
}

fn go_back(ws: i64) {
    // only when the compositor really did move us to somewhere else than where we were
    let arg = format!("hl.dsp.focus({{ workspace = {} }})", ws);
    if util::out("hyprctl", &["dispatch", &arg]).trim() != "ok" {
        let _ = util::ok("hyprctl", &["dispatch", "workspace", &ws.to_string()]); // an older Hyprland without the Lua dispatchers
    }
}

pub fn run() -> i32 {
    if already_running() {
        return 0;
    }
    let Some(mut sock) = socket2() else { return 1 };
    let mut g = Guard::new(active_workspace());
    let mut pending = String::new();
    let mut buf = [0u8; 4096];
    loop {
        let n = match sock.read(&mut buf) {
            Ok(0) => return 0, // Hyprland ended
            Ok(n) => n,
            Err(e) if e.kind() == std::io::ErrorKind::Interrupted => continue,
            Err(_) => return 0,
        };
        pending.push_str(&String::from_utf8_lossy(&buf[..n]));
        while let Some(i) = pending.find('\n') {
            let line: String = pending.drain(..=i).collect();
            let line = line.trim_end();
            if !enabled() {
                continue;
            }
            let now = Instant::now();
            let act = if let Some(ns) = line.strip_prefix("openlayer>>") {
                g.open_layer(ns);
                Action::None
            } else if let Some(ns) = line.strip_prefix("closelayer>>") {
                match g.close_layer_late(ns, now) {
                    Action::None => g.close_layer(ns, now),
                    a => a,
                }
            } else if let Some(rest) = line.strip_prefix("workspacev2>>") {
                match rest.split(',').next().and_then(|x| x.trim().parse::<i64>().ok()) {
                    Some(id) => g.workspace(id, now),
                    None => Action::None,
                }
            } else {
                Action::None
            };
            if let Action::Back(ws) = act {
                // confirm with the compositor before moving anyone: the jump may already have been undone by something else
                if active_workspace() != ws {
                    go_back(ws);
                }
            }
        }
        if pending.len() > 65536 {
            pending.clear(); // never grow on a stream without newlines
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn t(ms: u64, base: Instant) -> Instant {
        base + Duration::from_millis(ms)
    }

    #[test]
    fn jump_back_to_the_origin_after_the_close_is_undone() {
        let b = Instant::now();
        let mut g = Guard::new(1);
        g.open_layer("island-spotlight"); // opened on workspace 1
        assert_eq!(g.workspace(2, t(1000, b)), Action::None); // you move to 2 yourself
        assert_eq!(g.close_layer("island-spotlight", t(2000, b)), Action::None);
        assert_eq!(g.workspace(1, t(2020, b)), Action::Back(2)); // the compositor sends you to 1: undone
    }

    #[test]
    fn closing_where_it_was_opened_does_nothing() {
        let b = Instant::now();
        let mut g = Guard::new(3);
        g.open_layer("island-notes");
        assert_eq!(g.close_layer("island-notes", t(500, b)), Action::None);
        assert_eq!(g.workspace(1, t(520, b)), Action::None); // your own switch afterwards is yours
    }

    #[test]
    fn a_switch_after_the_window_is_never_touched() {
        let b = Instant::now();
        let mut g = Guard::new(1);
        g.open_layer("island-spotlight");
        g.workspace(2, t(100, b));
        g.close_layer("island-spotlight", t(200, b));
        assert_eq!(g.workspace(1, t(200 + 900, b)), Action::None); // 900 ms later: you chose it
    }

    #[test]
    fn a_switch_to_a_third_workspace_is_yours() {
        let b = Instant::now();
        let mut g = Guard::new(1);
        g.open_layer("island-spotlight");
        g.workspace(2, t(100, b));
        g.close_layer("island-spotlight", t(200, b));
        assert_eq!(g.workspace(3, t(230, b)), Action::None);
        assert_eq!(g.workspace(1, t(260, b)), Action::None); // the guard window ended with your own switch
    }

    #[test]
    fn jump_reported_before_the_close_is_undone_too() {
        let b = Instant::now();
        let mut g = Guard::new(1);
        g.open_layer("island-spotlight");
        g.workspace(2, t(100, b));
        g.workspace(1, t(2000, b)); // the compositor already moved us (event came first)
        assert_eq!(g.close_layer_late("island-spotlight", t(2010, b)), Action::Back(2));
    }

    #[test]
    fn special_workspaces_and_unknown_popups_are_ignored() {
        let b = Instant::now();
        let mut g = Guard::new(1);
        assert_eq!(g.workspace(-98, t(1, b)), Action::None);
        assert_eq!(g.close_layer("never-opened", t(2, b)), Action::None);
    }
}
