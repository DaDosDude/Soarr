#include "mdnsresolver.h"

#include <QDateTime>
#include <QDebug>
#include <QElapsedTimer>
#include <QFile>
#include <QHostAddress>
#include <QMultiMap>
#include <QMutex>
#include <QMutexLocker>
#include <QNetworkInterface>
#include <QNetworkReply>
#include <QPair>
#include <QSettings>
#include <QStandardPaths>
#include <QSslCertificate>
#include <QStringList>
#include <QTimer>
#include <QUdpSocket>
#include <QUrl>

const QNetworkRequest::Attribute MdnsResolver::OriginalHostAttribute =
    static_cast<QNetworkRequest::Attribute>(QNetworkRequest::User + 51);

namespace {
const int kResendMs = 1000;

const qint64 kMissingMs = 30000;       // after a failed lookup, go straight to the outside address this long

QMutex g_cacheMutex;                   // guards everything below (the image loader runs in another thread)
QHash<QString, QPair<QString, qint64> > g_cache;   // host -> (ip, expiry ms)
QHash<QString, qint64> g_missing;      // host -> when nothing answered (ms)
QHash<QString, QString> g_remembered;  // host -> last address found, kept across restarts
bool g_rememberedLoaded = false;

QString rememberedPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation) + QStringLiteral("/network.conf");
}

// Caller holds g_cacheMutex.
void loadRemembered()
{
    if (g_rememberedLoaded)
        return;
    g_rememberedLoaded = true;
    QSettings s(rememberedPath(), QSettings::IniFormat);
    s.beginGroup(QStringLiteral("mdns"));
    for (const QString &k : s.childKeys())
        g_remembered.insert(k.toLower(), s.value(k).toString());
}

// Caller holds g_cacheMutex.
void saveRemembered(const QString &host, const QString &ip)
{
    if (g_remembered.value(host) == ip)
        return;
    if (ip.isEmpty())
        g_remembered.remove(host);
    else
        g_remembered.insert(host, ip);
    QSettings s(rememberedPath(), QSettings::IniFormat);
    s.beginGroup(QStringLiteral("mdns"));
    if (ip.isEmpty())
        s.remove(host);
    else
        s.setValue(host, ip);
}

}

namespace {
QMutex g_netMutex;
QString g_netPrint;
bool g_netKnown = false;
int g_netGen = 0;
QElapsedTimer g_netClock;              // monotonic: a clock set back must not stop the checks

// The phone's networks as text: interface name, address and prefix of each one that is up
QString networkPrint()
{
    const QString fake = QString::fromLocal8Bit(qgetenv("SOARR_NET_FAKE"));   // tests: a file stands for them
    if (!fake.isEmpty()) {
        QFile f(fake);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
    }
    QStringList parts;
    for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
        const QNetworkInterface::InterfaceFlags f = iface.flags();
        if (!(f & QNetworkInterface::IsUp) || !(f & QNetworkInterface::IsRunning) || (f & QNetworkInterface::IsLoopBack))
            continue;
        // IPv4 only: IPv6 privacy addresses rotate on their own (not a network change); mDNS and the
        // home check are IPv4 anyway
        for (const QNetworkAddressEntry &e : iface.addressEntries())
            if (e.ip().protocol() == QAbstractSocket::IPv4Protocol && !e.ip().isLoopback())
                parts << iface.name() + QLatin1Char('=') + e.ip().toString() + QLatin1Char('/')
                         + QString::number(e.prefixLength());
    }
    parts.sort();
    return parts.join(QLatin1Char(' '));
}
}

// The generation as last seen, without looking again (to tell whether a lookup's answer is from an older network)
static int seenGeneration()
{
    QMutexLocker lock(&g_netMutex);
    return g_netGen;
}

int MdnsResolver::networkGeneration()
{
    QMutexLocker lock(&g_netMutex);
    if (g_netClock.isValid() && g_netClock.elapsed() < 1000)
        return g_netGen;
    g_netClock.start();
    const QString print = networkPrint();
    if (g_netKnown && print == g_netPrint)
        return g_netGen;
    const bool first = !g_netKnown;
    g_netKnown = true;
    g_netPrint = print;
    if (first)
        return g_netGen;
    ++g_netGen;
    qWarning() << "Soarr: network changed:" << print;
    QMutexLocker cacheLock(&g_cacheMutex);
    g_cache.clear();
    g_missing.clear();
    return g_netGen;
}

// True if a network the phone is on right now contains ip (Wi-Fi at home: 192.168.1.4/24 contains
// 192.168.1.250). Point-to-point links (/32, e.g. WireGuard) never match.
bool MdnsResolver::onLocalNetwork(const QString &ip)
{
    const QHostAddress a(ip);
    for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
        const QNetworkInterface::InterfaceFlags f = iface.flags();
        if (!(f & QNetworkInterface::IsUp) || !(f & QNetworkInterface::IsRunning))
            continue;
        for (const QNetworkAddressEntry &e : iface.addressEntries())
            if (e.ip().protocol() == QAbstractSocket::IPv4Protocol && e.prefixLength() > 0
                    && e.prefixLength() < 32 && a.isInSubnet(e.ip(), e.prefixLength()))
                return true;
    }
    return false;
}

namespace {

void target(QHostAddress *addr, quint16 *port)
{
    *addr = QHostAddress(QStringLiteral("224.0.0.251"));
    *port = 5353;
    const QString env = QString::fromLocal8Bit(qgetenv("SOARR_MDNS_TARGET"));
    const int colon = env.lastIndexOf(QLatin1Char(':'));
    if (colon > 0) {
        *addr = QHostAddress(env.left(colon));
        *port = quint16(env.mid(colon + 1).toUInt());
    }
}

// Sends the query on every interface that is up and can multicast, not just along the default route: with
// a VPN up (WireGuard: default route on wg0, which can't multicast) a plain send goes into the tunnel and
// nobody answers, while the Wi-Fi is still on the home network. Replies (QU bit) come back unicast.
void sendQueryOn(QUdpSocket &sock, const QByteArray &query)
{
    QHostAddress addr;
    quint16 port;
    target(&addr, &port);
    int sent = 0;
    if (addr.isMulticast()) {
        for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
            const QNetworkInterface::InterfaceFlags f = iface.flags();
            if (!(f & QNetworkInterface::IsUp) || !(f & QNetworkInterface::IsRunning)
                    || !(f & QNetworkInterface::CanMulticast) || (f & QNetworkInterface::IsLoopBack))
                continue;
            bool ipv4 = false;
            for (const QNetworkAddressEntry &e : iface.addressEntries())
                ipv4 = ipv4 || e.ip().protocol() == QAbstractSocket::IPv4Protocol;
            if (!ipv4)
                continue;
            sock.setMulticastInterface(iface);
            if (sock.writeDatagram(query, addr, port) > 0)
                ++sent;
        }
    }
    if (sent == 0) {                    // test target (unicast), or no usable interface listed
        sock.setMulticastInterface(QNetworkInterface());
        sock.writeDatagram(query, addr, port);
    }
}

QByteArray buildQuery(const QString &host, quint16 id)
{
    QByteArray q;
    q.append(char(id >> 8)).append(char(id & 0xff));
    // flags 0, QDCOUNT 1, ANCOUNT/NSCOUNT/ARCOUNT 0
    q.append(QByteArray("\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00", 10));
    for (const QString &label : host.split(QLatin1Char('.'), QString::SkipEmptyParts)) {
        const QByteArray l = label.toUtf8();
        q.append(char(qMin(l.size(), 63))).append(l.left(63));
    }
    q.append('\0');
    q.append('\0').append(char(1));                          // QTYPE A
    q.append(char(0x80)).append(char(1));                    // QU bit + class IN
    return q;
}

quint16 u16(const QByteArray &d, int at)
{
    return quint16((quint8(d.at(at)) << 8) | quint8(d.at(at + 1)));
}

// Reads a (possibly compressed) name at *pos; advances *pos past it.
bool readName(const QByteArray &d, int *pos, QString *out)
{
    QStringList labels;
    int p = *pos;
    int end = -1;
    for (int jumps = 0; jumps < 32; ) {
        if (p >= d.size())
            return false;
        const quint8 len = quint8(d.at(p));
        if (len == 0) {
            if (end < 0)
                end = p + 1;
            *pos = end;
            *out = labels.join(QLatin1Char('.'));
            return true;
        }
        if ((len & 0xc0) == 0xc0) {
            if (p + 1 >= d.size())
                return false;
            if (end < 0)
                end = p + 2;
            p = ((len & 0x3f) << 8) | quint8(d.at(p + 1));
            ++jumps;
            continue;
        }
        if (p + 1 + len > d.size())
            return false;
        labels << QString::fromUtf8(d.mid(p + 1, len));
        p += 1 + len;
    }
    return false;
}

// First A record for host in any section; ttl in seconds.
QString parseAnswer(const QByteArray &d, const QString &host, quint32 *ttl)
{
    if (d.size() < 12 || !(quint8(d.at(2)) & 0x80))         // must be a response
        return QString();
    const int qd = u16(d, 4);
    const int rr = u16(d, 6) + u16(d, 8) + u16(d, 10);
    int pos = 12;
    QString name;
    for (int i = 0; i < qd; ++i) {
        if (!readName(d, &pos, &name))
            return QString();
        pos += 4;
    }
    for (int i = 0; i < rr; ++i) {
        if (!readName(d, &pos, &name) || pos + 10 > d.size())
            return QString();
        const quint16 type = u16(d, pos);
        const quint16 cls = u16(d, pos + 2) & 0x7fff;
        const quint32 t = (quint32(u16(d, pos + 4)) << 16) | u16(d, pos + 6);
        const int len = u16(d, pos + 8);
        pos += 10;
        if (pos + len > d.size())
            return QString();
        if (type == 1 && cls == 1 && len == 4 && name.compare(host, Qt::CaseInsensitive) == 0) {
            *ttl = t;
            return QStringLiteral("%1.%2.%3.%4").arg(quint8(d.at(pos))).arg(quint8(d.at(pos + 1)))
                    .arg(quint8(d.at(pos + 2))).arg(quint8(d.at(pos + 3)));
        }
        pos += len;
    }
    return QString();
}

void store(const QString &host, const QString &ip, quint32 ttl)
{
    const qint64 secs = qBound<qint64>(10, ttl, 300);
    QMutexLocker lock(&g_cacheMutex);
    g_cache.insert(host.toLower(), qMakePair(ip, QDateTime::currentMSecsSinceEpoch() + secs * 1000));
    g_missing.remove(host.toLower());
    loadRemembered();
    saveRemembered(host.toLower(), ip);
}

quint16 newId()
{
    return quint16(qrand() & 0xffff);
}

bool matchesName(const QString &pattern, const QString &host)
{
    if (pattern.compare(host, Qt::CaseInsensitive) == 0)
        return true;
    if (pattern.startsWith(QLatin1String("*."))) {
        const int dot = host.indexOf(QLatin1Char('.'));
        return dot > 0 && host.mid(dot + 1).compare(pattern.mid(2), Qt::CaseInsensitive) == 0;
    }
    return false;
}

bool certValidFor(const QSslCertificate &cert, const QString &host)
{
    if (cert.isNull())
        return false;
    const QMultiMap<QSsl::AlternativeNameEntryType, QString> alt = cert.subjectAlternativeNames();
    const QList<QString> dns = alt.values(QSsl::DnsEntry);
    for (const QString &n : dns)
        if (matchesName(n, host))
            return true;
    if (dns.isEmpty())
        for (const QString &cn : cert.subjectInfo(QSslCertificate::CommonName))
            if (matchesName(cn, host))
                return true;
    return false;
}
}

struct MdnsResolver::Pending {
    QString host;
    QList<std::function<void(QString)> > waiters;
    QUdpSocket *socket = nullptr;
    QTimer *resend = nullptr;
    QElapsedTimer age;
    int timeoutMs = 3000;
    quint16 id = 0;
    int gen = 0;                        // the network it was asked on: an answer from an older one isn't kept
};

MdnsResolver::MdnsResolver(QObject *parent)
    : QObject(parent)
{
}

MdnsResolver::~MdnsResolver()
{
    qDeleteAll(m_pending);
}

bool MdnsResolver::isMdnsHost(const QString &host)
{
    return host.endsWith(QLatin1String(".local"), Qt::CaseInsensitive);
}

QString MdnsResolver::cached(const QString &hostIn)
{
    const QString host = hostIn.toLower();
    QMutexLocker lock(&g_cacheMutex);
    const auto it = g_cache.constFind(host);
    if (it != g_cache.constEnd() && it.value().second >= QDateTime::currentMSecsSinceEpoch())
        return it.value().first;
    // Fast path at start-up: the address found last time, if the phone is on that network now
    loadRemembered();
    const QString ip = g_remembered.value(host);
    if (ip.isEmpty() || g_missing.contains(host) || !MdnsResolver::onLocalNetwork(ip))
        return QString();
    g_cache.insert(host, qMakePair(ip, QDateTime::currentMSecsSinceEpoch() + 60000));
    return ip;
}

bool MdnsResolver::missingRecently(const QString &host, int withinMs)
{
    QMutexLocker lock(&g_cacheMutex);
    const auto it = g_missing.constFind(host.toLower());
    return it != g_missing.constEnd()
            && QDateTime::currentMSecsSinceEpoch() - it.value() < (withinMs > 0 ? withinMs : kMissingMs);
}

void MdnsResolver::markMissing(const QString &host)
{
    QMutexLocker lock(&g_cacheMutex);
    g_missing.insert(host.toLower(), QDateTime::currentMSecsSinceEpoch());
    g_cache.remove(host.toLower());
}

void MdnsResolver::forget(const QString &host)
{
    QMutexLocker lock(&g_cacheMutex);
    g_cache.remove(host.toLower());
    loadRemembered();
    saveRemembered(host.toLower(), QString());
}

QString MdnsResolver::resolveBlocking(const QString &host, int timeoutMs)
{
    const QString hit = cached(host);
    if (!hit.isEmpty())
        return hit;
    if (missingRecently(host))
        return QString();
    QUdpSocket sock;
    if (!sock.bind(QHostAddress(QHostAddress::AnyIPv4), 0))
        return QString();
    const quint16 id = newId();
    const QByteArray query = buildQuery(host, id);
    const int gen = networkGeneration();
    QElapsedTimer t;
    t.start();
    qint64 nextSend = 0;
    while (t.elapsed() < timeoutMs) {
        if (t.elapsed() >= nextSend) {
            sendQueryOn(sock, query);
            nextSend += kResendMs;
        }
        const int wait = int(qMin<qint64>(nextSend, timeoutMs) - t.elapsed());
        if (!sock.waitForReadyRead(qMax(1, wait)))
            continue;
        while (sock.hasPendingDatagrams()) {
            QByteArray d;
            d.resize(int(sock.pendingDatagramSize()));
            sock.readDatagram(d.data(), d.size());
            quint32 ttl = 0;
            const QString ip = parseAnswer(d, host, &ttl);
            if (!ip.isEmpty()) {
                if (gen == seenGeneration())        // else learned on a network the phone has left
                    store(host, ip, ttl);
                return ip;
            }
        }
    }
    if (gen == seenGeneration())
        markMissing(host);
    return QString();
}

void MdnsResolver::resolve(const QString &hostIn, std::function<void(QString)> done, int timeoutMs)
{
    const QString host = hostIn.toLower();
    const QString hit = cached(host);
    if (!hit.isEmpty()) {
        done(hit);
        return;
    }
    // One query per name and network: a query still running from before a network change isn't joined (its
    // "nothing answered" would decide for the new network)
    const int gen = networkGeneration();
    const QString key = host + QLatin1Char('#') + QString::number(gen);
    if (Pending *p = m_pending.value(key)) {
        p->waiters << done;
        return;
    }
    Pending *p = new Pending;
    p->host = host;
    p->waiters << done;
    p->timeoutMs = timeoutMs;
    p->id = newId();
    p->gen = gen;
    p->socket = new QUdpSocket(this);
    p->resend = new QTimer(this);
    p->resend->setInterval(kResendMs);
    p->age.start();
    m_pending.insert(key, p);

    if (!p->socket->bind(QHostAddress(QHostAddress::AnyIPv4), 0)) {
        finish(key, QString());
        return;
    }
    connect(p->socket, &QUdpSocket::readyRead, this, [this, host, key]() {
        Pending *p = m_pending.value(key);
        if (!p)
            return;
        while (p->socket->hasPendingDatagrams()) {
            QByteArray d;
            d.resize(int(p->socket->pendingDatagramSize()));
            p->socket->readDatagram(d.data(), d.size());
            quint32 ttl = 0;
            const QString ip = parseAnswer(d, host, &ttl);
            if (!ip.isEmpty()) {
                if (p->gen == seenGeneration())
                    store(host, ip, ttl);
                finish(key, ip);
                return;
            }
        }
    });
    connect(p->resend, &QTimer::timeout, this, [this, host, key]() {
        Pending *p = m_pending.value(key);
        if (!p)
            return;
        if (p->age.elapsed() >= p->timeoutMs)
            finish(key, QString());
        else
            sendQuery(p);
    });
    sendQuery(p);
    p->resend->start();
}

void MdnsResolver::sendQuery(Pending *p)
{
    sendQueryOn(*p->socket, buildQuery(p->host, p->id));
}

void MdnsResolver::finish(const QString &key, const QString &ip)
{
    Pending *p = m_pending.take(key);
    if (!p)
        return;
    const QString host = p->host;
    if (ip.isEmpty() && p->gen == seenGeneration())
        markMissing(host);
    p->resend->stop();
    p->socket->deleteLater();
    p->resend->deleteLater();
    const QList<std::function<void(QString)> > waiters = p->waiters;
    delete p;
    for (const auto &w : waiters)
        w(ip);
}

bool MdnsResolver::rewrite(QNetworkRequest &req)
{
    QUrl url = req.url();
    const QString host = url.host();
    if (!isMdnsHost(host))
        return true;
    const QString ip = cached(host);
    if (ip.isEmpty())
        return false;
    const int port = url.port(-1);
    req.setRawHeader("Host", (port > 0 ? host + QLatin1Char(':') + QString::number(port) : host).toUtf8());
    req.setAttribute(OriginalHostAttribute, host);
    url.setHost(ip);
    req.setUrl(url);
    return true;
}

QString MdnsResolver::originalHost(const QNetworkReply *reply)
{
    const QString orig = reply->request().attribute(OriginalHostAttribute).toString();
    return orig.isEmpty() ? reply->url().host() : orig;
}

bool MdnsResolver::onlyRewriteMismatch(const QNetworkReply *reply, const QList<QSslError> &errors)
{
    const QString orig = reply->request().attribute(OriginalHostAttribute).toString();
    if (orig.isEmpty() || errors.isEmpty())
        return false;
    for (const QSslError &e : errors)
        if (e.error() != QSslError::HostNameMismatch || !certValidFor(e.certificate(), orig))
            return false;
    return true;
}
