#!/bin/sh
# Compiles all C++ in src/ against desktop Qt5 with a stub sailfishapp.h.
# Catches syntax/API errors; does not verify Qt 5.6 compatibility (see docs/DEVELOPMENT.md).
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD"' EXIT
cat > "$BUILD/check.pro" <<EOF
TARGET = soarr-check
QT += network qml quick dbus
CONFIG += c++11 warn_on
INCLUDEPATH += $ROOT/tests/stub $ROOT/src
SOURCES += $(ls "$ROOT"/src/*.cpp | tr '\n' ' ')
HEADERS += $(ls "$ROOT"/src/*.h | tr '\n' ' ')
EOF
cd "$BUILD"
QMAKE=$(command -v qmake-qt5 || command -v qmake)
"$QMAKE" check.pro >/dev/null
make -j"$(nproc)" 2>&1 | grep -E "error|warning" | grep -v -E "swapItemsAt|QString::split|qrand|QAbstractSocket::error|errorOccurred|void error\(QAbstractSocket" || true
test -x soarr-check && echo "COMPILE OK"
