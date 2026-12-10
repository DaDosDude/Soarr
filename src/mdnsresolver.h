#ifndef MDNSRESOLVER_H
#define MDNSRESOLVER_H

#include <QHash>
#include <QList>
#include <QNetworkRequest>
#include <QObject>
#include <QSslError>
#include <QString>
#include <functional>

class QNetworkReply;
class QTimer;
class QUdpSocket;

// Resolves *.local host names with a one-shot multicast DNS query
// (RFC 6762 §5.1/§6.7: sent from an ephemeral port to 224.0.0.251:5353,
// answered by unicast). Sailfish OS has no nss-mdns/avahi, so neither Qt nor
// the system resolver can find "nas.local" (see docs/KNOWN-PITFALLS.md).
// Only IPv4 (A records). Nothing leaves the local network.
//
// Requests to a .local host are rewritten to the IP with the original Host
// header; for HTTPS a hostname mismatch is accepted only if the certificate
// is valid for the original .local name (SNI carries the IP: Qt 5.6 can't
// override it).
//
// SOARR_MDNS_TARGET=ip:port overrides the query target (tests only).
class MdnsResolver : public QObject
{
    Q_OBJECT
public:
    explicit MdnsResolver(QObject *parent = nullptr);
    ~MdnsResolver();

    static bool isMdnsHost(const QString &host);
    // A network the phone is on now contains ip (point-to-point /32 links, e.g. a VPN, don't count).
    static bool onLocalNetwork(const QString &ip);
    // Thread-safe cache lookup; empty if unknown or expired. Also the start-up fast path: the address
    // found last time (kept in network.conf) when one of the phone's networks contains it.
    static QString cached(const QString &host);
    // Nothing answered for this name in the last withinMs (default 30 s): away from home.
    static bool missingRecently(const QString &host, int withinMs = 0);
    static void markMissing(const QString &host);
    // Drop the cached and remembered address (it didn't connect).
    static void forget(const QString &host);
    // Blocks the calling thread: only for non-GUI threads (image loader NAM).
    static QString resolveBlocking(const QString &host, int timeoutMs = 2000);

    // Async, in this object's thread. done("") when nothing answered (then missingRecently()).
    void resolve(const QString &host, std::function<void(QString)> done, int timeoutMs = 2000);

    // If the request's host is a .local name with a cached address: point it at
    // the IP, keep the name in the Host header, return true. Returns true
    // unchanged for other hosts; false if the .local name isn't resolved yet.
    static bool rewrite(QNetworkRequest &req);
    // Host the request was made for (the .local name after rewrite()).
    static QString originalHost(const QNetworkReply *reply);
    // True if every error is a hostname mismatch on a certificate that is
    // valid for the original .local name of a rewritten request.
    static bool onlyRewriteMismatch(const QNetworkReply *reply, const QList<QSslError> &errors);

    static const QNetworkRequest::Attribute OriginalHostAttribute;

    // Thread-safe. A number that goes up each time the phone's networks change (Wi-Fi ↔ mobile data, a VPN
    // coming or going: the set of interface addresses differs). Looked at again at most once a second. A change
    // also clears the looked-up and "nothing answered" names, which belonged to the old network.
    static int networkGeneration();

private:
    struct Pending;
    void sendQuery(Pending *p);
    void finish(const QString &host, const QString &ip);

    QHash<QString, Pending *> m_pending;
};

#endif
