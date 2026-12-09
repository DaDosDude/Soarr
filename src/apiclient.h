#ifndef APICLIENT_H
#define APICLIENT_H

#include <QHash>
#include <QJSValue>
#include <QNetworkAccessManager>
#include <QObject>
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

private:
    // Home address or outside address for this request (only services with an outside address):
    // Primary / Outside now, or Wait: a check started and `again` runs when it is done.
    enum Route { Primary, Outside, Wait };
    Route route(const QVariantMap &service, std::function<void()> again);
    bool preferOutside(const QVariantMap &service) const;   // the same without starting anything
    bool homeKnown(const QVariantMap &service, const QString &key) const;
    void check(const QVariantMap &service, std::function<void()> done);
    void probe(const QString &key, const QString &host, quint16 port);
    void checked(const QString &key, bool home);
    void markAway(const QString &key);

    void send(const QVariantMap &service, const QString &method, const QString &path,
              const QVariant &body, const QJSValue &callback, int timeoutMs, bool retried);
    void sendTmdb(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs);
    void sendListenBrainz(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs);
    void handleFinished(QNetworkReply *reply, const QVariantMap &service, const QString &method,
                        const QString &path, const QVariant &body, const QJSValue &callback,
                        int timeoutMs, bool retried);
    void qbitLogin(const QVariantMap &service, std::function<void(bool, QString)> done);
    void prepare(QNetworkReply *reply, const QVariantMap &service, int timeoutMs);
    void deliver(QJSValue callback, bool ok, int status, const QVariant &data, const QString &error);

    QQmlEngine *m_engine;
    QNetworkAccessManager m_nam;
    MdnsResolver m_mdns;
    QHash<QString, QPair<bool, qint64> > m_reach;           // "host:port" -> (home?, when checked)
    QHash<QString, QList<std::function<void()> > > m_checks; // running checks and who waits for them
};

#endif
