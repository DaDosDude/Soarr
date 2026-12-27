#!/bin/sh
# Loads every page on the desktop with stub Silica modules against the mock
# server and runs tests/page_steps.js. Fails on any QML warning or EXPECT FAILED.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILD=$(mktemp -d)
trap 'kill $MOCK 2>/dev/null; rm -rf "$BUILD" "$HOME/.qttest/share/harbour-soarr-pagetest" "$HOME/.qttest/config/harbour-soarr-pagetest" "$HOME/.qttest/cache/harbour-soarr-pagetest"' EXIT

cat > "$BUILD/ph.pro" <<EOF
TARGET = ph
QT += network qml quick
CONFIG += c++11
INCLUDEPATH += $ROOT/src
DEFINES += STUB_DIR=\\\\\"$ROOT/tests/qmlstub\\\\\" QML_DIR=\\\\\"$ROOT/qml\\\\\" SCRIPT_FILE=\\\\\"$ROOT/tests/page_steps.js\\\\\"
SOURCES += $ROOT/tests/page_harness.cpp $ROOT/src/apiclient.cpp $ROOT/src/servicemanager.cpp \\
           $ROOT/src/secretstore.cpp $ROOT/src/mdnsresolver.cpp $ROOT/src/networkfactory.cpp $ROOT/src/linkhandler.cpp \\
           $ROOT/src/logbuffer.cpp
HEADERS += $ROOT/src/logbuffer.h $ROOT/src/apiclient.h $ROOT/src/servicemanager.h $ROOT/src/mdnsresolver.h $ROOT/src/networkfactory.h $ROOT/src/linkhandler.h
EOF
cd "$BUILD"
QMAKE=$(command -v qmake-qt5 || command -v qmake)
"$QMAKE" ph.pro >/dev/null && make -j"$(nproc)" >build.log 2>&1 || { grep -E "error" build.log; echo "FAIL build"; exit 1; }

# Static check (desktop Qt 5.15 can't reproduce it): a ListItem remorse callback runs after its
# ContextMenu is destroyed; on the device's Qt 5.6 ids/roles from that context are then undefined.
# Callbacks must use locals captured at click time (see KNOWN-PITFALLS).
BAD=$(grep -rnE "remorse(Action|Delete)\(.*function\(\) *\{[^}]*\b(page|row|modelData|model|rid|index)\b" "$ROOT/qml" || true)
if [ -n "$BAD" ]; then echo "$BAD"; echo "FAIL pages: remorse callback uses menu-context names; capture locals first"; exit 1; fi

# STEPS=<file> runs other steps (e.g. tests/page_steps_readonly.js against real servers).
case "${STEPS:-}" in /*) ;; ?*) STEPS="$ROOT/$STEPS"; export STEPS ;; esac
python3 "$ROOT/tests/mock_server.py" >/dev/null 2>&1 &
MOCK=$!
sleep 1

# Qt built with journald logs there when stderr is not a tty: force stderr.
[ -n "${KEEP_LOG:-}" ] && trap 'cp "$BUILD/out.txt" "$KEEP_LOG" 2>/dev/null; kill $MOCK 2>/dev/null; rm -rf "$BUILD"' EXIT
if SOARR_WOL_TARGET=127.0.0.1 SOARR_WOL_PORT=40010 SOARR_BACKUP_DIR="$BUILD/downloads" SOARR_TMDB_URL=http://127.0.0.1:8765/tmdb3 SOARR_LB_URL=http://127.0.0.1:8765/lb SOARR_OL_URL=http://127.0.0.1:8765/ol SOARR_OL_COVERS=http://127.0.0.1:8765/olc SOARR_CV_URL=http://127.0.0.1:8765/cv SOARR_AL_URL=http://127.0.0.1:8765/al QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_TO_CONSOLE=1 QT_QPA_PLATFORM=offscreen timeout ${PAGE_TIMEOUT:-500} ./ph > out.txt 2>&1; then
    grep -E "^(>>>|\[.\] (ok:|LOG ))" out.txt | sed "s/^\[.\] /   /"
    echo "PASS pages"
else
    cat out.txt | grep -vE "^\[0\] (ok:|NOTIFY)" | tail -60
    echo "FAIL pages"
    exit 1
fi
