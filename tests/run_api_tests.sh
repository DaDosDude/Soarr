#!/bin/sh
# Runs ApiClient + Logic.js against tests/mock_server.py and checks results.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILD=$(mktemp -d)
trap 'kill $MOCK 2>/dev/null; rm -rf "$BUILD" "$HOME/.qttest/share/harbour-soarr-test" "$HOME/.qttest/config/harbour-soarr-test" "$HOME/.qttest/cache/harbour-soarr-test"' EXIT

cat > "$BUILD/main.cpp" <<'EOF'
#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QDebug>
#include <QCryptographicHash>
#include <QFile>
#include <QMessageAuthenticationCode>
#include <QSettings>
#include <QStandardPaths>
#include "apiclient.h"
#include "secretstore.h"
#include "mdnsresolver.h"
#include "servicemanager.h"
// Blob as written by builds keyed on sha256(machine-id + salt); inside
// Sailjail machine-id was unreadable, which gave sha256(salt).
static QString legacyBlob(const QString &plain)
{
    const QByteArray salt("harbour-soarr/secretstore/v1");
    const QByteArray k = QCryptographicHash::hash(salt, QCryptographicHash::Sha256);
    const QByteArray enc = QCryptographicHash::hash(k + "enc", QCryptographicHash::Sha256);
    const QByteArray mac = QCryptographicHash::hash(k + "mac", QCryptographicHash::Sha256);
    const QByteArray nonce(16, '\x07');
    QByteArray d = plain.toUtf8();
    QByteArray ks;
    for (quint32 c = 0; ks.size() < d.size(); ++c) {
        QByteArray b = enc + nonce;
        b.append(char(c >> 24)); b.append(char(c >> 16)); b.append(char(c >> 8)); b.append(char(c));
        ks += QCryptographicHash::hash(b, QCryptographicHash::Sha256);
    }
    for (int i = 0; i < d.size(); ++i) d[i] = char(d[i] ^ ks[i]);
    const QByteArray tag = QMessageAuthenticationCode::hash(nonce + d, mac, QCryptographicHash::Sha256);
    return QStringLiteral("v1:") + QString::fromLatin1((nonce + d + tag).toBase64());
}

int main(int argc, char **argv)
{
    QStandardPaths::setTestModeEnabled(true);
    QGuiApplication app(argc, argv);
    app.setOrganizationName(QStringLiteral("harbour-soarr-test"));
    app.setApplicationName(QStringLiteral("harbour-soarr-test"));
    {   // Addresses remembered from an earlier run (network.conf): 127.0.0.1 is on a local network (lo),
        // 127.0.0.9 refuses connections (the home address on another network), 10.255.255.1 is on none.
        QSettings ns(QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation) + QStringLiteral("/network.conf"),
                     QSettings::IniFormat);
        ns.clear();
        ns.setValue(QStringLiteral("mdns/remembered.local"), QStringLiteral("127.0.0.1"));
        ns.setValue(QStringLiteral("mdns/moved.local"), QStringLiteral("127.0.0.9"));
        ns.setValue(QStringLiteral("mdns/elsewhere.local"), QStringLiteral("10.255.255.1"));
        ns.sync();
    }
    const QString keyPath = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/secret.key");
    QFile::remove(keyPath);
    const QString s = QString::fromUtf8("p+ss w&rd \xc3\xa9");
    const QString e = SecretStore::encrypt(s);
    qDebug().noquote() << "RESULT secret-roundtrip" << (SecretStore::decrypt(e) == s ? "true" : "false");
    QFile kf(keyPath);
    qDebug().noquote() << "RESULT secret-keyfile" << (kf.exists() && kf.size() == 32
        && kf.permissions() == (QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ReadUser | QFileDevice::WriteUser) ? "true" : "false");
    bool legacy = false;
    const bool legacyOk = SecretStore::decrypt(legacyBlob(s), &legacy) == s && legacy;
    bool notLegacy = true;
    SecretStore::decrypt(e, &notLegacy);
    qDebug().noquote() << "RESULT secret-legacy" << (legacyOk && !notLegacy ? "true" : "false");
    qDebug().noquote() << "RESULT secret-tamper" << (SecretStore::decrypt(e.left(e.size() - 4) + "AAAA").isEmpty() ? "true" : "false");
    qDebug().noquote() << "RESULT mdns-blocking" << (MdnsResolver::resolveBlocking(QStringLiteral("mock.local"), 2000) == QLatin1String("127.0.0.1") ? "true" : "false");
    QQmlEngine engine;
    ApiClient api(&engine);
    engine.rootContext()->setContextProperty("Api", &api);
    ServiceManager services;
    engine.rootContext()->setContextProperty("Services", &services);
    QObject::connect(&engine, &QQmlEngine::quit, &app, &QGuiApplication::quit);
    QQmlComponent comp(&engine, QUrl::fromLocalFile(QStringLiteral(TEST_QML)));
    if (!comp.create()) { qDebug() << comp.errors(); return 1; }
    return app.exec();
}
EOF
cat > "$BUILD/rt.pro" <<EOF
TARGET = rt
QT += network qml quick
CONFIG += c++11
DEFINES += TEST_QML=\\\\\"$ROOT/tests/api_test.qml\\\\\"
INCLUDEPATH += $ROOT/src
SOURCES += $BUILD/main.cpp $ROOT/src/apiclient.cpp $ROOT/src/secretstore.cpp $ROOT/src/mdnsresolver.cpp $ROOT/src/servicemanager.cpp
HEADERS += $ROOT/src/apiclient.h $ROOT/src/mdnsresolver.h $ROOT/src/servicemanager.h
EOF
cd "$BUILD"
QMAKE=$(command -v qmake-qt5 || command -v qmake)
"$QMAKE" rt.pro >/dev/null && make -j"$(nproc)" >build.log 2>&1 || { grep -E "error" build.log; echo "FAIL build"; exit 1; }

echo "wlan0=192.168.1.4/24" > "$BUILD/net.txt"
export SOARR_NET_FAKE="$BUILD/net.txt"
python3 "$ROOT/tests/mock_server.py" >/dev/null 2>&1 &
MOCK=$!
sleep 1

# Qt built with journald logs there when stderr is not a tty: force stderr.
SOARR_TMDB_URL=http://127.0.0.1:8765/tmdb3 SOARR_LB_URL=http://127.0.0.1:8765/lb SOARR_OL_URL=http://127.0.0.1:8765/ol SOARR_OL_COVERS=http://127.0.0.1:8765/olc SOARR_MDNS_TARGET=127.0.0.1:5354 QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_TO_CONSOLE=1 QT_QPA_PLATFORM=minimal timeout 30 ./rt > out.txt 2>&1 || true
grep -E "RESULT|IMG" out.txt | sed 's/^qml: //'

# Expected outcome per test name (true = should succeed)
FAIL=0
for exp in "secret-roundtrip true" "secret-keyfile true" "secret-legacy true" "secret-tamper true" "sonarr ok true" "sonarr badkey false" \
           "sonarr summary true" "sab ok true" "sab bad false" "nzbget true" \
           "qbit relogin true" "qbit52 relogin true" "qbit52 badpw false" "qbit nouser false" "unreachable false" "mdns-blocking true" "mdns summary true" \
           "mdns qbit true" "mdns missing false" "mdns remembered true" "mdns moved true" "mdns elsewhere false" \
           "mdns outside-host true" "mdns outside-url true" "mdns outside-qbit true" "mdns outside-flow true" \
           "away ip-refused true" "away ip-silent true" "away dns true" "home ip true" \
           "arr library-sonarr true" "arr library-radarr true" "arr episodes true" "arr season-monitor true" \
           "arr episode-monitor true" "arr command true" "arr releases true" "arr grab true" "arr queue true" \
           "arr queue-radarr true" "arr wanted-sonarr true" "arr wanted-radarr true" "arr history true" \
           "arr add-sonarr true" "arr delete-radarr true" "arr lookup-encoding true" "arr sort-filter true" \
           "arr payload-v3 true" "arr poster true" "arr badge true" "arr release-filter true" "arr release-limit true" "arr recent-imports true" "arr calendar true" "discover tmdb true" "discover lookup true" "discover details true" "arr edit-payload true" "arr save-item true" "dl nzbget-logic true" "dl nzbget-rpc true" "dl nzbget-append true" "dl sab true" "web url true" "dl qbit-logic true" "dl qbit-upload true" "dl qbit-v4-names true" "format true" \
           "arr size-slider true" "music discover true" "logic edit server true" "logic default port true" "nzbget refused true" \
           "nzbget delete in post-processing true" "lidarr true" "whisparr v2 true" "whisparr v3 true" "chaptarr true" "books true" "other services true" "server info true" "prowlarr true" "bazarr true" "add by link true" "recently downloaded true" "web pages true" "logic server true" "network change true" "redirects true" "odd answers true"; do
    name=${exp% *}; want=${exp##* }
    got=$(grep -E "RESULT $name (true|false)" out.txt | head -1 | sed -E "s/.*RESULT $name (true|false).*/\1/")
    if [ "$got" = "$want" ]; then echo "PASS $name"; else echo "FAIL $name (want $want, got ${got:-nothing})"; FAIL=1; fi
done
grep -q "IMG http://h/sonarr/MediaCover/1/poster.jpg?lastWrite=1&apikey=k" out.txt && echo "PASS imageUrl" || { echo "FAIL imageUrl"; FAIL=1; }
# Any QML warning or JS error in a callback fails the run.
if grep -E "TypeError|ReferenceError|callback error|\.qml:[0-9]+" out.txt; then echo "FAIL qml-warnings"; FAIL=1; else echo "PASS qml-warnings"; fi
grep -q "RESULT mdns summary true 7 in queue" out.txt && echo "PASS mdns-host-header" || { echo "FAIL mdns-host-header"; FAIL=1; }
grep -q "RESULT qbit nouser false.*needs a username" out.txt && echo "PASS qbit-nouser-message" || { echo "FAIL qbit-nouser-message"; FAIL=1; }
grep -q "RESULT mdns missing false nope.local not found on the local network" out.txt && echo "PASS mdns-error" || { echo "FAIL mdns-error"; FAIL=1; }
exit $FAIL
