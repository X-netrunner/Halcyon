#!/usr/bin/env python3
"""scripts/halcyon-dl.py: the pure parts and a real split download from a local server that answers range requests: python3 tests/halcyon-dl.test.py"""
import hashlib, http.server, importlib.util, os, subprocess, sys, tempfile, threading
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("dl", os.path.join(HERE, "..", "scripts", "halcyon-dl.py")); dl = importlib.util.module_from_spec(spec); spec.loader.exec_module(dl)
ok = bad = 0
def check(name, got, want):
    global ok, bad
    if got == want: ok += 1
    else: bad += 1; print("FAIL", name, "\n  got ", got, "\n  want", want)
check("url: https ok", dl.valid_url("https://example.com/a.iso"), True)
check("url: file:// refused", dl.valid_url("file:///etc/passwd"), False)
check("url: a space refused (nothing reaches a shell, but it is not a link)", dl.valid_url("https://x.org/a b"), False)
check("url: no host", dl.valid_url("https:///a"), False)
check("name from the url", dl.file_name("https://x.org/dir/My%20File.iso?x=1"), "My File.iso")
check("name: no path", dl.file_name("https://x.org/"), "download")
check("name: no traversal", dl.file_name("https://x.org/a", "../../etc/passwd"), "passwd")
check("name: no hidden file", dl.file_name("https://x.org/a", ".bashrc"), "bashrc")
check("pieces cover the file exactly", (dl.pieces(10, 4), dl.pieces(8, 4)), ([(0, 0, 3), (1, 4, 7), (2, 8, 9)], [(0, 0, 3), (1, 4, 7)]))
check("headers: the last response counts", dl.parse_headers("HTTP/1.1 302 Found\r\nLocation: x\r\n\r\nHTTP/1.1 200 OK\r\nContent-Length: 99\r\nAccept-Ranges: bytes\r\n\r\n"), (99, True))
check("headers: no ranges", dl.parse_headers("HTTP/1.1 200 OK\r\nContent-Length: 99\r\n\r\n"), (99, False))
check("headers: compressed body cannot be split by bytes", dl.parse_headers("HTTP/1.1 200 OK\r\nContent-Length: 9\r\nAccept-Ranges: bytes\r\nContent-Encoding: gzip\r\n\r\n"), (9, False))
d = tempfile.mkdtemp(); open(os.path.join(d, "a.bin"), "w").close()
check("free name", (dl.free_name(d, "new.bin"), dl.free_name(d, "a.bin")), ("new.bin", "a (1).bin"))

data = os.urandom(9 * 1024 * 1024 + 77)
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_HEAD(self):
        self.send_response(200); self.send_header("Content-Length", str(len(data))); self.send_header("Accept-Ranges", "bytes"); self.end_headers()
    def do_GET(self):
        r = self.headers.get("Range")
        if r:
            a, b = [int(x) for x in r.split("=")[1].split("-")]
            self.send_response(206); self.send_header("Content-Length", str(b - a + 1)); self.end_headers(); self.wfile.write(data[a:b + 1])
        else:
            self.send_response(200); self.send_header("Content-Length", str(len(data))); self.end_headers(); self.wfile.write(data)
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
url = "http://127.0.0.1:%d/big.bin" % srv.server_address[1]
out = tempfile.mkdtemp()
env = dict(os.environ, PATH="/nonexistent-aria:" + os.environ["PATH"])
p = subprocess.run([sys.executable, os.path.join(HERE, "..", "scripts", "halcyon-dl.py"), url, "--dir", out, "--links", "lo,lo"], capture_output=True, text=True, env=env)
check("split download finishes", p.returncode, 0)
check("split download is byte for byte the file", open(os.path.join(out, "big.bin"), "rb").read() == data, True)
p = subprocess.run([sys.executable, os.path.join(HERE, "..", "scripts", "halcyon-dl.py"), "file:///etc/passwd", "--dir", out], capture_output=True, text=True)
check("a file:// link is refused", p.returncode, 2)
print("%d passed, %d failed" % (ok, bad)); sys.exit(1 if bad else 0)
