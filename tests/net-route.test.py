#!/usr/bin/env python3
"""Decision tests for scripts/net-route.py (no network needed): python3 tests/net-route.test.py"""
import importlib.util, sys, os
spec = importlib.util.spec_from_file_location("nr", os.path.join(os.path.dirname(__file__), "..", "scripts", "net-route.py"))
nr = importlib.util.module_from_spec(spec); spec.loader.exec_module(nr)
ok = bad = 0
def check(name, got, want):
    global ok, bad
    if got == want: ok += 1
    else: bad += 1; print("FAIL", name, "\n  got ", got, "\n  want", want)
now = 1000000.0
def L(i, kind="wifi", **k):
    d = {"iface": i, "kind": kind, "gw": "10.0.0.1", "metered": False, "never_default": False, "rtt": 20, "jitter": 2, "loss": 0, "rate": 300}
    d.update(k); return d

# balance: weights follow measured speed
p = nr.plan("balance", [L("enp3s0", "ethernet", mbps=300, mbps_at=now), L("wlan0", mbps=100, mbps_at=now)], False, None, now)
check("balance weights", p, ("ecmp", {"enp3s0": 192, "wlan0": 64}))
# a link a tenth as fast is left out
p = nr.plan("balance", [L("enp3s0", "ethernet", mbps=500, mbps_at=now), L("wlan0", mbps=20, mbps_at=now)], False, None, now)
check("slow link left out", p, ("single", "enp3s0"))
# tethering (metered) takes no part in balancing
p = nr.plan("balance", [L("enp3s0", "ethernet", mbps=300, mbps_at=now), L("enp0s20u1", "ethernet", metered=True, mbps=300, mbps_at=now)], False, None, now)
check("metered not balanced", p, ("reset",))
# one link: nothing to do
check("one link", nr.plan("balance", [L("wlan0")], False, None, now), ("reset",))
# off
check("off", nr.plan("off", [L("a"), L("b")], False, None, now), ("reset",))
# never-default (user setting in NetworkManager) is respected
p = nr.plan("balance", [L("enp3s0", "ethernet"), L("wlan0", never_default=True)], False, None, now)
check("never-default respected", p, ("reset",))
# smart + gaming: best latency, others backup
p = nr.plan("smart", [L("enp3s0", "ethernet", rtt=35, jitter=9), L("wlan0", rtt=14, jitter=2)], True, None, now)
check("gaming best latency", p, ("single", "wlan0"))
# smart without gaming = balance
p = nr.plan("smart", [L("enp3s0", "ethernet", mbps=300, mbps_at=now), L("wlan0", mbps=100, mbps_at=now)], False, None, now)
check("smart idle = balance", p[0], "ecmp")
# gaming: no flapping for a few ms
p = nr.plan("smart", [L("enp3s0", "ethernet", rtt=20, jitter=2), L("wlan0", rtt=18, jitter=2)], True, ("single", "enp3s0"), now)
check("gaming hysteresis", p, ("single", "enp3s0"))
# gaming: a tether must be clearly better than a free link
p = nr.plan("smart", [L("wlan0", rtt=30, jitter=3), L("usb0", "ethernet", metered=True, rtt=27, jitter=3)], True, None, now)
check("tether needs a clear win", p, ("single", "wlan0"))
p = nr.plan("smart", [L("wlan0", rtt=60, jitter=10, loss=2), L("usb0", "ethernet", metered=True, rtt=20, jitter=2)], True, None, now)
check("tether wins when much better", p, ("single", "usb0"))
# a dead link (loss) is not used
p = nr.plan("balance", [L("enp3s0", "ethernet"), L("wlan0", loss=80)], False, None, now)
check("dead link", p, ("reset",))
# small weight changes do not re-apply
cur = ("ecmp", {"enp3s0": 192, "wlan0": 64})
p = nr.plan("balance", [L("enp3s0", "ethernet", mbps=310, mbps_at=now), L("wlan0", mbps=100, mbps_at=now)], False, cur, now)
check("weights stay", p, cur)

# nmcli parsing: escaped colons in the BSSID
check("split_nm", nr.split_nm(r"*:AA\:BB\:CC\:DD\:EE\:FF:Home:78:270 Mbit/s:5180 MHz"), ["*", "AA:BB:CC:DD:EE:FF", "Home", "78", "270 Mbit/s", "5180 MHz"])

# Wi-Fi: the faster access point wins by a clear margin, not by signal alone
def C(b, s, sig, rate, f, inuse=False): return {"bssid": b, "ssid": s, "signal": sig, "rate": rate, "freq": f, "inuse": inuse}
cands = [C("A", "Home", 80, 72, 2437, True), C("B", "Home", 60, 866, 5180)]        # stronger 2.4 GHz, weaker but far faster 5 GHz
check("wifi: speed beats signal", (nr.wifi_choice(cands, {"Home"}, {}, now) or {}).get("bssid"), "B")
cands = [C("A", "Home", 70, 300, 5180, True), C("B", "Home", 75, 320, 5180)]
check("wifi: no move for a small gain", nr.wifi_choice(cands, {"Home"}, {}, now), None)
cands = [C("A", "Home", 70, 72, 2437, True), C("B", "Home", 60, 866, 5180)]
check("wifi: blocked access point skipped", nr.wifi_choice(cands, {"Home"}, {"B": now + 100}, now), None)
cands = [C("A", "Home", 70, 72, 2437, True), C("B", "Cafe", 60, 866, 5180)]
check("wifi: unsaved network never", nr.wifi_choice(cands, {"Home"}, {}, now), None)
check("wifi: too weak never", nr.wifi_choice([C("A", "Home", 70, 72, 2437, True), C("B", "Home", 20, 866, 5180)], {"Home"}, {}, now), None)

print("%d passed, %d failed" % (ok, bad)); sys.exit(1 if bad else 0)
