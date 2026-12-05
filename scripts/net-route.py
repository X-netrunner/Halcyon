#!/usr/bin/env python3
"""net-route.py : the smart network router. Not a daemon: a systemd timer starts it every 30 s (scripts/net-route.sh), it looks, maybe
changes ONE route, and exits. Settings > Network > "Smart routing" (opt:netRoute) and "Pick the faster Wi-Fi" (opt:netRouteWifi).

  net-route.py tick     one look (what the timer runs)        net-route.py status     what it sees and what it decided (JSON)
  net-route.py reset    remove its route, back to normal      net-route.py plan       print the decision only, change nothing

Modes (opt:netRoute):   off | balance | smart
  balance  new connections are spread over every usable link, in proportion to how fast each one measured (Ethernet + Wi-Fi, ...).
  smart    balance, except while Gaming mode is on: then every new connection takes the link with the best latency / jitter / loss,
           the others stay as backup (a game talks to one server: two links cannot add up, but one steady link beats a busy one).
What it never does, whatever it finds (the rules, in the order they are checked):
  * Programs you pinned in Startup & processes (right click > a network, or Off) are never touched: this script does not read or write
    their groups, their rules or their tables, and its route (metric 20) sits in the main table, after their policy rule.
  * A link you set to "never use as default route" in NetworkManager is not used. A VPN that carries the default route is left alone.
  * A metered link (phone tethering, a mobile-data hotspot) takes no part in balancing and is never speed-tested (it costs data).
  * It does nothing while it is off, or with fewer than two usable links.
"""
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


# ---------------------------------------------------------------------------------------------- pure decisions (tested)
def est_mbps(l, now):
    """how fast a link is: the last real speed test if it is recent, else a guess from the link rate."""
    if l.get("mbps") and now - l.get("mbps_at", 0) < FRESH:
        return float(l["mbps"])
    rate = float(l.get("rate") or 0)
    if l["kind"] == "ethernet": return max(10.0, rate * 0.8) if rate else 100.0
    return max(5.0, rate * 0.45) if rate else 20.0


def latency_score(l):
    """lower is better: round trip + twice the jitter + a heavy price for loss"""
    return float(l.get("rtt", 60)) + 2 * float(l.get("jitter", 5)) + 25 * float(l.get("loss", 0))


def usable(l):
    return bool(l.get("gw")) and not l.get("never_default") and float(l.get("loss", 0)) < 50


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


def nm_links():
    links = []
    for ln in sh(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "device"]).splitlines():
        d, t, s = (split_nm(ln) + ["", "", ""])[:3]
        if t not in ("wifi", "ethernet") or not s.startswith("connected") or VPN.match(d): continue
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
        links.append({"iface": d, "kind": "ethernet" if t == "ethernet" else "wifi", "tether": tether, "con": con, "gw": info.get("IP4.GATEWAY", "") if info.get("IP4.GATEWAY", "") not in ("", "--") else "",
                      "metered": tether or info.get("GENERAL.METERED", "").startswith(("yes", "guess-yes")), "never_default": nd == "yes", "rate": rate})
    return links


def vpn_default():
    for r in jload_cmd(["ip", "-j", "-4", "route", "show", "default"]):
        if VPN.match(r.get("dev", "")) and int(r.get("metric", 0) or 0) != 20: return True
    return False


def jload_cmd(args):
    try: return json.loads(sh(args) or "[]")
    except Exception: return []


def probe(l, st, gaming):
    """latency / jitter / loss every tick (4 small pings); a real speed test only every 10 min, never on a metered link, never while gaming"""
    i = l["iface"]
    o = sh(["ping", "-I", i, "-c", "4", "-i", "0.2", "-W", "1", PING_HOST], 8)
    m = re.search(r"= ([\d.]+)/([\d.]+)/([\d.]+)/([\d.]+)", o); lo = re.search(r"([\d.]+)% packet loss", o)
    old = st["links"].get(i, {})
    l.update(rtt=float(m.group(2)) if m else 999.0, jitter=float(m.group(4)) if m else 99.0, loss=float(lo.group(1)) if lo else 100.0)
    l["mbps"], l["mbps_at"] = old.get("mbps"), old.get("mbps_at", 0)
    if not l["metered"] and not gaming and l["loss"] < 30 and time.time() - old.get("mbps_at", 0) > THROUGHPUT_EVERY:
        v = sh(["curl", "-s", "-o", "/dev/null", "--interface", i, "-m", "6", "-w", "%{speed_download}", SPEED_URL], 9).strip()
        try:
            if float(v) > 0: l["mbps"], l["mbps_at"] = round(float(v) * 8 / 1e6, 1), time.time()
        except ValueError: pass
    st["links"][i] = {k: l.get(k) for k in ("rtt", "jitter", "loss", "mbps", "mbps_at")}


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


def route_tick(mode, st, gaming, dry):
    links = nm_links()
    if vpn_default():
        want = ("reset",); links = []
    else:
        for l in links: probe(l, st, gaming)
        cur = st.get("plan")
        cur = (cur[0], cur[1]) if cur and len(cur) > 1 else None
        want = plan(mode, links, gaming, cur)
    st["seen"] = [{k: l.get(k) for k in ("iface", "kind", "metered", "never_default", "rtt", "jitter", "loss", "mbps", "rate")} for l in links]
    st["pinned"] = pinned_programs()
    if dry: print(json.dumps({"plan": want, "links": st["seen"], "pinned_programs_left_alone": st["pinned"]})); return
    if list(want) == (st.get("plan") or ["reset"]) and applied_ok(want): return      # nothing changed, and the route is still (not) there
    ok = helper(["reset"]) if want[0] == "reset" else helper(["apply", "single", want[1]] if want[0] == "single" else ["apply", "ecmp"] + ["%s:%d" % kv for kv in want[1].items()])
    if ok:
        st["plan"] = list(want); log("route: " + json.dumps(want))


def wifi_tick(st, gaming):
    manual = os.path.exists(MANUAL) and time.time() - os.path.getmtime(MANUAL) < 1800      # you picked a network by hand: hands off for 30 min
    if gaming or manual: return
    w = st.setdefault("wifi", {"blocked": {}, "last": 0})
    if time.time() - w.get("last", 0) < 600: return
    dev = next((l for l in nm_links() if l["kind"] == "wifi"), None)
    if not dev or dev["metered"]: return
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
        p = {"iface": dev["iface"], "metered": False, "kind": "wifi", "gw": dev["gw"]}; st2 = {"links": {}}; probe(p, st2, False)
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


def main():
    a = sys.argv[1:] or ["tick"]
    st = jload(STATEF, {"links": {}})
    st.setdefault("links", {})
    o = opts(); mode = o.get("netRoute") or "off"; wifi_on = o.get("netRouteWifi") is True
    gaming = os.path.exists(GAMEFLAG)
    if a[0] == "status": print(json.dumps(st)); return 0
    if a[0] == "reset": helper(["reset"]); st["plan"] = None; jsave(STATEF, st); return 0
    if a[0] in ("plan", "tick"):
        dry = a[0] == "plan"
        if mode != "off" or st.get("plan"): route_tick(mode, st, gaming, dry)
        if wifi_on and not dry: wifi_tick(st, gaming)
        if not dry: jsave(STATEF, st)
        return 0
    print(__doc__); return 2


if __name__ == "__main__":
    sys.exit(main())
