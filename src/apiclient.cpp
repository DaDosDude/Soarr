#include "apiclient.h"
#include "servicemanager.h"

#include <QBuffer>
#include <QDateTime>
#include <QHostAddress>
#include <QTcpSocket>
#include <QTimer>
#include <QFile>
#include <QFileInfo>
#include <QDebug>
#include <QHttpMultiPart>
#include <QJsonDocument>
#include <QNetworkCookieJar>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QQmlEngine>
#ifndef QT_NO_SSL
#include <QSslError>
#endif
#include <QTimer>
#include <QUrlQuery>

namespace {
QString baseUrl(const QVariantMap &s)
{
    QString b = s.value(QStringLiteral("url")).toString().trimmed();
    while (b.endsWith(QLatin1Char('/')))
        b.chop(1);
    if (!b.isEmpty() && !b.startsWith(QLatin1String("http://")) && !b.startsWith(QLatin1String("https://")))
        b.prepend(QStringLiteral("http://"));
    return b;
}

// "host:port" of the service's own address: what reachability is remembered for
QString reachKey(const QVariantMap &service)
{
    const QUrl u(baseUrl(service));
    return u.host().toLower() + QLatin1Char(':')
            + QString::number(u.port(u.scheme() == QLatin1String("https") ? 443 : 80));
}

// The service pointed at its outside address (empty map if it has none). The copy has no outside
// address itself, so a failure there is reported and not retried.
QVariantMap viaOutside(const QVariantMap &service)
{
    const QString outside = ServiceManager::outsideBase(service);
    if (outside.isEmpty())
        return QVariantMap();
    QVariantMap s = service;
    s.insert(QStringLiteral("url"), outside);
    s.insert(QStringLiteral("outside"), QString());
    return s;
}

QByteArray basicAuth(const QString &user, const QString &pass)
{
    return "Basic " + (user + QLatin1Char(':') + pass).toUtf8().toBase64();
}

// Strict percent-encoding (QUrlQuery leaves '+' alone, which servers read as space).
// A file to upload: {name, path} (read from disk), {name, data} (base64url) or {name, zdata} (base64url of
// qCompress output: 4-byte big-endian size + zlib; the Android link helper sends NZB files that way).
// The cap keeps a wrong file from being read into memory.
bool uploadBytes(const QVariantMap &file, QByteArray *out, QString *error)
{
    const qint64 maxSize = 64 * 1024 * 1024;
    const QString path = file.value(QStringLiteral("path")).toString();
    if (!path.isEmpty()) {
        QFile f(path);
        const QString name = QFileInfo(path).fileName();
        if (f.size() > maxSize) {
            *error = ApiClient::tr("%1 is too large").arg(name);
            return false;
        }
        if (!f.open(QIODevice::ReadOnly)) {
            *error = ApiClient::tr("Can't read %1").arg(name);
            return false;
        }
        *out = f.readAll();
        return true;
    }
    const QString zdata = file.value(QStringLiteral("zdata")).toString();
    if (!zdata.isEmpty()) {
        const QByteArray packed = QByteArray::fromBase64(zdata.toLatin1(), QByteArray::Base64UrlEncoding);
        const quint32 size = packed.size() >= 4 ? (quint32(quint8(packed[0])) << 24 | quint32(quint8(packed[1])) << 16
                                                   | quint32(quint8(packed[2])) << 8 | quint32(quint8(packed[3]))) : 0;
        *out = size > 0 && size <= maxSize ? qUncompress(packed) : QByteArray();
    } else {
        *out = QByteArray::fromBase64(file.value(QStringLiteral("data")).toString().toLatin1(),
                                      QByteArray::Base64UrlEncoding);
    }
    if (out->isEmpty() || out->size() > maxSize) {
        *error = ApiClient::tr("The file in the link is damaged");
        return false;
    }
    return true;
}

QVariant plain(const QVariant &v)
{
    return v.userType() == qMetaTypeId<QJSValue>() ? v.value<QJSValue>().toVariant() : v;
}

QByteArray formEncode(const QVariantMap &form)
{
    QByteArray out;
    for (auto it = form.constBegin(); it != form.constEnd(); ++it) {
        if (it.key().startsWith(QLatin1String("__")))
            continue;
        if (!out.isEmpty())
            out += '&';
        out += QUrl::toPercentEncoding(it.key()) + '=' + QUrl::toPercentEncoding(it.value().toString());
    }
    return out;
}

// multipart/form-data from a form map: list values are files (one part each, see uploadBytes), the rest
// plain fields; keys starting with "__" are skipped. nullptr + error when a file can't be read.
QHttpMultiPart *buildMultipart(const QVariantMap &form, const QString &fallbackName, const QString &fileType,
                               QString *error)
{
    QHttpMultiPart *multi = new QHttpMultiPart(QHttpMultiPart::FormDataType);
    for (auto it = form.constBegin(); it != form.constEnd(); ++it) {
        if (it.key().startsWith(QLatin1String("__")))
            continue;
        const QVariant value = plain(it.value());
        if (value.userType() == QMetaType::QVariantList) {
            for (const QVariant &f : value.toList()) {
                const QVariantMap file = plain(f).toMap();
                QByteArray bytes;
                if (!uploadBytes(file, &bytes, error)) {
                    delete multi;
                    return nullptr;
                }
                QString name = file.value(QStringLiteral("name")).toString();
                name.replace(QLatin1Char('"'), QLatin1Char('\''));
                name.remove(QLatin1Char('\r')).remove(QLatin1Char('\n'));
                if (name.isEmpty())
                    name = fallbackName;
                QHttpPart part;
                part.setHeader(QNetworkRequest::ContentDispositionHeader,
                               QStringLiteral("form-data; name=\"%1\"; filename=\"%2\"").arg(it.key(), name));
                part.setHeader(QNetworkRequest::ContentTypeHeader, fileType);
                part.setBody(bytes);
                multi->append(part);
            }
            continue;
        }
        QHttpPart part;
        part.setHeader(QNetworkRequest::ContentDispositionHeader,
                       QStringLiteral("form-data; name=\"%1\"").arg(it.key()));
        part.setBody(value.toString().toUtf8());
        multi->append(part);
    }
    return multi;
}

QVariant normalize(const QVariant &v)
{
    if (v.userType() == qMetaTypeId<QJSValue>())
        return v.value<QJSValue>().toVariant();
    return v;
}

bool isStructured(const QVariant &v)
{
    return v.type() == QVariant::Map || v.type() == QVariant::List;
}

QString extractError(const QVariant &data, const QString &fallback)
{
    if (data.type() == QVariant::Map) {
        const QVariantMap m = data.toMap();
        for (const char *k : {"message", "error", "errorMessage", "title"}) {
            const QString s = m.value(QLatin1String(k)).toString();
            if (!s.isEmpty())
                return s;
        }
    } else if (data.type() == QVariant::List) {
        const QVariantList l = data.toList();
        if (!l.isEmpty() && l.first().type() == QVariant::Map) {
            const QString s = l.first().toMap().value(QStringLiteral("errorMessage")).toString();
            if (!s.isEmpty())
                return s;
        }
    } else {
        const QString s = data.toString().trimmed();
        if (!s.isEmpty() && s.size() < 300 && !s.startsWith(QLatin1Char('<')))
            return s;
    }
    return fallback;
}
}

ApiClient::ApiClient(QQmlEngine *engine, QObject *parent)
    : QObject(parent)
    , m_engine(engine)
{
    m_nam.setCookieJar(new QNetworkCookieJar(&m_nam));
}

void ApiClient::call(const QVariantMap &service, const QString &method, const QString &path,
                     const QVariant &body, const QJSValue &callback, int timeoutMs)
{
    send(service, method, path, normalize(body), callback, timeoutMs, false);
}

// TMDB (themoviedb.org) for Discover: the only server that isn't the user's own, so only when the user
// allowed it (Settings) and there is a key; the key never passes through QML. A v4 read access token
// (a long JWT) goes in the Authorization header, a v3 API key in the query.
void ApiClient::sendTmdb(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs)
{
    const QString key = ServiceManager::tmdbKeyIfAllowed();
    if (key.isEmpty()) {
        deliver(callback, false, 0, QVariant(), tr("Online discovery is off (Settings)"));
        return;
    }
    QString base = QString::fromLocal8Bit(qgetenv("SOARR_TMDB_URL"));     // tests: the mock server
    if (base.isEmpty())
        base = QStringLiteral("https://api.themoviedb.org/3");
    QUrl url(base + path);
    QNetworkRequest req;
    req.setRawHeader("Accept", "application/json");
    if (key.length() > 64 && key.count(QLatin1Char('.')) == 2) {
        req.setRawHeader("Authorization", "Bearer " + key.toUtf8());
    } else {
        QUrlQuery q(url);
        q.addQueryItem(QStringLiteral("api_key"), key);
        url.setQuery(q);
    }
    req.setUrl(url);
    if (method.toUpper() != QLatin1String("GET")) {
        deliver(callback, false, 0, QVariant(), tr("Only reading from TMDB"));
        return;
    }
    QVariantMap svc;
    svc.insert(QStringLiteral("type"), QStringLiteral("tmdb"));
    QNetworkReply *reply = m_nam.get(req);
    prepare(reply, svc, timeoutMs);
    connect(reply, &QNetworkReply::finished, this, [=]() {
        handleFinished(reply, svc, method, path, QVariant(), callback, timeoutMs, true);
    });
}

// ListenBrainz (listenbrainz.org) for the music lists on Discover: only when the user switched that on
// (Settings); no key, no account, reading only. Approved by Dos (2026-12-09) for exactly this.
void ApiClient::sendListenBrainz(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs)
{
    if (!ServiceManager::musicAllowed()) {
        deliver(callback, false, 0, QVariant(), tr("Music discovery is off (Settings)"));
        return;
    }
    if (method.toUpper() != QLatin1String("GET")) {
        deliver(callback, false, 0, QVariant(), tr("Only reading from ListenBrainz"));
        return;
    }
    // "labs:/similar-artists/…" goes to ListenBrainz's labs host (similar artists), the rest to its API
    const bool labs = path.startsWith(QLatin1String("labs:"));
    const QString rest = labs ? path.mid(5) : path;
    QString base = QString::fromLocal8Bit(qgetenv("SOARR_LB_URL"));       // tests: the mock server
    if (!base.isEmpty())
        base += labs ? QStringLiteral("/labs") : QStringLiteral("/1");
    else
        base = labs ? QStringLiteral("https://labs.api.listenbrainz.org") : QStringLiteral("https://api.listenbrainz.org/1");
    QNetworkRequest req(QUrl(base + rest));
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    req.setRawHeader("Accept", "application/json");
    req.setRawHeader("User-Agent", "Soarr");
    QVariantMap svc;
    svc.insert(QStringLiteral("type"), QStringLiteral("listenbrainz"));
    QNetworkReply *reply = m_nam.get(req);
    prepare(reply, svc, timeoutMs);
    connect(reply, &QNetworkReply::finished, this, [=]() {
        handleFinished(reply, svc, method, path, QVariant(), callback, timeoutMs, true);
    });
}

void ApiClient::send(const QVariantMap &service, const QString &methodIn, const QString &path,
                     const QVariant &body, const QJSValue &callback, int timeoutMs, bool retried)
{
    // Away from home: the outside address (decided per request; see route())
    switch (route(service, [=]() { send(service, methodIn, path, body, callback, timeoutMs, retried); })) {
    case Wait:
        return;
    case Outside:
        send(viaOutside(service), methodIn, path, body, callback, timeoutMs, retried);
        return;
    case Primary:
        break;
    }

    const QString type = service.value(QStringLiteral("type")).toString();
    if (type == QLatin1String("tmdb")) {
        sendTmdb(methodIn, path, callback, timeoutMs);
        return;
    }
    if (type == QLatin1String("listenbrainz")) {
        sendListenBrainz(methodIn, path, callback, timeoutMs);
        return;
    }
    const QString base = baseUrl(service);
    const QString user = service.value(QStringLiteral("username")).toString();
    const QString pass = service.value(QStringLiteral("password")).toString();
    const QString apiKey = service.value(QStringLiteral("apiKey")).toString();
    QString method = methodIn.toUpper();

    if (base.isEmpty()) {
        deliver(callback, false, 0, QVariant(), tr("No URL configured"));
        return;
    }

    QNetworkRequest req;
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    req.setRawHeader("Accept", "application/json");
    QByteArray payload;
    QHttpMultiPart *multi = nullptr;
    QUrl url;

    if (type == QLatin1String("nzbget")) {
        url = QUrl(base + QStringLiteral("/jsonrpc"));
        QVariantMap rpc = body.toMap();
        // A parameter {__upload: file} becomes the file's content, base64 (NZBGet append)
        QVariantList params = plain(rpc.value(QStringLiteral("params"))).toList();
        for (int i = 0; i < params.size(); ++i) {
            const QVariantMap p = plain(params.at(i)).toMap();
            if (!p.contains(QStringLiteral("__upload")))
                continue;
            QByteArray bytes;
            QString error;
            if (!uploadBytes(plain(p.value(QStringLiteral("__upload"))).toMap(), &bytes, &error)) {
                deliver(callback, false, 0, QVariant(), error);
                return;
            }
            params[i] = QString::fromLatin1(bytes.toBase64());
        }
        rpc.insert(QStringLiteral("params"), params);
        rpc.insert(QStringLiteral("id"), 1);
        payload = QJsonDocument::fromVariant(rpc).toJson(QJsonDocument::Compact);
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
        method = QStringLiteral("POST");
        if (!user.isEmpty())
            req.setRawHeader("Authorization", basicAuth(user, pass));
    } else if (type == QLatin1String("sabnzbd")) {
        url = QUrl(base + QStringLiteral("/api"));
        QUrlQuery q(path.startsWith(QLatin1Char('?')) ? path.mid(1) : path);
        q.addQueryItem(QStringLiteral("apikey"), apiKey);
        q.addQueryItem(QStringLiteral("output"), QStringLiteral("json"));
        url.setQuery(q);
        if (!user.isEmpty())
            req.setRawHeader("Authorization", basicAuth(user, pass));
        // mode=addfile: the NZB goes as a file part ("name"), the rest of the request stays in the query
        const QVariantMap form = body.toMap();
        if (form.value(QStringLiteral("__multipart")).toBool()) {
            QString error;
            multi = buildMultipart(form, QStringLiteral("upload.nzb"), QStringLiteral("application/x-nzb"), &error);
            if (!multi) {
                deliver(callback, false, 0, QVariant(), error);
                return;
            }
            method = QStringLiteral("POST");
        }
    } else if (type == QLatin1String("qbittorrent")) {
        url = QUrl(base + path);
        req.setRawHeader("Referer", base.toUtf8());
        const QVariantMap form = body.toMap();
        if (form.value(QStringLiteral("__multipart")).toBool()) {
            QString error;
            multi = buildMultipart(form, QStringLiteral("upload.torrent"), QStringLiteral("application/x-bittorrent"),
                                   &error);
            if (!multi) {
                deliver(callback, false, 0, QVariant(), error);
                return;
            }
        } else {
            payload = formEncode(form);
            req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
        }
    } else {
        // Sonarr / Radarr / Prowlarr / Bazarr
        url = QUrl(base + path);
        if (!apiKey.isEmpty())
            req.setRawHeader("X-Api-Key", apiKey.toUtf8());
        if (!user.isEmpty())
            req.setRawHeader("Authorization", basicAuth(user, pass));
        if (isStructured(body))
            payload = QJsonDocument::fromVariant(body).toJson(QJsonDocument::Compact);
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    }

    req.setUrl(url);

    // *.local: Sailfish has no mDNS in the system resolver; resolve it ourselves (2 s). Nothing answers
    // (away from home, over a VPN): the service's outside address, if it has one.
    if (!MdnsResolver::rewrite(req)) {
        delete multi;
        const QString host = url.host();
        const QVariantMap outside = viaOutside(service);
        if (!outside.isEmpty() && MdnsResolver::missingRecently(host)) {
            send(outside, methodIn, path, body, callback, timeoutMs, retried);
            return;
        }
        m_mdns.resolve(host, [=](const QString &ip) {
            if (!ip.isEmpty())
                send(service, methodIn, path, body, callback, timeoutMs, retried);
            else if (!outside.isEmpty())
                send(outside, methodIn, path, body, callback, timeoutMs, retried);
            else
                deliver(callback, false, 0, QVariant(),
                        tr("%1 not found on the local network (mDNS)").arg(host));
        });
        return;
    }

    QNetworkReply *reply = nullptr;
    if (multi) {
        reply = m_nam.post(req, multi);
        multi->setParent(reply);
    } else if (method == QLatin1String("GET")) {
        reply = m_nam.get(req);
    } else if (method == QLatin1String("POST")) {
        reply = m_nam.post(req, payload);
    } else if (method == QLatin1String("PUT")) {
        reply = m_nam.put(req, payload);
    } else if (method == QLatin1String("DELETE") && payload.isEmpty()) {
        reply = m_nam.deleteResource(req);
    } else {
        QBuffer *buf = new QBuffer;
        buf->setData(payload);
        buf->open(QIODevice::ReadOnly);
        reply = m_nam.sendCustomRequest(req, method.toUtf8(), buf);
        buf->setParent(reply);
    }

    prepare(reply, service, timeoutMs);
    connect(reply, &QNetworkReply::finished, this, [=]() {
        handleFinished(reply, service, method, path, body, callback, timeoutMs, retried);
    });
}

void ApiClient::prepare(QNetworkReply *reply, const QVariantMap &service, int timeoutMs)
{
#ifndef QT_NO_SSL
    const bool insecure = service.value(QStringLiteral("insecure")).toBool();
    connect(reply, &QNetworkReply::sslErrors, reply, [reply, insecure](const QList<QSslError> &errors) {
        // A request rewritten from a .local name to its IP always mismatches;
        // fine if the certificate is valid for that name.
        if (insecure || MdnsResolver::onlyRewriteMismatch(reply, errors))
            reply->ignoreSslErrors();
    });
#else
    Q_UNUSED(service)
#endif
    QTimer *timer = new QTimer(reply);
    timer->setSingleShot(true);
    connect(timer, &QTimer::timeout, reply, &QNetworkReply::abort);
    timer->start(timeoutMs > 0 ? timeoutMs : 30000);
}

void ApiClient::handleFinished(QNetworkReply *reply, const QVariantMap &service, const QString &method,
                               const QString &path, const QVariant &body, const QJSValue &callback,
                               int timeoutMs, bool retried)
{
    reply->deleteLater();
    const QString type = service.value(QStringLiteral("type")).toString();
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QByteArray raw = reply->readAll();

    // The home address didn't connect (or the name didn't resolve) and there is an outside address: note that
    // we're away and send it there once. Not after a long (search) timeout: that would only double the wait.
    const QNetworkReply::NetworkError failure = reply->error();
    const bool unreachable = status == 0
            && (failure == QNetworkReply::ConnectionRefusedError || failure == QNetworkReply::HostNotFoundError
                || failure == QNetworkReply::TimeoutError || failure == QNetworkReply::UnknownNetworkError
                || failure == QNetworkReply::TemporaryNetworkFailureError
                || failure == QNetworkReply::NetworkSessionFailedError
                || (failure == QNetworkReply::OperationCanceledError && timeoutMs <= 30000));
    if (unreachable && !retried && !ServiceManager::outsideBase(service).isEmpty()) {
        markAway(reachKey(service));
        send(viaOutside(service), method, path, body, callback, timeoutMs, true);
        return;
    }

    // A .local address that doesn't connect (the remembered home address on another network that uses the
    // same range, or the server moved): forget it and go the normal way once (lookup, then outside address).
    const QString orig = reply->request().attribute(MdnsResolver::OriginalHostAttribute).toString();
    const QNetworkReply::NetworkError e = reply->error();
    if (!orig.isEmpty() && !retried && status == 0
            && (e == QNetworkReply::ConnectionRefusedError || e == QNetworkReply::HostNotFoundError
                || e == QNetworkReply::UnknownNetworkError || e == QNetworkReply::TemporaryNetworkFailureError)) {
        MdnsResolver::forget(orig);
        send(service, method, path, body, callback, timeoutMs, true);
        return;
    }

    if (type == QLatin1String("qbittorrent") && (status == 401 || status == 403) && !retried) {
        qbitLogin(service, [=](bool ok, const QString &err) {
            if (ok)
                send(service, method, path, body, callback, timeoutMs, true);
            else
                deliver(callback, false, status, QVariant(), err);
        });
        return;
    }

    QJsonParseError perr;
    const QJsonDocument doc = QJsonDocument::fromJson(raw, &perr);
    QVariant data = (perr.error == QJsonParseError::NoError) ? doc.toVariant()
                                                             : QVariant(QString::fromUtf8(raw));
    bool ok = reply->error() == QNetworkReply::NoError && status >= 200 && status < 300;
    QString error;

    if (ok && type == QLatin1String("nzbget")) {
        const QVariantMap m = data.toMap();
        const QVariant e = m.value(QStringLiteral("error"));
        if (e.isValid() && !e.isNull()) {
            ok = false;
            error = e.toMap().value(QStringLiteral("message")).toString();
        } else {
            data = m.value(QStringLiteral("result"));
        }
    } else if (ok && type == QLatin1String("sabnzbd")) {
        const QVariantMap m = data.toMap();
        if (m.contains(QStringLiteral("status")) && !m.value(QStringLiteral("status")).toBool()) {
            ok = false;
            error = m.value(QStringLiteral("error")).toString();
        }
    }

    if (!ok && error.isEmpty()) {
        QString fallback = reply->errorString();
        if (status == 401 || status == 403)
            fallback = tr("Unauthorized (check API key / credentials)");
        else if (reply->error() == QNetworkReply::OperationCanceledError)
            fallback = tr("Request timed out");
        if (type == QLatin1String("tmdb") && data.toMap().contains(QStringLiteral("status_message")))
            fallback = QStringLiteral("TMDB: ") + data.toMap().value(QStringLiteral("status_message")).toString();
        error = extractError(data, fallback);
    }

    deliver(callback, ok, status, data, error);
}

void ApiClient::qbitLogin(const QVariantMap &service, std::function<void(bool, QString)> done)
{
    switch (route(service, [=]() { qbitLogin(service, done); })) {
    case Wait:
        return;
    case Outside:
        qbitLogin(viaOutside(service), done);
        return;
    case Primary:
        break;
    }

    const QString base = baseUrl(service);
    QNetworkRequest req(QUrl(base + QStringLiteral("/api/v2/auth/login")));
    if (!MdnsResolver::rewrite(req)) {
        const QString host = req.url().host();
        const QVariantMap outside = viaOutside(service);
        if (!outside.isEmpty() && MdnsResolver::missingRecently(host)) {
            qbitLogin(outside, done);
            return;
        }
        m_mdns.resolve(host, [=](const QString &ip) {
            if (!ip.isEmpty())
                qbitLogin(service, done);
            else if (!outside.isEmpty())
                qbitLogin(outside, done);
            else
                done(false, tr("%1 not found on the local network (mDNS)").arg(host));
        });
        return;
    }
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
    req.setRawHeader("Referer", base.toUtf8());

    QVariantMap form;
    form.insert(QStringLiteral("username"), service.value(QStringLiteral("username")));
    form.insert(QStringLiteral("password"), service.value(QStringLiteral("password")));

    QNetworkReply *reply = m_nam.post(req, formEncode(form));
    prepare(reply, service, 20000);
    connect(reply, &QNetworkReply::finished, this, [reply, done]() {
        reply->deleteLater();
        const QByteArray raw = reply->readAll().trimmed();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        // Up to 5.1: 200 "Ok." / 200 "Fails.". From 5.2: 204 (no body) / 401.
        // 403: IP banned after too many failed attempts.
        const bool ok = reply->error() == QNetworkReply::NoError
                && (status == 204 || (status == 200 && raw == "Ok."));
        QString err;
        if (!ok) {
            if (raw == "Fails." || status == 401)
                err = tr("qBittorrent login failed (check username / password)");
            else if (status == 403)
                err = tr("qBittorrent refused the login (too many failed attempts: IP banned for a while)");
            else
                err = reply->errorString();
        }
        done(ok, err);
    });
}

void ApiClient::deliver(QJSValue callback, bool ok, int status, const QVariant &data, const QString &error)
{
    if (!callback.isCallable())
        return;
    QJSValueList args;
    args << QJSValue(ok) << QJSValue(status) << m_engine->toScriptValue(data) << QJSValue(error);
    const QJSValue r = callback.call(args);
    if (r.isError())
        qWarning() << "Soarr: QML callback error:" << r.toString();
}

QString ApiClient::imageUrl(const QVariantMap &service, const QString &path) const
{
    if (path.isEmpty())
        return QString();
    if (path.startsWith(QLatin1String("http://")) || path.startsWith(QLatin1String("https://")))
        return path;

    // Away from home the posters come through the outside address too
    const QString base = preferOutside(service) ? ServiceManager::outsideBase(service) : baseUrl(service);
    const QUrl baseQ(base);
    QString url;
    // Image paths from *arr already include the URL base when one is configured.
    const QString basePath = baseQ.path();
    if (!basePath.isEmpty() && basePath != QLatin1String("/") && path.startsWith(basePath))
        url = baseQ.adjusted(QUrl::RemovePath).toString() + path;
    else
        url = base + path;

    const QString key = service.value(QStringLiteral("apiKey")).toString();
    if (!key.isEmpty())
        url += (url.contains(QLatin1Char('?')) ? QStringLiteral("&apikey=") : QStringLiteral("?apikey=")) + key;
    return url;
}

QString ApiClient::webUrl(const QVariantMap &service) const
{
    QUrl url(preferOutside(service) ? ServiceManager::outsideBase(service) : baseUrl(service));
    const QString host = url.host();
    if (host.endsWith(QLatin1String(".local"), Qt::CaseInsensitive)) {
        const QString ip = MdnsResolver::cached(host);
        if (!ip.isEmpty())
            url.setHost(ip);
    }
    QString out = url.toString();
    if (!out.endsWith(QLatin1Char('/')))
        out += QLatin1Char('/');
    return out;
}

// --- Home or outside address -------------------------------------------------------------------------
// Only for services with an outside address; the rest always use their URL. Decided by reachability, not
// by guessing from address ranges, so it works for any setup: a .local name, a DNS name or an IP; a server
// on the phone's subnet, on another VLAN, or behind a VPN that does or doesn't route the home network.
//  - .local name known (looked up or remembered) on a network the phone is on now: home, no wait.
//  - otherwise check: look the .local name up (2 s), then connect to the home address (2 s). It answers:
//    home (trusted 60 s, then checked again; a check at home takes milliseconds). Nothing: away.
//  - away: the outside address at once; home is checked again in the background every 30 s.
//  - a request to the home address that can't connect: away, and it is sent to the outside address.

namespace {
const qint64 kHomeMs = 60000;
const qint64 kRecheckAwayMs = 30000;
const int kProbeMs = 2000;

qint64 now() { return QDateTime::currentMSecsSinceEpoch(); }

}

// The remembered home address is kept: it's what makes the next start at home instant. (It isn't used while
// away: only on a network that contains it, and "away" goes first. It is forgotten only when it refuses.)
void ApiClient::markAway(const QString &key)
{
    m_reach.insert(key, qMakePair(false, now()));
}

bool ApiClient::homeKnown(const QVariantMap &service, const QString &key) const
{
    const auto it = m_reach.constFind(key);
    if (it != m_reach.constEnd() && !it.value().first)
        return false;                                       // away until a check says otherwise
    const QString host = QUrl(baseUrl(service)).host().toLower();
    if (MdnsResolver::isMdnsHost(host)) {
        const QString ip = MdnsResolver::cached(host);
        if (!ip.isEmpty() && MdnsResolver::onLocalNetwork(ip))
            return true;
    }
    return it != m_reach.constEnd() && now() - it.value().second < kHomeMs;
}

bool ApiClient::preferOutside(const QVariantMap &service) const
{
    if (ServiceManager::outsideBase(service).isEmpty())
        return false;
    const auto it = m_reach.constFind(reachKey(service));
    return it != m_reach.constEnd() && !it.value().first;
}

ApiClient::Route ApiClient::route(const QVariantMap &service, std::function<void()> again)
{
    if (ServiceManager::outsideBase(service).isEmpty() || QUrl(baseUrl(service)).host().isEmpty())
        return Primary;
    const QString key = reachKey(service);
    if (homeKnown(service, key))
        return Primary;
    const auto it = m_reach.constFind(key);
    if (it != m_reach.constEnd() && !it.value().first) {
        if (now() - it.value().second > kRecheckAwayMs)
            check(service, nullptr);                        // back home? find out in the background
        return Outside;
    }
    check(service, again);
    return Wait;
}

void ApiClient::check(const QVariantMap &service, std::function<void()> done)
{
    const QString key = reachKey(service);
    const bool running = m_checks.contains(key);
    QList<std::function<void()> > &waiters = m_checks[key];
    if (done)
        waiters << done;
    if (running)
        return;
    const QUrl u(baseUrl(service));
    const QString host = u.host().toLower();
    const quint16 port = quint16(u.port(u.scheme() == QLatin1String("https") ? 443 : 80));
    if (!MdnsResolver::isMdnsHost(host)) {
        probe(key, host, port);
        return;
    }
    m_mdns.resolve(host, [=](const QString &ip) {
        if (ip.isEmpty())
            checked(key, false);
        else if (MdnsResolver::onLocalNetwork(ip))
            checked(key, true);
        else
            probe(key, ip, port);
    });
}

void ApiClient::probe(const QString &key, const QString &host, quint16 port)
{
    QTcpSocket *socket = new QTcpSocket(this);
    QTimer *timer = new QTimer(socket);
    timer->setSingleShot(true);
    auto finish = [=](bool ok) {
        if (socket->property("done").toBool())
            return;
        socket->setProperty("done", true);
        socket->abort();
        socket->deleteLater();
        checked(key, ok);
    };
    connect(socket, &QTcpSocket::connected, this, [=]() { finish(true); });
    connect(socket, static_cast<void (QAbstractSocket::*)(QAbstractSocket::SocketError)>(&QAbstractSocket::error),
            this, [=](QAbstractSocket::SocketError) { finish(false); });
    connect(timer, &QTimer::timeout, this, [=]() { finish(false); });
    timer->start(kProbeMs);
    socket->connectToHost(host, port);
}

void ApiClient::checked(const QString &key, bool home)
{
    if (home)
        m_reach.insert(key, qMakePair(true, now()));
    else
        markAway(key);
    const QList<std::function<void()> > waiters = m_checks.take(key);
    for (const auto &w : waiters)
        w();
}
