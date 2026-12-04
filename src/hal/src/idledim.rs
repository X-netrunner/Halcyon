//! hal idle-dim dim | undim

use crate::light;
use std::fs;
use std::path::Path;

const FLAG_FILE: &str = "/dev/shm/halcyon-dim";

/// Put a keyboard light back and CHECK it: right after you touch the computer the firmware / asusd / the driver can swallow or
/// overwrite one write (the light then stayed off while the screen came back). Write, read back, and try again a few times.
fn restore_kbd(dev: &str, val: &str) {
    let want = val.parse::<i64>().unwrap_or(0);
    for attempt in 0..6 {
        light::backlight_set_direct("leds", dev, val);
        std::thread::sleep(std::time::Duration::from_millis(if attempt == 0 { 120 } else { 250 }));
        let now = light::kbd_list_info()
            .into_iter()
            .find(|(d, _, _)| d == dev)
            .map(|(_, c, _)| c);
        log(&format!("undim kbd {} want {} read {:?} try {}", dev, want, now, attempt + 1));
        if now == Some(want) || now.is_none() {
            return;
        }
    }
}

/// ~/.local/state/island/idle-dim.log (last 40 lines): what dim / undim did, so a light that still stays off can be traced.
fn log(msg: &str) {
    let path = crate::util::state_dir().join("idle-dim.log");
    let mut old = fs::read_to_string(&path).unwrap_or_default();
    let n = old.lines().count();
    if n > 40 {
        old = old.lines().skip(n - 30).collect::<Vec<_>>().join("\n") + "\n";
    }
    let _ = fs::write(&path, format!("{}{}\n", old, msg));
}

pub fn run(args: &[String]) -> i32 {
    let cmd = args.first().map(|s| s.as_str()).unwrap_or("dim");
    let flag = Path::new(FLAG_FILE);

    match cmd {
        "dim" => {
            if flag.exists() {
                return 0;
            }
            let (sdev, scur, _) = light::best_screen_info().unwrap_or_default();
            let mut record = String::new();
            if !sdev.is_empty() {
                record.push_str(&format!("screen {} {}\n", sdev, scur));
            }
            let kbds = light::kbd_list_info();
            for (kdev, kcur, _) in &kbds {
                record.push_str(&format!("kbd {} {}\n", kdev, kcur));
            }
            if record.is_empty() {
                return 0;
            }
            let _ = fs::write(flag, &record);
            log(&format!("dim: {}", record.replace('\n', " | ")));

            // Turn off keyboard lights
            for (kdev, kcur, _) in &kbds {
                if *kcur > 0 {
                    light::backlight_set_direct("leds", kdev, "0");
                }
            }

            // Fade screen down to 1, unless you already touched something: undim has removed the flag, and a fade that
            // went on would leave the screen dark after it
            if !sdev.is_empty() && scur > 1 && flag.exists() {
                let (_, _, smax) = light::best_screen_info().unwrap_or_default();
                light::fade_screen_while(&sdev, scur, 1, smax, 700, || flag.exists());
            }
            0
        }
        "undim" => {
            if !flag.exists() {
                return 0;
            }
            if let Ok(body) = fs::read_to_string(flag) {
                // the keyboard light first: the screen fade below takes 0.3 s, and the light must not wait for it
                for line in body.lines() {
                    let p: Vec<&str> = line.split_whitespace().collect();
                    if p.len() >= 3 && p[0] == "kbd" {
                        restore_kbd(p[1], p[2]);
                    }
                }
                for line in body.lines() {
                    let parts: Vec<&str> = line.split_whitespace().collect();
                    if parts.len() >= 3 {
                        let kind = parts[0];
                        let dev = parts[1];
                        let val = parts[2];
                        match kind {
                            "screen" => {
                                let target = val.parse::<i64>().unwrap_or(1);
                                match light::best_screen_info() {
                                    Some((_, cur, max)) if cur != target => {
                                        light::fade_screen(dev, cur, target, max, 300)
                                    }
                                    _ => light::backlight_set_direct("backlight", dev, val),
                                }
                            }
                            _ => {}
                        }
                    }
                }
            }
            let _ = fs::remove_file(flag);
            0
        }
        _ => {
            eprintln!("usage: hal idle-dim dim | undim");
            2
        }
    }
}
