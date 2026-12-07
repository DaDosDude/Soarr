#!/bin/sh
# A local SABnzbd for testing Soarr (bug reports, new features) in Docker, with a fake Usenet server inside
# that answers "article not found", so downloads fail fast: queue, history, failure reasons and retry can all
# be tried without a real news server or real downloads.
#
#   tests/sab_test_server.sh start     create or start it, print address and API key
#   tests/sab_test_server.sh stop      stop it (settings and test items are kept)
#   tests/sab_test_server.sh status    running or not, address and API key
#   tests/sab_test_server.sh remove    remove the container (the folder with settings stays)
#
# Settings: SAB_VERSION (image tag, default "latest"; e.g. 4.3.3 to reproduce a report on an older SABnzbd;
# each version gets its own container and folder), SAB_PORT (default 8085), SAB_DIR (default
# ~/soarr-test/sabnzbd[-<version>]). Image: lscr.io/linuxserver/sabnzbd. Needs Docker.
set -e

VERSION=${SAB_VERSION:-latest}
PORT=${SAB_PORT:-8085}
SUFFIX=$([ "$VERSION" = latest ] && echo "" || echo "-$VERSION")
NAME=soarr-sab-test$SUFFIX
DIR=${SAB_DIR:-$HOME/soarr-test/sabnzbd$SUFFIX}
HERE=$(cd "$(dirname "$0")" && pwd)

key() { grep "^api_key" "$DIR/config/sabnzbd.ini" 2>/dev/null | cut -d= -f2 | tr -d ' '; }
lan() { ip route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p'; }   # route lookup only, sends nothing
api() { curl -s -m 10 "http://127.0.0.1:$PORT/api?output=json&apikey=$(key)&$1"; }

info() {
    echo "SABnzbd $NAME: $(docker inspect -f '{{.State.Status}}' "$NAME" 2>/dev/null || echo missing)"
    echo "  In Soarr: type SABnzbd, address http://$(lan):$PORT, API key $(key)"
    echo "  Web interface: http://127.0.0.1:$PORT   Settings: $DIR"
}

fake_nntp() {
    cat > "$DIR/config/fake_nntp.py" <<'EOF'
import socketserver
class H(socketserver.StreamRequestHandler):
    def handle(self):
        self.wfile.write(b"200 fake news\r\n")
        for line in self.rfile:
            c = line.decode(errors="ignore").strip().upper()
            if c.startswith("QUIT"): self.wfile.write(b"205 bye\r\n"); return
            if c.startswith("AUTHINFO USER"): self.wfile.write(b"381 more\r\n")
            elif c.startswith("AUTHINFO PASS"): self.wfile.write(b"281 ok\r\n")
            elif c.startswith(("BODY", "ARTICLE", "STAT", "HEAD")): self.wfile.write(b"430 no such article\r\n")
            elif c.startswith("DATE"): self.wfile.write(b"111 20260101000000\r\n")
            else: self.wfile.write(b"200 ok\r\n")
class S(socketserver.ThreadingTCPServer): allow_reuse_address = True
S(("127.0.0.1", 1119), H).serve_forever()
EOF
    docker exec "$NAME" sh -c 'pgrep -f fake_nntp.py >/dev/null' 2>/dev/null || docker exec -d "$NAME" python3 /config/fake_nntp.py
}

start() {
    mkdir -p "$DIR/config" "$DIR/downloads"
    if docker inspect "$NAME" >/dev/null 2>&1; then
        docker start "$NAME" >/dev/null
    else
        docker run -d --name "$NAME" --restart no -e PUID="$(id -u)" -e PGID="$(id -g)" -p "$PORT:8080" \
            -v "$DIR/config:/config" -v "$DIR/downloads:/downloads" "lscr.io/linuxserver/sabnzbd:$VERSION" >/dev/null
    fi
    i=0
    until [ -n "$(key)" ] && api "mode=version" | grep -q version; do
        i=$((i + 1)); [ $i -gt 60 ] && { echo "SABnzbd did not come up; see: docker logs $NAME"; exit 1; }
        sleep 2
    done
    fake_nntp
    # First start: the fake news server, then a few paused test items (resume one: it fails into the history)
    if ! api "mode=get_config&section=servers" | grep -q '"fake"'; then
        api "mode=set_config&section=servers&keyword=fake&host=127.0.0.1&port=1119&connections=2&enable=1&ssl=0" >/dev/null
        api "mode=pause" >/dev/null
        for n in Test.Show.S01E01.1080p Test.Show.S01E02.1080p Test.Movie.2026.2160p; do
            curl -s -m 10 -F "name=@$HERE/data/sample.nzb;filename=$n.nzb" \
                "http://127.0.0.1:$PORT/api?output=json&apikey=$(key)&mode=addfile&cat=tv" >/dev/null
        done
    fi
    info
}

case "${1:-status}" in
    start) start ;;
    stop) docker stop "$NAME" >/dev/null && echo "Stopped $NAME (settings kept in $DIR)" ;;
    remove) docker rm -f "$NAME" >/dev/null && echo "Removed $NAME (settings kept in $DIR)" ;;
    status) info ;;
    *) echo "usage: $0 start|stop|status|remove"; exit 2 ;;
esac
