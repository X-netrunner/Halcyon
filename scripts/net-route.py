#!/usr/bin/env python3
"""net-route.py : the smart network router. Not a daemon: it is started (scripts/net-route.sh), looks, maybe changes ONE route, and
exits. Two things start it: a systemd timer every 30 s (the fallback, it also notices a link getting slower) and, within about a
second, NetworkManager itself (scripts/halcyon-netroute-dispatcher: a link came up, went down, got a new address or lost the internet).
Settings > Network > "Smart routing" (opt:netRoute), "Pick the faster Wi-Fi" (opt:netRouteWifi), "Never balance this link" (opt:netRouteSkip),
"Multipath TCP" (opt:netRouteMptcp).

  net-route.py tick [--event]  one look (the timer; --event = right after a network change: no speed test, no Wi-Fi roaming, so it is quick)
  net-route.py status          what it sees and what it decided (JSON, with a live list of the links)
  net-route.py summary         one line, e.g. "Ethernet 75% \u00b7 Wi-Fi 25%" (empty while nothing is balanced); the Wi-Fi card shows it
  net-route.py reset           remove its route, back to normal      net-route.py plan       print the decision only, change nothing

Modes (opt:netRoute):   off | balance | smart
  balance  new connections are spread over every usable link, in proportion to how fast each one measured (Ethernet + Wi-Fi, ...).
  smart    balance, except while Gaming mode is on: then every new connection takes the link with the best latency / jitter / loss,
           the others stay as backup (a game talks to one server: two links cannot add up, but one steady link beats a busy one).
What it never does, whatever it finds (the rules, in the order they are checked):
  * Programs you pinned in Startup & processes (right click > a network, or Off) are never touched: this script does not read or write
    their groups, their rules or their tables, and its route (metric 20) sits in the main table, after their policy rule.
  * A link you set to "never use as default route" in NetworkManager is not used. A VPN that carries the default route is left alone.
  * A metered link (phone tethering, a mobile-data hotspot) takes no part in balancing and is never speed-tested (it costs data).
  * A link you switched to "never balance this link" (Settings) is left out of everything: not probed, not balanced, not picked for gaming.
  * It does nothing while it is off, or with fewer than two usable links.
How it measures (cheap on purpose):
  * latency / jitter / loss: 4 small pings per link per tick, all links at the same time (a tick takes as long as the slowest link, not the sum).
  * speed: the byte counters of /proc/net/dev are read around the pings and between two ticks; the highest rate a link really reached is
    kept (a real transfer costs no data). The 4 MB test is only run for a link with no recent peak, and never on battery, during a call
    (a program records the microphone or holds the camera), while Gaming mode is on, or while the link is busy with a big transfer.
How it reacts fast: a NetworkManager event starts a tick at once, and while two links are balanced the helper tells the kernel to skip next
hops whose gateway stopped answering or whose link is down, so a dead link stops getting connections before the next tick.
"""
import concurrent.futures as cf
import glob, json, os, re, subprocess, sys, time

HOME = os.path.expanduser("~")
ST = os.environ.get("HALCYON_NETROUTE_STATE", HOME + "/.local/state/island")
SETTINGS = ST + "/settings.json"
STATEF = ST + "/net-route.json"
LOGF = ST + "/net-route.log"
HELPER = os.environ.get("HALCYON_NETROUTE_HELPER", "/usr/local/bin/halcyon-netroute")
GAMEFLAG = os.environ.get("HALCYON_GAMEMODE_STATE", "/dev/shm/halcyon-gamemode")
MANUAL = ST + "/wifi-manual"                      # touched by wifi-connect.sh: you picked a network by hand
VPN = re.compile(r"^(wg|tun|tap|tailscale|ppp|zt|nordlynx|proton|mullvad|vpn)")
TETHER_DRIVERS = {"rndis_host", "cdc_ether", "cdc_ncm", "cdc_eem", "ipheth"}
SPEED_URL = "https://speed.cloudflare.com/__down?bytes=4000000"
PING_HOST = "1.1.1.1"
THROUGHPUT_EVERY = 600                            # s between speed tests of one link
FRESH = 1800                                      # s a measurement counts as current
PEAK_FRESH = 7200                                 # s a peak read from the byte counters counts as current (and then no speed test is needed)
PEAK_MIN = 10.0                                   # Mbit/s: a slower rate is background chatter, not what the link can do: it is not kept as a peak
BUSY_MBPS = 25.0                                  # Mbit/s: a link carrying more than this while we look is busy with a big transfer: no speed test now
PROCNET = os.environ.get("HALCYON_NETROUTE_PROCNET", "/proc/net/dev")
POWER = os.environ.get("HALCYON_NETROUTE_POWER", "/sys/class/power_supply")
KIND = {"ethernet": "Ethernet", "wifi": "Wi-Fi"}


# ---------------------------------------------------------------------------------------------- pure decisions (tested)
def est_mbps(l, now):
    """how fast a link is: the best of the last speed test and the highest rate its byte counters showed (both only while recent),
    else a guess from the link rate."""
    best = 0.0
    if l.get("mbps") and now - l.get("mbps_at", 0) < FRESH: best = float(l["mbps"])
    if l.get("peak") and now - l.get("peak_at", 0) < PEAK_FRESH: best = max(best, float(l["peak"]))
    if best > 0: return best
    rate = float(l.get("rate") or 0)
    if l["kind"] == "ethernet": return max(10.0, rate * 0.8) if rate else 100.0
    return max(5.0, rate * 0.45) if rate else 20.0


def latency_score(l):
    """lower is better: round trip + twice the jitter + a heavy price for loss"""
    return float(l.get("rtt", 60)) + 2 * float(l.get("jitter", 5)) + 25 * float(l.get("loss", 0))


def usable(l):
    return bool(l.get("gw")) and not l.get("never_default") and not l.get("skip") and float(l.get("loss", 0)) < 50


def parse_dev(text):
    """/proc/net/dev -> {iface: (rx_bytes, tx_bytes)}"""
    out = {}
    for ln in text.splitlines():
        name, sep, rest = ln.partition(":")
        f = rest.split()
        if not sep or len(f) < 9: continue
        try: out[name.strip()] = (int(f[0]), int(f[8]))
        except ValueError: continue
    return out


def rate_mbps(a, b, dt):
    """download rate in Mbit/s between two counter readings (rx, tx), or None when they cannot be compared (reset counter, no time)"""
    if not a or not b or dt < 0.2: return None
    d = b[0] - a[0]
    return None if d < 0 else d * 8 / dt / 1e6


def peak_update(peak, at, sample, now):
    """-> (peak, at): keep the highest real rate; an old peak makes way for a new reading, a slow reading (chatter) is ignored"""
    if sample is None or sample < PEAK_MIN: return peak, at
    if not peak or sample >= peak or now - at > PEAK_FRESH: return round(sample, 1), now
    return peak, at


def need_test(l, now, no_test, busy):
    """the 4 MB speed test: only when nothing cheaper told the speed, and never when it would cost data, battery or the call"""
    if no_test or busy or l.get("metered"): return False
    if float(l.get("loss", 100)) >= 30: return False
    if l.get("peak") and now - l.get("peak_at", 0) < PEAK_FRESH: return False          # a real transfer already showed what the link does
    return now - (l.get("mbps_at") or 0) > THROUGHPUT_EVERY


def mic_busy(outputs, sources):
    """pactl lists: is a program recording a microphone? (a recording of what the speakers play, e.g. the music bars, and a paused stream do not count)"""
    mon = set()
    for s in sources:
        if str(s.get("name", "")).endswith(".monitor") or isinstance(s.get("monitor_of_sink"), int): mon.add(s.get("index"))
    return any(not o.get("corked") and o.get("source") not in mon for o in outputs)


def on_battery(root=None):
    """a laptop battery is present and no charger is plugged in (a wireless mouse's battery does not count)"""
    bat = ac = False
    for d in glob.glob((root or POWER) + "/*"):
        try:
            rd = lambda n: open(d + "/" + n).read().strip()
            t = rd("type")
            if t == "Battery":
                try:
                    if rd("scope") == "Device": continue
                except OSError: pass
                bat = True
            else:
                try:
                    if rd("online") == "1": ac = True
                except OSError: pass
        except OSError: continue
    return bat and not ac


def link_names(seen):
    """{iface: name to show}: Ethernet / Wi-Fi / Tethering, with the interface added when two links would read the same"""
    labels = [("Tethering" if l.get("tether") else KIND.get(l.get("kind"), l.get("iface", "?"))) for l in seen]
    return {l["iface"]: (lab if labels.count(lab) == 1 else "%s (%s)" % (lab, l["iface"])) for l, lab in zip(seen, labels)}


def shares(plan_):
    """{iface: whole percent} of a plan, adding up to 100"""
    if not plan_ or plan_[0] == "reset": return {}
    if plan_[0] == "single": return {plan_[1]: 100}
    w = plan_[1]; tot = sum(w.values()) or 1
    items = sorted(w.items(), key=lambda kv: -kv[1])
    pct = [round(100 * v / tot) for _, v in items]
    pct[0] += 100 - sum(pct)
    return {i: p for (i, _), p in zip(items, pct)}


def summary(plan_, seen, gaming=False):
    """the one line the Wi-Fi card shows: what the router decided"""
    sh_ = shares(plan_)
    if not sh_: return ""
    names = link_names(seen)
    if plan_[0] == "single":
        return names.get(plan_[1], plan_[1]) + " only" + (" \u00b7 best ping" if gaming else "")
    return " \u00b7 ".join("%s %d%%" % (names.get(i, i), p) for i, p in sorted(sh_.items(), key=lambda kv: -kv[1]))


def plan(mode, links, gaming, current=None, now=None):
    """-> ("reset",) | ("single", iface) | ("ecmp", {iface: weight}).  `current` = what is applied now (for hysteresis)."""
    now = now or time.time()
    if mode not in ("balance", "smart"): return ("reset",)
    ok = [l for l in links if usable(l)]
    free = [l for l in ok if not l.get("metered")]
    if len(ok) < 2: return ("reset",)
    if mode == "smart" and gaming:
        best = min(ok, key=latency_score)
        # a metered link (tethering) must be clearly better to be worth the data
        if best.get("metered"):
            bf = min(free, key=latency_score) if free else None
            if bf and latency_score(best) > 0.75 * latency_score(bf): best = bf
        if current and current[0] == "single":
            cur = next((l for l in ok if l["iface"] == current[1]), None)
            if cur and latency_score(cur) <= 1.15 * latency_score(best) + 2: best = cur          # no flapping for a few ms
        return ("single", best["iface"])
    if len(free) < 2: return ("reset",)
    sp = {l["iface"]: est_mbps(l, now) for l in free}
    top = max(sp.values())
    keep = [i for i, v in sp.items() if v >= 0.10 * top]        # a link a tenth as fast only adds jitter
    if len(keep) == 1: return ("single", keep[0])
    tot = sum(sp[i] for i in keep)
    w = {i: max(1, round(256 * sp[i] / tot)) for i in keep}
    if current and current[0] == "ecmp" and set(current[1]) == set(w):
        if all(abs(current[1][i] - w[i]) <= 0.25 * max(current[1][i], w[i]) for i in w): return ("ecmp", dict(current[1]))   # no re-weighting for small changes
    return ("ecmp", w)


def split_nm(line):
    """a line of `nmcli -t`: fields split on : that is not escaped with a backslash"""
    out, cur, i = [], "", 0
    while i < len(line):
        c = line[i]
        if c == "\\" and i + 1 < len(line): cur += line[i + 1]; i += 2; continue
        if c == ":": out.append(cur); cur = ""
        else: cur += c
        i += 1
    out.append(cur)
    return out


def wifi_est(c):
    sig = max(0.1, min(1.0, (c["signal"] - 15) / 55.0))
    band = 1.0 if c["freq"] >= 5000 else 0.7                    # 2.4 GHz is crowded: same rate, less real speed
    return c["rate"] * 0.45 * sig * band


def wifi_choice(cands, saved, blocked, now):
    """the access point to move to, or None.  cands: dicts bssid ssid signal rate freq inuse.  Same name only moves for a clear win."""
    cur = next((c for c in cands if c["inuse"]), None)
    if not cur: return None
    ce = wifi_est(cur)
    best, be = None, 0.0
    for c in cands:
        if c["inuse"] or c["ssid"] not in saved or blocked.get(c["bssid"], 0) > now or c["signal"] < 35: continue
        e = wifi_est(c) * (1.0 if c["ssid"] == cur["ssid"] else 0.8)     # a different network has to be better by more
        if e > be: best, be = c, e
    return best if best and be >= 1.5 * max(ce, 1.0) else None


# ---------------------------------------------------------------------------------------------- the world
def sh(args, timeout=6):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def log(msg):
    try:
        os.makedirs(ST, exist_ok=True)
        lines = []
        try:
            with open(LOGF) as f: lines = f.read().splitlines()[-59:]
        except Exception: pass
        lines.append(time.strftime("%H:%M:%S ") + msg)
        with open(LOGF, "w") as f: f.write("\n".join(lines) + "\n")
    except Exception: pass


def jload(p, d):
    try:
        with open(p) as f: return json.load(f)
    except Exception: return d


def jsave(p, d):
    try:
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p + ".tmp", "w") as f: json.dump(d, f)
        os.replace(p + ".tmp", p)
    except Exception: pass


def opts():
    return (jload(SETTINGS, {}).get("opt") or {})


def link_info(d, t):
    """everything the router needs to know about one connected device (a few nmcli calls: run for all devices at the same time)"""
    info = {}
    for kv in sh(["nmcli", "-t", "-f", "IP4.GATEWAY,GENERAL.METERED,GENERAL.CONNECTION", "device", "show", d]).splitlines():
        k, _, v = kv.partition(":"); info[k] = v.strip()
    con = info.get("GENERAL.CONNECTION", "")
    nd = sh(["nmcli", "-g", "ipv4.never-default", "connection", "show", con]).strip() if con else ""
    drv = os.path.basename(os.path.realpath("/sys/class/net/%s/device/driver" % d))
    tether = drv in TETHER_DRIVERS
    rate = 0
    if t == "wifi":
        m = re.search(r"tx bitrate:\s*([\d.]+)", sh(["iw", "dev", d, "link"]))
        rate = float(m.group(1)) if m else 0
    else:
        try:
            with open("/sys/class/net/%s/speed" % d) as f: rate = max(0, int(f.read().strip()))
        except Exception: pass
    gw = info.get("IP4.GATEWAY", "")
    return {"iface": d, "kind": "ethernet" if t == "ethernet" else "wifi", "tether": tether, "con": con, "gw": gw if gw not in ("", "--") else "",
            "metered": tether or info.get("GENERAL.METERED", "").startswith(("yes", "guess-yes")), "never_default": nd == "yes", "rate": rate}


def nm_links():
    devs = []
    for ln in sh(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "device"]).splitlines():
        d, t, s = (split_nm(ln) + ["", "", ""])[:3]
        if t not in ("wifi", "ethernet") or not s.startswith("connected") or VPN.match(d): continue
        devs.append((d, t))
    if not devs: return []
    with cf.ThreadPoolExecutor(max_workers=len(devs)) as ex:
        return list(ex.map(lambda x: link_info(*x), devs))


def vpn_default():
    for r in jload_cmd(["ip", "-j", "-4", "route", "show", "default"]):
        if VPN.match(r.get("dev", "")) and int(r.get("metric", 0) or 0) != 20: return True
    return False


def jload_cmd(args):
    try: return json.loads(sh(args) or "[]")
    except Exception: return []


def read_dev():
    try:
        with open(PROCNET) as f: return parse_dev(f.read())
    except Exception:
        return {}


def in_call():
    """a program records the microphone, or holds a camera open: a speed test now would only hurt the call"""
    if mic_busy(jload_cmd(["pactl", "--format=json", "list", "source-outputs"]), jload_cmd(["pactl", "--format=json", "list", "sources"])): return True
    if not glob.glob("/dev/video*"): return False
    for fd in glob.glob("/proc/[0-9]*/fd/*"):
        try:
            if os.readlink(fd).startswith("/dev/video"): return True
        except OSError: continue
    return False


def quiet_reason(gaming):
    """why the 4 MB speed tests are paused right now (\"\" = they may run)"""
    if gaming: return "gaming"
    if on_battery(): return "battery"
    if in_call(): return "call"
    return ""


def probe(l, old, no_test=False):
    """latency / jitter / loss every tick (4 small pings); the speed from the byte counters (free: the highest rate the link really reached);
    a real 4 MB speed test only for a link that has no recent peak, never on a metered link, and never when no_test (battery, call, gaming, just
    after a network change) or while the link is busy.  Returns the record kept for the link; fills l for the decision."""
    i = l["iface"]
    c0, t0 = read_dev().get(i), time.time()
    o = sh(["ping", "-I", i, "-c", "4", "-i", "0.2", "-W", "1", PING_HOST], 8)
    c1, t1 = read_dev().get(i), time.time()
    m = re.search(r"= ([\d.]+)/([\d.]+)/([\d.]+)/([\d.]+)", o); lo = re.search(r"([\d.]+)% packet loss", o)
    l.update(rtt=float(m.group(2)) if m else 999.0, jitter=float(m.group(4)) if m else 99.0, loss=float(lo.group(1)) if lo else 100.0)
    sample = rate_mbps(c0, c1, t1 - t0)                       # what the link carries while we look
    peak, peak_at = peak_update(old.get("peak"), old.get("peak_at", 0), sample, t1)
    prev = old.get("c")                                       # [time, rx, tx] at the end of the last tick: the average since then costs nothing either
    if prev and c1: peak, peak_at = peak_update(peak, peak_at, rate_mbps((prev[1], prev[2]), c1, t1 - prev[0]), t1)
    l["peak"], l["peak_at"] = peak, peak_at
    l["now_mbps"] = round(sample, 1) if sample is not None else None
    l["busy"] = sample is not None and sample >= BUSY_MBPS
    l["mbps"], l["mbps_at"] = old.get("mbps"), old.get("mbps_at", 0)
    if need_test(l, t1, no_test, l["busy"]):
        v = sh(["curl", "-s", "-o", "/dev/null", "--interface", i, "-m", "6", "-w", "%{speed_download}", SPEED_URL], 9).strip()
        try:
            if float(v) > 0: l["mbps"], l["mbps_at"] = round(float(v) * 8 / 1e6, 1), time.time()
        except ValueError: pass
    l["c"] = [t1, c1[0], c1[1]] if c1 else None
    return {k: l.get(k) for k in ("rtt", "jitter", "loss", "mbps", "mbps_at", "peak", "peak_at", "busy", "c")}


def probe_all(links, st, no_test):
    """every link at the same time, each bound to its own interface: a tick takes as long as the slowest link, not the sum"""
    if not links: return
    def one(l):
        try: return probe(l, st["links"].get(l["iface"], {}), no_test)
        except Exception as e:
            log("probe %s failed: %s" % (l["iface"], e)); return None
    with cf.ThreadPoolExecutor(max_workers=len(links)) as ex:
        for l, rec in zip(links, ex.map(one, links)):
            if rec: st["links"][l["iface"]] = rec


def applied_ok(want):
    r = sh(["ip", "-4", "route", "show", "default", "metric", "20"]).strip()
    return (r != "") if want[0] != "reset" else (r == "")


def helper(args):
    r = subprocess.run(["sudo", "-n", HELPER] + args, capture_output=True, text=True, timeout=20)
    if r.returncode != 0: log("helper failed: " + (r.stderr or r.stdout).strip()[:200])
    return r.returncode == 0


def pinned_programs():
    d = jload("/run/halcyon-procnet/orig.json", {})
    return len(d) if isinstance(d, dict) else 0


def route_tick(mode, st, gaming, dry, fast=False, skip=(), mptcp=False):
    links = nm_links()
    for l in links: l["skip"] = l["con"] in skip or l["iface"] in skip
    live = [l for l in links if not l["skip"]]
    st["quiet"] = ""
    if vpn_default():
        want = ("reset",); links = []
    else:
        if len(live) >= 2:                                            # one link: nothing to decide, nothing to measure
            st["quiet"] = quiet_reason(gaming)
            probe_all(live, st, fast or bool(st["quiet"]))
        cur = st.get("plan")
        cur = (cur[0], cur[1]) if cur and len(cur) > 1 else None
        want = plan(mode, links, gaming, cur)
    st["seen"] = [{k: l.get(k) for k in ("iface", "con", "kind", "tether", "metered", "never_default", "skip", "rtt", "jitter", "loss", "mbps", "peak", "now_mbps", "busy", "rate")} for l in links]
    st["pinned"] = pinned_programs()
    st["at"] = time.time()
    if dry: print(json.dumps({"plan": want, "links": st["seen"], "pinned_programs_left_alone": st["pinned"], "speed_tests_paused": st["quiet"]})); return
    if not (list(want) == (st.get("plan") or ["reset"]) and applied_ok(want)):        # else nothing changed, and the route is still (not) there
        ok = helper(["reset"]) if want[0] == "reset" else helper(["apply", "single", want[1]] if want[0] == "single" else ["apply", "ecmp"] + ["%s:%d" % kv for kv in want[1].items()])
        if ok:
            st["plan"] = list(want); log("route: " + json.dumps(want))
            if want[0] == "reset": st["mptcp"] = []
    # Multipath TCP (opt-in): endpoints for the balanced links only, removed again as soon as they are not balanced
    target = sorted(want[1]) if (mptcp and want[0] == "ecmp") else []
    if target != (st.get("mptcp") or []) and (st.get("plan") or ["reset"])[0] == want[0]:
        if helper(["mptcp", "on"] + target if target else ["mptcp", "off"]):
            st["mptcp"] = target; log("multipath TCP: " + (", ".join(target) or "off"))


def wifi_tick(st, gaming):
    manual = os.path.exists(MANUAL) and time.time() - os.path.getmtime(MANUAL) < 1800      # you picked a network by hand: hands off for 30 min
    if gaming or manual: return
    w = st.setdefault("wifi", {"blocked": {}, "last": 0})
    if time.time() - w.get("last", 0) < 600: return
    dev = next((l for l in nm_links() if l["kind"] == "wifi"), None)
    if not dev or dev["metered"]: return
    if in_call(): return                                                                   # moving to another access point drops a call
    cands = []
    for ln in sh(["nmcli", "-t", "-f", "IN-USE,BSSID,SSID,SIGNAL,RATE,FREQ", "device", "wifi", "list", "ifname", dev["iface"], "--rescan", "no"]).splitlines():
        f = split_nm(ln)
        if len(f) < 6: continue
        try: cands.append({"inuse": f[0] == "*", "bssid": f[1], "ssid": f[2], "signal": int(f[3]), "rate": float(f[4].split()[0]), "freq": int(f[5].split()[0])})
        except ValueError: continue
    saved = set()
    for ln in sh(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]).splitlines():
        f = split_nm(ln)
        if len(f) > 1 and ("wireless" in f[1] or f[1] == "wifi"): saved.add(f[0])
    cur = next((c for c in cands if c["inuse"]), None)
    if w.get("prev") and time.time() - w["prev"]["at"] > 10 and not w["prev"].get("checked"):       # did the last move help?
        pv = w["prev"]; pv["checked"] = True
        p = {"iface": dev["iface"], "metered": False, "kind": "wifi", "gw": dev["gw"]}
        probe(p, {}, on_battery())
        if p["loss"] > 20 or (pv.get("mbps") and p.get("mbps") and p["mbps"] < 0.7 * pv["mbps"]):
            w["blocked"][cur["bssid"] if cur else ""] = time.time() + 3600
            log("Wi-Fi: the move to %s was worse, going back" % pv["to"]); sh(["nmcli", "connection", "up", pv["con"], "ifname", dev["iface"], "ap", pv["from"]], 30)
        return
    pick = wifi_choice(cands, saved, {k: v for k, v in w["blocked"].items()}, time.time())
    if pick:
        before = st["links"].get(dev["iface"], {}).get("mbps")
        log("Wi-Fi: %s (est %.0f) -> %s (est %.0f)" % (cur["bssid"], wifi_est(cur), pick["bssid"], wifi_est(pick)))
        sh(["nmcli", "connection", "up", pick["ssid"], "ifname", dev["iface"], "ap", pick["bssid"]], 30)
        w["last"] = time.time(); w["prev"] = {"at": time.time(), "from": cur["bssid"], "to": pick["bssid"], "con": cur["ssid"], "mbps": before}


def status(st, mode, skip, gaming):
    """what the Settings page and the Wi-Fi card show: the saved state plus a LIVE list of the connected links (so the switches are there
    even while Smart routing is off)"""
    out = dict(st)
    out["mode"] = mode
    out["skip"] = sorted(skip)
    out["summary"] = summary(st.get("plan"), st.get("seen") or [], gaming) if mode != "off" else ""
    sh_ = shares(st.get("plan")) if mode != "off" else {}
    live = nm_links()
    names = link_names(live)
    out["links"] = [{"iface": l["iface"], "con": l["con"], "kind": l["kind"], "label": names[l["iface"]], "metered": l["metered"], "tether": l["tether"],
                     "skip": l["con"] in skip or l["iface"] in skip, "share": sh_.get(l["iface"], 0)} for l in live]
    return out


def main():
    a = sys.argv[1:] or ["tick"]
    st = jload(STATEF, {"links": {}})
    st.setdefault("links", {})
    o = opts(); mode = o.get("netRoute") or "off"; wifi_on = o.get("netRouteWifi") is True
    skip = {str(x) for x in (o.get("netRouteSkip") or []) if isinstance(x, str)}
    gaming = os.path.exists(GAMEFLAG)
    if a[0] == "status": print(json.dumps(status(st, mode, skip, gaming))); return 0
    if a[0] == "summary":                                        # from the saved state only (no nmcli): cheap enough for a card that polls
        fresh = time.time() - float(st.get("at") or 0) < 300
        print(summary(st.get("plan"), st.get("seen") or [], gaming) if mode != "off" and fresh else ""); return 0
    if a[0] == "reset": helper(["reset"]); st["plan"] = None; st["mptcp"] = []; jsave(STATEF, st); return 0
    if a[0] in ("plan", "tick"):
        dry = a[0] == "plan"; fast = "--event" in a
        if mode != "off" or st.get("plan"): route_tick(mode, st, gaming, dry, fast, skip, o.get("netRouteMptcp") is True and mode != "off")
        if wifi_on and not dry and not fast: wifi_tick(st, gaming)
        if not dry: jsave(STATEF, st)
        return 0
    print(__doc__); return 2


if __name__ == "__main__":
    sys.exit(main())
