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
#include <QTemporaryDir>
#include <QUdpSocket>
#include <QElapsedTimer>
#include <QJSValue>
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
    {   // Backups: PBKDF2-HMAC-SHA256 against RFC 7914's vectors; sealed with a password, opened only with it
        const bool v1 = SecretStore::pbkdf2("password", "salt", 1, 32).toHex()
                == "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b";
        const bool v2 = SecretStore::pbkdf2("password", "salt", 2, 32).toHex()
                == "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43";
        const QByteArray sealed = SecretStore::sealWithPassword("{\"services\":[]}", QStringLiteral("p\u00e4ss"), 2000);
        QByteArray back, none;
        const bool open = SecretStore::openWithPassword(sealed, QStringLiteral("p\u00e4ss"), &back) && back == "{\"services\":[]}";
        const bool wrong = !SecretStore::openWithPassword(sealed, QStringLiteral("pass"), &none);
        QByteArray bad = sealed; bad[bad.size() / 2] = char(bad[bad.size() / 2] ^ 1);
        const bool tampered = !SecretStore::openWithPassword(bad, QStringLiteral("p\u00e4ss"), &none);
        qDebug().noquote() << "RESULT secret-backup" << (v1 && v2 && open && wrong && tampered && !sealed.contains("services") ? "true" : "false")
                           << v1 << v2 << open << wrong << tampered;
    }
    qDebug().noquote() << "RESULT mdns-blocking" << (MdnsResolver::resolveBlocking(QStringLiteral("mock.local"), 2000) == QLatin1String("127.0.0.1") ? "true" : "false");
    {   // Backups across versions: a setting the backup doesn't have gets its default; one this version doesn't
        // know is kept; a service without the newer fields gets their defaults; a newer format version still opens
        QTemporaryDir tmp;
        auto sealed = [&](const QByteArray &json, const QString &name) {
            const QString path = tmp.path() + QLatin1Char('/') + name;
            QFile f(path);
            f.open(QIODevice::WriteOnly);
            f.write(SecretStore::sealWithPassword(json, QStringLiteral("pw"), 2000));
            return path;
        };
        auto waitFor = [&](ServiceManager &sm, const QString &id) {
            QElapsedTimer t; t.start();
            while (t.elapsed() < 10000 && !(sm.services().size() == 1
                                            && sm.services().at(0).toMap().value("id").toString() == id))
                QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        };
        ServiceManager sm;
        sm.setSetting("webUiIn", "app");                    // changed before restoring: back to the default
        sm.restoreBackup(sealed("{\"format\":\"soarr-backup\",\"version\":1,\"services\":[{\"id\":\"o1\",\"type\":\"sonarr\","
                                "\"name\":\"Old\",\"url\":\"http://old:8989\",\"apiKey\":\"k\"}],\"prefs\":{\"startPage\":\"calendar\"}}",
                                "old.soarr"), "pw", QJSValue());
        waitFor(sm, "o1");
        const QVariantMap o = sm.services().value(0).toMap();
        const bool oldOk = o.value("id").toString() == "o1" && o.value("apiKey").toString() == "k"
                && !o.value("hidden").toBool() && o.value("webUi").toString().isEmpty()
                && o.value("openIn").toString() == "browser" && !o.value("keepLogins").toBool()
                && sm.setting("webUiIn", "browser").toString() == "browser" && sm.startPage() == "calendar";
        sm.restoreBackup(sealed("{\"format\":\"soarr-backup\",\"version\":99,\"services\":[{\"id\":\"n1\",\"type\":\"radarr\","
                                "\"name\":\"New\",\"url\":\"http://new:7878\",\"apiKey\":\"k\",\"futureField\":true}],"
                                "\"prefs\":{\"futureSetting\":\"x\"},\"futureTop\":1}", "new.soarr"), "pw", QJSValue());
        waitFor(sm, "n1");
        const bool newOk = sm.services().value(0).toMap().value("id").toString() == "n1"
                && sm.setting("futureSetting").toString() == "x" && sm.startPage() == "dashboard";
        qDebug().noquote() << "RESULT backup-versions" << (oldOk && newOk ? "true" : "false") << oldOk << newOk;
        // Leave nothing behind for the tests below (same settings file): an empty backup clears it all
        sm.restoreBackup(sealed("{\"format\":\"soarr-backup\",\"version\":1,\"services\":[],\"prefs\":{}}", "empty.soarr"),
                         "pw", QJSValue());
        QElapsedTimer t; t.start();
        while (t.elapsed() < 10000 && !sm.services().isEmpty())
            QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    }
    {   // Wake-on-LAN: the magic packet (6 × 0xff, then the MAC 16 times), broadcast; caught here on a test port
        qputenv("SOARR_WOL_PORT", "40009");
        qputenv("SOARR_WOL_TARGET", "127.0.0.1");       // a desktop firewall may drop broadcasts
        QUdpSocket rx;
        const bool bound = rx.bind(QHostAddress::AnyIPv4, 40009, QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint);
        QQmlEngine e2;
        ApiClient w(&e2);
        const bool bad = !w.wakeOnLan("nope") && !w.isMac("aa:bb:cc") && w.isMac("AA-bb-cc-dd-ee-0F");
        const bool sent = w.wakeOnLan("aa:bb:cc:dd:ee:0f");
        QByteArray got;
        QElapsedTimer t; t.start();
        while (bound && got.isEmpty() && t.elapsed() < 3000) {
            QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
            if (rx.hasPendingDatagrams()) { got.resize(int(rx.pendingDatagramSize())); rx.readDatagram(got.data(), got.size()); }
        }
        QByteArray want(6, char(0xff));
        for (int i = 0; i < 16; ++i) want += QByteArray::fromHex("aabbccddee0f");
        qDebug().noquote() << "RESULT wake-on-lan" << (bad && sent && got == want ? "true" : "false") << bad << sent << bound << got.size();
    }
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
SOARR_TMDB_URL=http://127.0.0.1:8765/tmdb3 SOARR_LB_URL=http://127.0.0.1:8765/lb SOARR_OL_URL=http://127.0.0.1:8765/ol SOARR_OL_COVERS=http://127.0.0.1:8765/olc SOARR_CV_URL=http://127.0.0.1:8765/cv SOARR_AL_URL=http://127.0.0.1:8765/al SOARR_MDNS_TARGET=127.0.0.1:5354 QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_TO_CONSOLE=1 QT_QPA_PLATFORM=minimal timeout 60 ./rt > out.txt 2>&1 || true
grep -E "RESULT|IMG" out.txt | sed 's/^qml: //'

# Expected outcome per test name (true = should succeed)
FAIL=0
for exp in "secret-roundtrip true" "secret-keyfile true" "secret-legacy true" "secret-tamper true" "secret-backup true" "backup-versions true" "wake-on-lan true" "sonarr ok true" "sonarr badkey false" \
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
           "arr size-slider true" "music discover true" "pause all true" "logic edit server true" "logic default port true" "nzbget refused true" \
           "nzbget delete in post-processing true" "lidarr true" "whisparr v2 true" "whisparr v3 true" "chaptarr true" "books true" "other services true" "server info true" "prowlarr true" "bazarr true" "add by link true" "recently downloaded true" "web pages true" "transmission true" "deluge true" "rtorrent true" "seerr true" "tautulli true" "jackett true" "newznab true" "search indexers true" "indexer categories true" "search one indexer true" "tracearr true" "mylar3 true" "comicvine true" "tankarr true" "anilist true" "proxmox true" "unraid true" "away hint true" "since you last looked true" "manual import true" "manual import music books true" "blocklist true" "download details true" "several at once true" "several at once chaptarr true" "unreachable errors true" "no key in errors true" "logic server true" "network change true" "redirects true" "odd answers true"; do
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
