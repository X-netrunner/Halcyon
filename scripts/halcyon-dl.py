#!/usr/bin/env python3
"""halcyon-dl.py : download ONE file over several network links at once (Ethernet + Wi-Fi ...). The launcher command "Download the copied link
over all networks" runs it; it is never started by the routing behind your back.

  halcyon-dl.py URL [-o NAME] [--dir DIR]       download URL (http / https) into ~/Downloads (or DIR)
  halcyon-dl.py --clipboard                     the same, for the link on the clipboard
  --links IF,IF   use exactly these interfaces (default: the connected Ethernet / Wi-Fi links Smart routing may use)
  --notify        say what is happening with a notification (the launcher uses it)

Why this exists: Smart routing balances CONNECTIONS, so one download still uses one link. This splits one file into pieces and fetches the pieces
over every link, each bound to its own interface; a faster link simply takes more pieces. It needs a server that answers range requests
(most do); when it does not, or the file is small, or only one link is usable, the file is downloaded normally over the best link.
With aria2c installed that supports --multiple-interface, aria2c does the work instead (it also resumes). Metered links (phone tethering)
and links you switched off in Settings > Smart routing are never used. No shell is involved: the link is passed to curl as one argument.
"""
import argparse, concurrent.futures as cf, importlib.util, os, queue, re, shutil, subprocess, sys, threading, time
from urllib.parse import unquote, urlparse

HERE = os.path.dirname(os.path.abspath(__file__))
CHUNK = 4 * 1024 * 1024            # bytes per piece: small enough that the faster link keeps taking more, big enough that curl's start-up does not matter
MIN_SPLIT = 8 * 1024 * 1024        # a file smaller than this is not worth splitting
TRIES = 3                          # a piece that fails is handed to another link, this many times


def say(*a): print(*a, file=sys.stderr, flush=True)


def notify(on, title, body=""):
    if on and shutil.which("notify-send"):
        subprocess.run(["notify-send", "-a", "Halcyon", "-i", "folder-download-symbolic", title, body], capture_output=True)


# ---------------------------------------------------------------------------------------------- pure parts (tested)
def valid_url(u):
    p = urlparse(u.strip())
    return p.scheme in ("http", "https") and bool(p.netloc) and not re.search(r"\s", u.strip())


def file_name(url, given=None):
    n = given or unquote(os.path.basename(urlparse(url).path)) or "download"
    n = os.path.basename(n.replace("\\", "/")).lstrip(".") or "download"
    return n[:200]


def free_name(d, n):
    """a name that does not exist yet in d: file.zip, file (1).zip ..."""
    if not os.path.exists(os.path.join(d, n)): return n
    base, ext = os.path.splitext(n)
    for i in range(1, 1000):
        c = "%s (%d)%s" % (base, i, ext)
        if not os.path.exists(os.path.join(d, c)): return c
    return n


def parse_headers(text):
    """the headers of the LAST response (after redirects) -> (size or None, accepts_ranges)"""
    blocks = [b for b in re.split(r"\r?\n\r?\n", text.strip()) if b.strip().upper().startswith("HTTP/")]
    if not blocks: return None, False
    h = {}
    for ln in blocks[-1].splitlines()[1:]:
        k, _, v = ln.partition(":")
        h[k.strip().lower()] = v.strip()
    try: size = int(h.get("content-length", ""))
    except ValueError: size = None
    return size, h.get("accept-ranges", "").lower() == "bytes" and "content-encoding" not in h


def pieces(size, chunk=CHUNK):
    """[(index, first_byte, last_byte)] covering 0..size-1"""
    return [(i, a, min(a + chunk, size) - 1) for i, a in enumerate(range(0, size, chunk))]


# ---------------------------------------------------------------------------------------------- the world
def load_router():
    spec = importlib.util.spec_from_file_location("nr", os.path.join(HERE, "net-route.py"))
    nr = importlib.util.module_from_spec(spec); spec.loader.exec_module(nr)
    return nr


def pick_links():
    """the interfaces Smart routing may use, best first (unmetered, with a gateway, not switched off in Settings)"""
    nr = load_router()
    o = nr.opts(); skip = {str(x) for x in (o.get("netRouteSkip") or []) if isinstance(x, str)}
    st = nr.jload(nr.STATEF, {"links": {}}); now = time.time()
    out = []
    for l in nr.nm_links():
        if l["metered"] or l["never_default"] or not l["gw"] or l["con"] in skip or l["iface"] in skip: continue
        l.update(st.get("links", {}).get(l["iface"], {}))
        out.append((nr.est_mbps(l, now), l["iface"]))
    return [i for _, i in sorted(out, reverse=True)]


def curl(args, timeout=None):
    return subprocess.run(["curl", "-sS", "-L", "--fail", "--connect-timeout", "10"] + args, capture_output=True, timeout=timeout)


def aria_multi():
    a = shutil.which("aria2c")
    if not a: return None
    r = subprocess.run([a, "--help=#all"], capture_output=True, text=True)
    return a if "--multiple-interface" in (r.stdout + r.stderr) else None


def download_split(url, links, size, out_path, progress=True):
    """fetch the pieces over every link; a faster link takes more of them. Returns True when the file is complete and the right size."""
    todo = queue.Queue()
    for p in pieces(size): todo.put((p, 0))
    total = len(pieces(size))
    fd = os.open(out_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
    done = [0]; lock = threading.Lock(); failed = threading.Event(); per = {l: 0 for l in links}
    def worker(link):
        while not failed.is_set():
            try: (i, a, b), tries = todo.get_nowait()
            except queue.Empty: return
            try:
                r = curl(["--interface", link, "-r", "%d-%d" % (a, b), "-o", "-", url], 120)
                if r.returncode != 0 or len(r.stdout) != b - a + 1: raise OSError(r.stderr.decode(errors="replace").strip()[:120] or "short piece")
                os.pwrite(fd, r.stdout, a)
                with lock: done[0] += 1; per[link] += 1
            except Exception as e:
                if tries + 1 >= TRIES: failed.set(); say("a piece failed %d times (%s): giving up" % (TRIES, e)); return
                todo.put(((i, a, b), tries + 1))               # another link (or this one again) gets it
                if len(links) > 1: time.sleep(0.2)
    with cf.ThreadPoolExecutor(max_workers=len(links)) as ex:
        futs = [ex.submit(worker, l) for l in links]
        t0 = time.time()
        while not all(f.done() for f in futs):
            time.sleep(1.0)
            if progress: say("%3d%%  pieces per link: %s" % (100 * done[0] // total, ", ".join("%s %d" % kv for kv in per.items())))
    os.close(fd)
    ok = done[0] == total and not failed.is_set() and os.path.getsize(out_path) == size
    if ok: say("done in %.0f s; pieces per link: %s" % (time.time() - t0, ", ".join("%s %d" % kv for kv in per.items())))
    return ok


def main():
    ap = argparse.ArgumentParser(description="download one file over several networks at once")
    ap.add_argument("url", nargs="?"); ap.add_argument("-o", dest="name"); ap.add_argument("--dir", default=os.path.expanduser("~/Downloads"))
    ap.add_argument("--links", default=""); ap.add_argument("--notify", action="store_true"); ap.add_argument("--clipboard", action="store_true")
    a = ap.parse_args()
    url = a.url
    if a.clipboard:
        url = subprocess.run(["wl-paste", "-n"], capture_output=True, text=True).stdout.strip().splitlines()[0:1]
        url = url[0] if url else ""
    if not url or not valid_url(url):
        say("Copy a download link (http or https) first."); notify(a.notify, "Nothing to download", "Copy a download link first, then run this again."); return 2
    if not shutil.which("curl"): say("curl is missing"); return 3
    os.makedirs(a.dir, exist_ok=True)
    name = free_name(a.dir, file_name(url, a.name)); out = os.path.join(a.dir, name)
    links = [x for x in a.links.split(",") if x] or pick_links()
    if len(links) < 2:
        say("Only one usable link (%s): downloading normally." % (links[0] if links else "none found"))
        notify(a.notify, "Downloading " + name, "Only one network is usable, so this is a normal download.")
        args = (["--interface", links[0]] if links else []) + ["-o", out, url]
        return 0 if curl(args).returncode == 0 else 1
    aria = aria_multi()
    if aria:
        notify(a.notify, "Downloading " + name, "Over " + " + ".join(links) + " (aria2)")
        r = subprocess.run([aria, "--multiple-interface=" + ",".join(links), "-x", str(4 * len(links)), "-s", str(4 * len(links)), "-k", "1M", "--auto-file-renaming=false",
                            "-d", a.dir, "-o", name, url])
        notify(a.notify, ("Downloaded " if r.returncode == 0 else "Download failed: ") + name)
        return r.returncode
    h = curl(["-I", "--interface", links[0], url], 30)
    size, ranged = parse_headers(h.stdout.decode(errors="replace")) if h.returncode == 0 else (None, False)
    if not size or not ranged or size < MIN_SPLIT:
        say("The server does not allow ranges, or the file is small: normal download over %s." % links[0])
        notify(a.notify, "Downloading " + name, "This server cannot be split (or the file is small): over %s only." % links[0])
        ok = curl(["--interface", links[0], "-o", out, url]).returncode == 0
    else:
        notify(a.notify, "Downloading " + name, "%.0f MB over %s" % (size / 1e6, " + ".join(links)))
        ok = download_split(url, links, size, out)
    if not ok and os.path.exists(out): os.remove(out)
    notify(a.notify, ("Downloaded " if ok else "Download failed: ") + name, out if ok else "")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
