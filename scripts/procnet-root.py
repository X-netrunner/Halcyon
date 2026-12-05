#!/usr/bin/env python3
"""procnet-root.py : choose which network a running program may use (Startup & processes > right click).

Runs as root, started by the island through pkexec (the polkit password window). It never takes a program name: only
process ids that belong to the user who asked (PKEXEC_UID), and an interface name that exists on this machine.

  procnet-root.py set off PID...            the programs (and everything they start) get no network at all
  procnet-root.py set if IFACE PID...       their traffic leaves through IFACE only (wlan0, enp3s0, wg0 ...)
  procnet-root.py set default PID...        back to the normal routing of the system
  procnet-root.py clear                     everybody back to normal, every rule removed
  procnet-root.py status                    one line of JSON: which group each moved process is in
  add --dry-run to print what would be done and change nothing

How it works (nothing is installed, nothing stays after a reboot):
  * A process is moved into a control group: /sys/fs/cgroup/halcyon-net/off  or  .../halcyon-net/if-IFACE. Programs it starts
    afterwards inherit the group. The group is the only thing that marks "this program".
  * nftables table  inet halcyon_procnet  matches the group:  off = reject everything but loopback;  if-IFACE = mark the packets.
  * A policy rule sends marked packets to a routing table (copy of the default route of IFACE), and the table's postrouting
    masquerades them, so the answer comes back to the right address even when the program had picked another one before.
Connections that are already open when you switch may drop and reconnect; new ones use the chosen network at once.
"""
import json, os, re, subprocess, sys, time

CG = "/sys/fs/cgroup"
GROUP = "halcyon-net"
TABLE = "halcyon_procnet"
RUN = "/run/halcyon-procnet"
ORIG = RUN + "/orig.json"          # pid -> [start time, the cgroup it was in]: where "default" puts it back
IDX = RUN + "/ifaces.json"         # iface -> small number: mark / routing table / rule priority
MARK0, TABLE0, PRIO0 = 0x4800, 4800, 4800
DRY = "--dry-run" in sys.argv
PROTECTED = re.compile(r"(^|/)(Hyprland|quickshell|systemd|dbus-broker|dbus-daemon|dbus-broker-launch|start-shell\.sh|login|sddm|greetd|pkexec|polkitd)( |$)")


def say(*a):
    print(*a, file=sys.stderr)


def run(args, inp=None, check=False):
    if DRY:
        say("DRY:", " ".join(args), "<<EOF\n" + inp + "EOF" if inp else "")
        return subprocess.CompletedProcess(args, 0, "", "")
    r = subprocess.run(args, input=inp, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise RuntimeError((r.stderr or r.stdout).strip() or "%s failed" % args[0])
    return r


def caller_uid():
    for k in ("PKEXEC_UID", "SUDO_UID"):
        v = os.environ.get(k, "")
        if v.isdigit():
            return int(v)
    return os.getuid() if os.getuid() != 0 else None


def jload(path, default):
    try:
        with open(path) as f:
            return json.load(f)
    except Exception:
        return default


def jsave(path, data):
    if DRY:
        return
    os.makedirs(RUN, exist_ok=True)
    with open(path, "w") as f:
        json.dump(data, f)


# ------------------------------------------------------------------ processes
def stat_of(pid):
    with open("/proc/%d/stat" % pid) as f:
        s = f.read()
    r = s.rfind(")")
    rest = s[r + 2:].split()
    return int(rest[1]), int(rest[19])          # ppid, start time


def cmd_of(pid):
    with open("/proc/%d/cmdline" % pid, "rb") as f:
        return f.read().replace(b"\0", b" ").decode("utf-8", "replace")


def cgroup_of(pid):
    try:
        with open("/proc/%d/cgroup" % pid) as f:
            for ln in f:
                if ln.startswith("0::"):
                    return ln[3:].strip()
    except Exception:
        pass
    return ""


def family(pids):
    """the pids and everything they started (children keep the group of their parent anyway; this catches the ones already running)"""
    kids = {}
    for d in os.listdir("/proc"):
        if d.isdigit():
            try:
                kids.setdefault(stat_of(int(d))[0], []).append(int(d))
            except Exception:
                pass
    out, st = [], list(pids)
    while st:
        p = st.pop()
        if p in out:
            continue
        out.append(p)
        st.extend(kids.get(p, []))
    return out


def allowed(pid, uid):
    if pid < 2 or pid == os.getpid():
        return False
    try:
        if os.stat("/proc/%d" % pid).st_uid != uid:
            return False
        c = cmd_of(pid)
        return c.strip() != "" and not PROTECTED.search(c)     # kernel threads have no command line
    except Exception:
        return False


# ------------------------------------------------------------------ interfaces
def iface_ok(name):
    return bool(re.fullmatch(r"[A-Za-z0-9_.:@-]{1,15}", name)) and name != "lo" and os.path.isdir("/sys/class/net/" + name)


def iface_index(name):
    m = jload(IDX, {})
    if name not in m:
        m[name] = (max(m.values()) + 1) if m else 1
        jsave(IDX, m)
    return m[name]


def ip(*a, fam=4):
    return run(["ip", "-%d" % fam] + list(a))


def build_routes(name, n):
    """a routing table for this interface: its default route and the networks it is directly connected to"""
    tbl = str(TABLE0 + n)
    for fam in (4, 6):
        ip("route", "flush", "table", tbl, fam=fam)
        got_default = False
        r = run(["ip", "-%d" % fam, "-j", "route", "show", "dev", name])
        try:
            routes = json.loads(r.stdout or "[]")
        except Exception:
            routes = []
        for rt in routes:
            dst = rt.get("dst", "")
            if dst == "default":
                args = ["route", "replace", "default"]
                if rt.get("gateway"):
                    args += ["via", rt["gateway"]]
                args += ["dev", name, "table", tbl]
                ip(*args, fam=fam)
                got_default = True
            elif rt.get("scope") == "link" and dst and not dst.startswith("fe80") and dst != "169.254.0.0/16":
                ip("route", "replace", dst, "dev", name, "table", tbl, fam=fam)
        if not got_default and fam == 4:
            # a point-to-point link (VPN) or a network whose default route lives elsewhere: send everything down the interface
            ip("route", "replace", "default", "dev", name, "table", tbl, fam=fam)
        ip("rule", "del", "priority", str(PRIO0 + n), fam=fam)
        ip("rule", "add", "fwmark", hex(MARK0 + n), "lookup", tbl, "priority", str(PRIO0 + n), fam=fam)


def drop_routes(n):
    tbl = str(TABLE0 + n)
    for fam in (4, 6):
        ip("rule", "del", "priority", str(PRIO0 + n), fam=fam)
        ip("route", "flush", "table", tbl, fam=fam)


# ------------------------------------------------------------------ the groups
def group_dir(g):
    return "%s/%s/%s" % (CG, GROUP, g)


def groups_in_use():
    """the groups that still hold at least one process"""
    out = []
    base = "%s/%s" % (CG, GROUP)
    try:
        names = sorted(os.listdir(base))
    except Exception:
        return out
    for g in names:
        d = base + "/" + g
        if not os.path.isdir(d):
            continue
        try:
            with open(d + "/cgroup.procs") as f:
                busy = f.read().strip() != ""
        except Exception:
            busy = False
        if busy:
            out.append(g)
        else:
            try:
                os.rmdir(d)
            except Exception:
                pass
    return out


def move(pid, g):
    d = group_dir(g)
    if not DRY:
        os.makedirs(d, exist_ok=True)
        try:
            with open(d + "/cgroup.procs", "w") as f:
                f.write(str(pid))
        except ProcessLookupError:
            return False
        except OSError as e:
            say("could not move %d: %s" % (pid, e))
            return False
    else:
        say("DRY: move %d -> %s" % (pid, d))
    return True


def remember(pid):
    cur = cgroup_of(pid)
    if cur == "" or ("/" + GROUP + "/") in (cur + "/"):
        return
    try:
        o = jload(ORIG, {})
        o[str(pid)] = [stat_of(pid)[1], cur]
        jsave(ORIG, o)
    except Exception:
        pass


def put_back(pid, uid):
    o = jload(ORIG, {})
    rec = o.get(str(pid))
    target = None
    try:
        if rec and rec[0] == stat_of(pid)[1] and os.path.isdir(CG + rec[1]):
            target = rec[1]
    except Exception:
        pass
    if target is None:
        fb = "/user.slice/user-%d.slice/user@%d.service/app.slice" % (uid, uid)
        target = fb if os.path.isdir(CG + fb) else None
    if target is None:
        return False
    if DRY:
        say("DRY: move %d back to %s" % (pid, target))
    else:
        try:
            with open(CG + target + "/cgroup.procs", "w") as f:
                f.write(str(pid))
        except Exception as e:
            say("could not move %d back: %s" % (pid, e))
            return False
    o.pop(str(pid), None)
    jsave(ORIG, o)
    return True


# ------------------------------------------------------------------ nftables
def ruleset(groups):
    lines = ["table inet %s {" % TABLE]
    filt, mark, nat = [], [], []
    for g in groups:
        path = "%s/%s" % (GROUP, g)
        if g == "off":
            filt.append('    socket cgroupv2 level 2 "%s" counter reject' % path)
        elif g.startswith("if-"):
            name = g[3:]
            n = iface_index(name)
            mark.append('    socket cgroupv2 level 2 "%s" meta mark set %s' % (path, hex(MARK0 + n)))
            nat.append('    meta mark %s oifname "%s" masquerade' % (hex(MARK0 + n), name))
    lines += ["  chain out_filter {", "    type filter hook output priority filter; policy accept;", '    oifname "lo" accept'] + filt + ["  }"]
    lines += ["  chain out_route {", "    type route hook output priority mangle; policy accept;"] + mark + ["  }"]
    lines += ["  chain post_nat {", "    type nat hook postrouting priority srcnat; policy accept;"] + nat + ["  }"]
    lines.append("}")
    return "\n".join(lines) + "\n"


def apply_rules():
    groups = groups_in_use()
    m = jload(IDX, {})
    # routes for every interface that has a group, removed for the ones that have not
    live = {g[3:] for g in groups if g.startswith("if-")}
    for name in sorted(live):
        if iface_ok(name):
            build_routes(name, iface_index(name))
    for name, n in m.items():
        if name not in live:
            drop_routes(n)
    run(["nft", "delete", "table", "inet", TABLE])          # fine when it is not there yet
    if groups:
        run(["nft", "-f", "-"], inp=ruleset(groups), check=True)


# ------------------------------------------------------------------ commands
def cmd_set(args, uid):
    if not args:
        return 2
    mode = args[0]
    if mode == "if":
        if len(args) < 3 or not iface_ok(args[1]):
            say("that network interface does not exist")
            return 2
        target, pids = "if-" + args[1], args[2:]
    elif mode == "off":
        target, pids = "off", args[1:]
    elif mode == "default":
        target, pids = None, args[1:]
    else:
        return 2
    want = [int(p) for p in pids if p.isdigit()]
    if not want:
        return 2
    if not DRY and not os.path.exists(CG + "/cgroup.controllers"):
        say("this system does not use unified cgroups (cgroup v2): the network choice is not available")
        return 4
    if not DRY and subprocess.run(["which", "nft"], capture_output=True).returncode != 0:
        say("nft (nftables) is not installed:  sudo pacman -S nftables")
        return 5
    moved = 0
    for pid in family([p for p in want if allowed(p, uid)]):
        if not allowed(pid, uid):
            continue
        if target is None:
            moved += put_back(pid, uid)
        else:
            remember(pid)
            moved += move(pid, target)
    try:
        apply_rules()
    except RuntimeError as e:
        say(str(e))
        return 6
    return 0 if moved or DRY else 3


def cmd_clear(uid):
    base = "%s/%s" % (CG, GROUP)
    try:
        for g in os.listdir(base):
            try:
                with open("%s/%s/cgroup.procs" % (base, g)) as f:
                    pids = [int(x) for x in f.read().split()]
            except Exception:
                pids = []
            for p in pids:
                put_back(p, uid)
    except Exception:
        pass
    apply_rules()
    return 0


def cmd_status():
    out, base = {}, "%s/%s" % (CG, GROUP)
    try:
        for g in os.listdir(base):
            with open("%s/%s/cgroup.procs" % (base, g)) as f:
                for x in f.read().split():
                    out[x] = g
    except Exception:
        pass
    print(json.dumps(out))
    return 0


def main():
    a = [x for x in sys.argv[1:] if x != "--dry-run"]
    if not a:
        print(__doc__)
        return 2
    if a[0] == "status":
        return cmd_status()
    uid = caller_uid()
    if uid is None:
        say("run it through pkexec (it needs to know whose programs these are)")
        return 2
    if not DRY and os.geteuid() != 0:
        say("this needs root: pkexec python3 %s ..." % sys.argv[0])
        return 2
    if a[0] == "set":
        return cmd_set(a[1:], uid)
    if a[0] == "clear":
        return cmd_clear(uid)
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
