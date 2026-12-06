# Writes test torrents and prints the expected info hashes: v1, private v1, hybrid v1+v2, broken.
import hashlib, sys, os
def be(v):
    if isinstance(v, int): return b"i%de" % v
    if isinstance(v, str): v = v.encode()
    if isinstance(v, bytes): return b"%d:%s" % (len(v), v)
    if isinstance(v, list): return b"l" + b"".join(be(x) for x in v) + b"e"
    if isinstance(v, dict): return b"d" + b"".join(be(k) + be(v[k]) for k in sorted(v)) + b"e"
out = sys.argv[1]
cases = {
  "v1": {"announce": "http://t.example/a", "info": {"name": "Some Show S01E01 1080p", "piece length": 16384, "pieces": b"\x01" * 20, "length": 1000}},
  "private": {"announce": "https://priv.example/ann?k=1&x=2", "announce-list": [["https://priv.example/ann?k=1&x=2"], ["udp://b.example:80"]],
              "info": {"name": "Movie (2024)", "piece length": 16384, "pieces": b"\x02" * 20, "length": 5, "private": 1}},
  "hybrid": {"info": {"name": "hybrid", "meta version": 2, "piece length": 16384, "pieces": b"\x03" * 20, "length": 7, "file tree": {}}},
}
for k, v in cases.items():
    data = be(v); open(os.path.join(out, k + ".torrent"), "wb").write(data)
    info = be(v["info"])
    print(k, "btih", hashlib.sha1(info).hexdigest(), "btmh 1220" + hashlib.sha256(info).hexdigest() if k == "hybrid" else "")
open(os.path.join(out, "broken.torrent"), "wb").write(b"<html>not a torrent</html>")
