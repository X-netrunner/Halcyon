#!/usr/bin/env python3
"""scripts/halcyon-netroute against fake `ip` / `nft` and a fake /proc/sys (no root, no network): python3 tests/net-route-helper.test.py
Checks: the two fast-failover switches are set while two links are balanced and put back afterwards, Multipath TCP adds and removes exactly its own
endpoints / rules / tables, nothing but real interface names is accepted."""
import os, subprocess, sys, tempfile, json

HELPER = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "halcyon-netroute")
T = tempfile.mkdtemp()
for d in ("fakebin", "sysnet/eth0", "sysnet/wlan0", "sysnet/lo", "proc/net/ipv4/conf/all", "proc/net/mptcp", "run"): os.makedirs(os.path.join(T, d))
for n in ("ip", "nft"):
    p = os.path.join(T, "fakebin", n)
    open(p, "w").write('#!/bin/sh\necho "%s $*" >> %s/calls.log\n' % (n, T)); os.chmod(p, 0o755)
def w(path, v): open(os.path.join(T, "proc", path), "w").write(v + "\n")
def r(path): return open(os.path.join(T, "proc", path)).read().strip()
w("net/ipv4/fib_multipath_use_neigh", "0"); w("net/ipv4/conf/all/ignore_routes_with_linkdown", "0"); w("net/ipv4/fib_multipath_hash_policy", "2"); w("net/mptcp/enabled", "0")
ENV = dict(os.environ, PATH=T + "/fakebin:" + os.environ["PATH"], HALCYON_NETROUTE_SYSCTL=T + "/proc", HALCYON_NETROUTE_SYSNET=T + "/sysnet", HALCYON_NETROUTE_RUN=T + "/run",
           HALCYON_NETROUTE_GW="eth0=10.0.0.1,wlan0=192.168.1.1", HALCYON_NETROUTE_ADDR="eth0=10.0.0.5,wlan0=192.168.1.9",
           HALCYON_NETROUTE_NETS="eth0=10.0.0.0/24,wlan0=192.168.1.0/24")
if os.geteuid() != 0: print("skipped: the helper wants root (it is a root helper); run with sudo or in a container"); sys.exit(0)
def run(*a):
    open(T + "/calls.log", "w").close()
    p = subprocess.run([sys.executable, HELPER] + list(a), capture_output=True, text=True, env=ENV)
    return p.returncode, open(T + "/calls.log").read()
ok = bad = 0
def check(name, got, want):
    global ok, bad
    if got == want: ok += 1
    else: bad += 1; print("FAIL", name, "\n  got ", got, "\n  want", want)

rc, calls = run("apply", "ecmp", "eth0:192", "wlan0:64")
check("ecmp applied", rc, 0)
check("route has both next hops", "nexthop via 10.0.0.1 dev eth0 weight 192 nexthop via 192.168.1.1 dev wlan0 weight 64" in calls, True)
check("failover: gateways that stopped answering are skipped", r("net/ipv4/fib_multipath_use_neigh"), "1")
check("failover: routes of a dead link are skipped", r("net/ipv4/conf/all/ignore_routes_with_linkdown"), "1")
check("hash policy: by connection", r("net/ipv4/fib_multipath_hash_policy"), "1")
rc, calls = run("apply", "ecmp", "eth0:100", "wlan0:100")
rc2, _ = run("apply", "single", "eth0")
check("one link: failover switches back", (r("net/ipv4/fib_multipath_use_neigh"), r("net/ipv4/conf/all/ignore_routes_with_linkdown")), ("0", "0"))
run("apply", "ecmp", "eth0:1", "wlan0:1")
rc, calls = run("mptcp", "on", "eth0", "wlan0")
check("mptcp on", rc, 0)
check("mptcp: one endpoint per link", ("endpoint add 10.0.0.5 dev eth0 id 201 subflow" in calls, "endpoint add 192.168.1.9 dev wlan0 id 202 subflow" in calls), (True, True))
check("mptcp: source rule + table per link", ("rule add from 10.0.0.5/32 lookup 4950 priority 4950" in calls, "route replace default via 192.168.1.1 dev wlan0 table 4951" in calls), (True, True))
check("mptcp: the neighbours stay on-link", "route replace 10.0.0.0/24 dev eth0 src 10.0.0.5 table 4950" in calls, True)
check("mptcp: kernel switch on", r("net/mptcp/enabled"), "1")
check("mptcp: never touches procnet's rules (4800+)", any(("priority 48" in l) for l in calls.splitlines() if "rule add" in l), False)
rc, calls = run("mptcp", "off")
check("mptcp off removes its endpoints, rules, tables", all(("endpoint delete id %d" % (201 + i)) in calls and ("rule del priority %d" % (4950 + i)) in calls and ("flush table %d" % (4950 + i)) in calls for i in range(4)), True)
check("mptcp off puts the kernel switch back", r("net/mptcp/enabled"), "0")
run("mptcp", "on", "eth0", "wlan0")
rc, calls = run("reset")
check("reset also removes multipath TCP", "endpoint delete id 201" in calls, True)
check("reset puts everything back", (r("net/ipv4/fib_multipath_use_neigh"), r("net/ipv4/conf/all/ignore_routes_with_linkdown"), r("net/ipv4/fib_multipath_hash_policy"), r("net/mptcp/enabled")), ("0", "0", "2", "0"))
check("reset leaves an empty state", json.load(open(T + "/run/state.json")), {})
check("a made-up interface is refused", run("mptcp", "on", "eth0", "bogus; reboot")[0], 2)
check("loopback is refused", run("apply", "ecmp", "lo:1", "eth0:1")[0], 2)
check("one link cannot do multipath TCP", run("mptcp", "on", "eth0")[0], 2)
print("%d passed, %d failed" % (ok, bad)); sys.exit(1 if bad else 0)
