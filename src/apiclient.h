#ifndef APICLIENT_H
#define APICLIENT_H

#include <QElapsedTimer>
#include <QHash>
#include <QJSValue>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QVariantMap>
#include <functional>

#include "mdnsresolver.h"

class QQmlEngine;
class QNetworkReply;

// Single entry point for all service APIs. Handles auth per service type:
//  sonarr/radarr/lidarr/prowlarr/bazarr : X-Api-Key header
//  sabnzbd                       : apikey query param (path = query string)
//  nzbget                        : JSON-RPC, body {method, params}, basic auth
//  qbittorrent                   : cookie session, auto (re)login on 401/403
// Optional basic auth (reverse proxy) for apikey services via username/password.
//
// QML: Api.call(service, "GET", "/api/v3/series", null,
//               function(ok, status, data, error) { ... }, timeoutMs)
class ApiClient : public QObject
{
    Q_OBJECT
public:
    explicit ApiClient(QQmlEngine *engine, QObject *parent = nullptr);

    Q_INVOKABLE void call(const QVariantMap &service, const QString &method,
                          const QString &path, const QVariant &body = QVariant(),
                          const QJSValue &callback = QJSValue(), int timeoutMs = 30000);

    // Absolute URL for a service-relative image (e.g. /MediaCover/..), apikey appended.
    Q_INVOKABLE QString imageUrl(const QVariantMap &service, const QString &path) const;
    // The service's own web interface for the browser: outside address when away, a .local name replaced by
    // its known IP (the browser can't resolve .local on Sailfish). No credentials in it.
    Q_INVOKABLE QString webUrl(const QVariantMap &service) const;
    // Open Library's cover host while book discovery is on, else "" (Discover → Books)
    Q_INVOKABLE QString coverBase() const;

private:
    // Home address or outside address for this request (only services with an outside address):
    // Primary / Outside now, or Wait: a check started and `again` runs when it is done.
    enum Route { Primary, Outside, Wait };
    Route route(const QVariantMap &service, std::function<void()> again);
    bool preferOutside(const QVariantMap &service) const;   // the same without starting anything
    bool homeKnown(const QVariantMap &service, const QString &key) const;
    void check(const QVariantMap &service, std::function<void()> done);
    void probe(const QString &key, const QString &host, quint16 port, int gen);
    // gen: the network the check ran on; from an older one it decides nothing (the waiters just go again)
    void checked(const QString &key, bool home, int gen);
    void markAway(const QString &key);

    // What a request was already retried for (bits): each retry happens at most once, independently
    // (a qBittorrent request sent to the outside address may still need its login there)
    enum Retry { Rerouted = 1, LoggedIn = 2, NetworkChanged = 4 };
    // The phone's network changed (or Qt says the network isn't accessible): a fresh QNetworkAccessManager
    // (Qt 5.6 ties the old one to the network it started on), home/away decided anew, requests still out on
    // the old network aborted and sent again. Called before each request.
    // force: a fresh manager although no change was seen (a "network session failed" error); then the requests
    // still out are left to finish on the old one, which goes when they are done.
    void followNetwork(bool force = false);
    void send(const QVariantMap &service, const QString &method, const QString &path,
              const QVariant &body, const QJSValue &callback, int timeoutMs, int retried);
    void sendTmdb(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs, int retried);
    void sendOpenLibrary(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs,
                         int retried);
    void sendListenBrainz(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs,
                          int retried);
    void handleFinished(QNetworkReply *reply, const QVariantMap &service, const QString &method,
                        const QString &path, const QVariant &body, const QJSValue &callback,
                        int timeoutMs, int retried);
    void qbitLogin(const QVariantMap &service, std::function<void(bool, QString)> done);
    // One login at a time per qBittorrent service and login (the others wait for it); after a refused login no
    // new attempt with the same login for 10 minutes (qBittorrent bans the IP after 5 failures).
    void qbitLoginShared(const QVariantMap &service, std::function<void(bool, QString)> done);
    QHash<QString, QList<std::function<void(bool, QString)> > > m_qbitWaiting;
    QHash<QString, QPair<qint64, QString> > m_qbitRefused;  // login key -> (when, message)
    void prepare(QNetworkReply *reply, const QVariantMap &service, int timeoutMs);
    void deliver(QJSValue callback, bool ok, int status, const QVariant &data, const QString &error);

    QQmlEngine *m_engine;
    QNetworkAccessManager *m_nam = nullptr;
    class QNetworkCookieJar *m_jar = nullptr;       // kept across a new QNetworkAccessManager (qBit session)
    int m_netGen = 0;
    QElapsedTimer m_forcedClock;                    // since the last forced reset (failed session)
    QList<QPointer<QNetworkAccessManager> > m_oldNams;   // managers left to finish their requests (forced reset)
    MdnsResolver m_mdns;
    QHash<QString, QPair<bool, qint64> > m_reach;           // "host:port" -> (home?, when checked)
    QHash<QString, QList<std::function<void()> > > m_checks; // running checks and who waits for them
};

#endif
