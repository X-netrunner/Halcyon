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

# ---- speed from the byte counters (free), the 4 MB test only when needed, and the quiet times
DEV = """Inter-|   Receive                                                |  Transmit
 face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
    lo:  100 1 0 0 0 0 0 0   100 1 0 0 0 0 0 0
enp3s0: 5000000 10 0 0 0 0 0 0   2000 5 0 0 0 0 0 0
 wlan0: 800 3 0 0 0 0 0 0   900 4 0 0 0 0 0 0
"""
d = nr.parse_dev(DEV)
check("parse /proc/net/dev", (d["enp3s0"], d["wlan0"], "face" in d), ((5000000, 2000), (800, 900), False))
check("rate: 12.5 MB in 1 s = 100 Mbit/s", round(nr.rate_mbps((0, 0), (12500000, 0), 1.0), 1), 100.0)
check("rate: counter went back (reset) is no reading", nr.rate_mbps((500, 0), (100, 0), 1.0), None)
check("rate: no time between the readings is no reading", nr.rate_mbps((0, 0), (500, 0), 0.0), None)
check("peak: chatter is not a peak", nr.peak_update(None, 0, 3.0, now), (None, 0))
check("peak: first real transfer", nr.peak_update(None, 0, 80.0, now), (80.0, now))
check("peak: a lower rate keeps the peak", nr.peak_update(80.0, now - 60, 30.0, now), (80.0, now - 60))
check("peak: a higher rate raises it", nr.peak_update(80.0, now - 60, 120.0, now), (120.0, now))
check("peak: an old peak makes way for a lower, real reading", nr.peak_update(80.0, now - 99999, 30.0, now), (30.0, now))
# a recent peak is the speed estimate (and beats a smaller test); with nothing measured the link rate is still the guess
check("est: peak beats the link-rate guess", nr.est_mbps(L("wlan0", peak=90.0, peak_at=now), now), 90.0)
check("est: best of test and peak", nr.est_mbps(L("wlan0", mbps=40.0, mbps_at=now, peak=90.0, peak_at=now), now), 90.0)
check("est: a stale peak is ignored", nr.est_mbps(L("wlan0", peak=999.0, peak_at=now - 99999, rate=100), now), 45.0)
# balance follows the peaks when there is no test at all
p = nr.plan("balance", [L("enp3s0", "ethernet", peak=300.0, peak_at=now), L("wlan0", peak=100.0, peak_at=now)], False, None, now)
check("balance from peaks", p, ("ecmp", {"enp3s0": 192, "wlan0": 64}))
# the 4 MB test
check("test: nothing known, nothing in the way", nr.need_test(L("wlan0"), now, False, False), True)
check("test: not on battery / in a call / gaming / right after a change", nr.need_test(L("wlan0"), now, True, False), False)
check("test: not while the link is busy", nr.need_test(L("wlan0"), now, False, True), False)
check("test: never on a metered link", nr.need_test(L("usb0", "ethernet", metered=True), now, False, False), False)
check("test: a recent peak makes it needless", nr.need_test(L("wlan0", peak=80.0, peak_at=now - 100), now, False, False), False)
check("test: an old peak does not", nr.need_test(L("wlan0", peak=80.0, peak_at=now - 99999), now, False, False), True)
check("test: not again within 10 minutes", nr.need_test(L("wlan0", mbps=50.0, mbps_at=now - 60), now, False, False), False)
check("test: again after 10 minutes", nr.need_test(L("wlan0", mbps=50.0, mbps_at=now - 700), now, False, False), True)
check("test: a dead link is not tested", nr.need_test(L("wlan0", loss=60), now, False, False), False)

# a call: a microphone stream counts, the music bars (they record the speakers' monitor) and a paused stream do not
SRC = [{"index": 1, "name": "alsa_input.pci.analog-stereo", "monitor_of_sink": None}, {"index": 2, "name": "alsa_output.pci.monitor", "monitor_of_sink": 0}]
check("call: microphone in use", nr.mic_busy([{"source": 1, "corked": False}], SRC), True)
check("call: only the music bars (monitor)", nr.mic_busy([{"source": 2, "corked": False}], SRC), False)
check("call: a paused stream", nr.mic_busy([{"source": 1, "corked": True}], SRC), False)
check("call: nothing records", nr.mic_busy([], SRC), False)

# battery: a laptop battery and no charger; the battery of a wireless mouse does not count
import tempfile
def power(*devs):
    root = tempfile.mkdtemp()
    for name, files in devs:
        os.makedirs(os.path.join(root, name))
        for k, v in files.items(): open(os.path.join(root, name, k), "w").write(v + "\n")
    return root
BAT = ("BAT0", {"type": "Battery", "status": "Discharging"}); ACON = ("AC", {"type": "Mains", "online": "1"}); ACOFF = ("AC", {"type": "Mains", "online": "0"})
check("battery: unplugged", nr.on_battery(power(BAT, ACOFF)), True)
check("battery: plugged in", nr.on_battery(power(BAT, ACON)), False)
check("battery: a desktop has none", nr.on_battery(power(ACON)), False)
check("battery: a mouse is not the laptop", nr.on_battery(power(("hidpp", {"type": "Battery", "scope": "Device"}), ACON)), False)
check("battery: no power supplies at all", nr.on_battery(power()), False)

# what the Wi-Fi card says
SEEN = [{"iface": "enp3s0", "kind": "ethernet"}, {"iface": "wlan0", "kind": "wifi"}]
check("summary: balanced", nr.summary(("ecmp", {"enp3s0": 192, "wlan0": 64}), SEEN), "Ethernet 75% \u00b7 Wi-Fi 25%")
check("summary: adds up to 100", sum(nr.shares(("ecmp", {"a": 1, "b": 1, "c": 1})).values()), 100)
check("summary: one link takes everything", nr.summary(("single", "enp3s0"), SEEN), "Ethernet only")
check("summary: gaming", nr.summary(("single", "wlan0"), SEEN, True), "Wi-Fi only \u00b7 best ping")
check("summary: nothing balanced", nr.summary(("reset",), SEEN), "")
check("summary: no plan yet", nr.summary(None, SEEN), "")
check("names: two Ethernet links are told apart", nr.link_names([{"iface": "enp3s0", "kind": "ethernet"}, {"iface": "enp4s0", "kind": "ethernet"}]), {"enp3s0": "Ethernet (enp3s0)", "enp4s0": "Ethernet (enp4s0)"})
check("names: tethering", nr.link_names([{"iface": "usb0", "kind": "ethernet", "tether": True}]), {"usb0": "Tethering"})

# "never balance this link": left out of every plan
p = nr.plan("balance", [L("enp3s0", "ethernet"), L("wlan0", skip=True)], False, None, now)
check("skipped link: nothing left to balance", p, ("reset",))
p = nr.plan("balance", [L("enp3s0", "ethernet", mbps=300, mbps_at=now), L("wlan0", mbps=100, mbps_at=now), L("wlan1", mbps=100, mbps_at=now, skip=True)], False, None, now)
check("skipped link: the others are still balanced", p, ("ecmp", {"enp3s0": 192, "wlan0": 64}))
p = nr.plan("smart", [L("enp3s0", "ethernet", rtt=60), L("wlan0", rtt=10, skip=True), L("wlan1", rtt=30)], True, None, now)
check("skipped link: not the gaming pick either", p, ("single", "wlan1"))

print("%d passed, %d failed" % (ok, bad)); sys.exit(1 if bad else 0)
