#include "apiclient.h"
#include "servicemanager.h"

#include <QBuffer>
#include <QCryptographicHash>
#include <QDateTime>
#include <QHostAddress>
#include <QTcpSocket>
#include <QTimer>
#include <QSharedPointer>
#include <QFile>
#include <QFileInfo>
#include <QDebug>
#include <QHttpMultiPart>
#include <QJsonDocument>
#include <QNetworkCookieJar>
#include <QNetworkInterface>
#include <QRegularExpression>
#include <QUdpSocket>
#include <QXmlStreamReader>
#include <QXmlStreamWriter>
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
    s.insert(QStringLiteral("__home"), service);     // what to start from again after a network change
    return s;
}

// The service as configured (not its outside-address copy): a resend after a network change decides anew
QVariantMap original(const QVariantMap &service)
{
    const QVariant home = service.value(QStringLiteral("__home"));
    return home.isValid() ? home.toMap() : service;
}

QByteArray basicAuth(const QString &user, const QString &pass)
{
    return "Basic " + (user + QLatin1Char(':') + pass).toUtf8().toBase64();
}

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

// Qt's error text names the address it failed on, query included: SABnzbd's API key is in it ("…/api?apikey=…").
// Shown on screen (and in screenshots for support), so the query and any login in the address go.
QString safeError(const QString &text)
{
    static const QRegularExpression query(QStringLiteral("(\\w+://[^\\s?]+)\\?\\S*"));
    static const QRegularExpression login(QStringLiteral("(\\w+://)[^/\\s@]+@"));
    QString s = text;
    s.replace(query, QStringLiteral("\\1"));
    s.replace(login, QStringLiteral("\\1"));
    return s;
}

// --- XML-RPC (rTorrent): a call from {method, params} and its answer as plain values
// A value: text → <string>, whole numbers → <i8>, other numbers → <double>, true/false → <i8> 1/0 (rTorrent takes
// numbers), lists → <array>, maps → <struct>, {__upload: file} → <base64> (the file's content).
bool writeXmlValue(QXmlStreamWriter &w, const QVariant &vIn, QString *error)
{
    const QVariant v = plain(vIn);
    w.writeStartElement(QStringLiteral("value"));
    if (v.type() == QVariant::Map) {
        const QVariantMap m = v.toMap();
        if (m.contains(QStringLiteral("__upload"))) {
            QByteArray bytes;
            if (!uploadBytes(plain(m.value(QStringLiteral("__upload"))).toMap(), &bytes, error))
                return false;
            w.writeTextElement(QStringLiteral("base64"), QString::fromLatin1(bytes.toBase64()));
        } else {
            w.writeStartElement(QStringLiteral("struct"));
            for (auto it = m.constBegin(); it != m.constEnd(); ++it) {
                w.writeStartElement(QStringLiteral("member"));
                w.writeTextElement(QStringLiteral("name"), it.key());
                if (!writeXmlValue(w, it.value(), error))
                    return false;
                w.writeEndElement();
            }
            w.writeEndElement();
        }
    } else if (v.type() == QVariant::List) {
        w.writeStartElement(QStringLiteral("array"));
        w.writeStartElement(QStringLiteral("data"));
        for (const QVariant &x : v.toList())
            if (!writeXmlValue(w, x, error))
                return false;
        w.writeEndElement();
        w.writeEndElement();
    } else if (v.type() == QVariant::Bool) {
        w.writeTextElement(QStringLiteral("i8"), v.toBool() ? QStringLiteral("1") : QStringLiteral("0"));
    } else if (v.type() == QVariant::Int || v.type() == QVariant::LongLong || v.type() == QVariant::UInt
               || v.type() == QVariant::ULongLong) {
        w.writeTextElement(QStringLiteral("i8"), QString::number(v.toLongLong()));
    } else if (v.type() == QVariant::Double) {
        const double d = v.toDouble();
        if (d == double(qint64(d)))
            w.writeTextElement(QStringLiteral("i8"), QString::number(qint64(d)));
        else
            w.writeTextElement(QStringLiteral("double"), QString::number(d, 'g', 17));
    } else {
        w.writeTextElement(QStringLiteral("string"), v.toString());
    }
    w.writeEndElement();
    return true;
}

QByteArray xmlRpcCall(const QString &method, const QVariantList &params, QString *error)
{
    QByteArray out;
    QXmlStreamWriter w(&out);
    w.writeStartDocument();
    w.writeStartElement(QStringLiteral("methodCall"));
    w.writeTextElement(QStringLiteral("methodName"), method);
    w.writeStartElement(QStringLiteral("params"));
    for (const QVariant &p : params) {
        w.writeStartElement(QStringLiteral("param"));
        if (!writeXmlValue(w, p, error))
            return QByteArray();
        w.writeEndElement();
    }
    w.writeEndElement();
    w.writeEndElement();
    w.writeEndDocument();
    return out;
}

// Reads the <value> the reader stands on (its start element) to its end
QVariant readXmlValue(QXmlStreamReader &r)
{
    QVariant out = QString();
    bool typed = false;
    while (!r.atEnd()) {
        const QXmlStreamReader::TokenType t = r.readNext();
        if (t == QXmlStreamReader::EndElement && r.name() == QLatin1String("value"))
            break;
        if (t == QXmlStreamReader::Characters && !typed && !r.isWhitespace())
            out = r.text().toString();                       // <value>text</value>: a string
        if (t != QXmlStreamReader::StartElement)
            continue;
        typed = true;
        const QString n = r.name().toString();
        if (n == QLatin1String("i4") || n == QLatin1String("i8") || n == QLatin1String("int")) {
            out = r.readElementText().trimmed().toLongLong();
        } else if (n == QLatin1String("double")) {
            out = r.readElementText().trimmed().toDouble();
        } else if (n == QLatin1String("boolean")) {
            out = r.readElementText().trimmed() == QLatin1String("1");
        } else if (n == QLatin1String("string") || n == QLatin1String("dateTime.iso8601")) {
            out = r.readElementText();
        } else if (n == QLatin1String("base64")) {
            out = QString::fromLatin1(r.readElementText().toLatin1());
        } else if (n == QLatin1String("array")) {
            QVariantList list;
            while (!r.atEnd()) {
                const QXmlStreamReader::TokenType a = r.readNext();
                if (a == QXmlStreamReader::EndElement && r.name() == QLatin1String("array"))
                    break;
                if (a == QXmlStreamReader::StartElement && r.name() == QLatin1String("value"))
                    list << readXmlValue(r);
            }
            out = list;
        } else if (n == QLatin1String("struct")) {
            QVariantMap map;
            QString key;
            while (!r.atEnd()) {
                const QXmlStreamReader::TokenType a = r.readNext();
                if (a == QXmlStreamReader::EndElement && r.name() == QLatin1String("struct"))
                    break;
                if (a == QXmlStreamReader::StartElement && r.name() == QLatin1String("name"))
                    key = r.readElementText();
                else if (a == QXmlStreamReader::StartElement && r.name() == QLatin1String("value"))
                    map.insert(key, readXmlValue(r));
            }
            out = map;
        }
    }
    return out;
}

// An XML-RPC answer: *ok false with the fault's text, or the first <param>'s value. Not XML-RPC: *ok false.
QVariant xmlRpcAnswer(const QByteArray &raw, bool *ok, QString *error)
{
    QXmlStreamReader r(raw);
    bool fault = false, any = false;
    QVariant value;
    while (!r.atEnd()) {
        if (r.readNext() != QXmlStreamReader::StartElement)
            continue;
        if (r.name() == QLatin1String("methodResponse"))
            any = true;
        else if (r.name() == QLatin1String("fault"))
            fault = true;
        else if (r.name() == QLatin1String("value") && any) {
            value = readXmlValue(r);
            break;
        }
    }
    if (!any || r.hasError()) {
        *ok = false;
        *error = ApiClient::tr("Unexpected answer (is this address the service's own?)");
        return QVariant();
    }
    if (fault) {
        *ok = false;
        *error = value.toMap().value(QStringLiteral("faultString")).toString();
        return QVariant();
    }
    *ok = true;
    return value;
}

// Newznab / Torznab (an indexer's own API, or Prowlarr's and Jackett's feeds): XML in, JSON for QML out.
// A search (RSS): {title, items: [{title, guid, link, comments, pubDate, size, categories, enclosure {url,
// length, type}, indexer, attrs {name: value (several: the first; categories: all)}}]}.
// Capabilities (t=caps): {caps: true, server, limits {default, max}, categories: [{id, name, subcats: [{id,
// name}]}]}. <error code description/> (wrong key, limit reached) and anything else that isn't such a feed
// make ok false.
QVariant newznabAnswer(const QByteArray &raw, bool *ok, QString *error)
{
    QXmlStreamReader r(raw);
    QVariantMap out, item, enclosure, attrs, caps, limits;
    QVariantList items, cats, subcats, itemCats;
    QVariantMap cat;
    bool inItem = false, inChannel = false, rss = false, isCaps = false;
    QString channelTitle, server;
    while (!r.atEnd()) {
        const QXmlStreamReader::TokenType t = r.readNext();
        if (t == QXmlStreamReader::StartElement) {
            const QStringRef n = r.name();
            const QXmlStreamAttributes a = r.attributes();
            if (n == QLatin1String("error")) {
                *ok = false;
                const QString d = a.value(QStringLiteral("description")).toString();
                *error = d.isEmpty() ? ApiClient::tr("The indexer refused (code %1)").arg(a.value(QStringLiteral("code")).toString()) : d;
                return QVariant();
            } else if (n == QLatin1String("rss")) {
                rss = true;
            } else if (n == QLatin1String("caps")) {
                isCaps = true;
            } else if (isCaps && n == QLatin1String("server")) {
                server = a.value(QStringLiteral("title")).toString();
            } else if (isCaps && n == QLatin1String("limits")) {
                limits.insert(QStringLiteral("default"), a.value(QStringLiteral("default")).toInt());
                limits.insert(QStringLiteral("max"), a.value(QStringLiteral("max")).toInt());
            } else if (isCaps && n == QLatin1String("category")) {
                cat.clear();
                subcats.clear();
                cat.insert(QStringLiteral("id"), a.value(QStringLiteral("id")).toString());
                cat.insert(QStringLiteral("name"), a.value(QStringLiteral("name")).toString());
            } else if (isCaps && n == QLatin1String("subcat")) {
                QVariantMap sc;
                sc.insert(QStringLiteral("id"), a.value(QStringLiteral("id")).toString());
                sc.insert(QStringLiteral("name"), a.value(QStringLiteral("name")).toString());
                subcats << sc;
            } else if (rss && n == QLatin1String("channel")) {
                inChannel = true;
            } else if (rss && n == QLatin1String("item")) {
                inItem = true;
                item.clear(); enclosure.clear(); attrs.clear(); itemCats.clear();
            } else if (inItem && n == QLatin1String("enclosure")) {
                enclosure.insert(QStringLiteral("url"), a.value(QStringLiteral("url")).toString());
                enclosure.insert(QStringLiteral("length"), a.value(QStringLiteral("length")).toString().toLongLong());
                enclosure.insert(QStringLiteral("type"), a.value(QStringLiteral("type")).toString());
            } else if (inItem && n == QLatin1String("attr")) {         // newznab:attr / torznab:attr
                const QString key = a.value(QStringLiteral("name")).toString();
                const QString value = a.value(QStringLiteral("value")).toString();
                if (key == QLatin1String("category")) {
                    if (!itemCats.contains(value)) itemCats << value;
                } else if (!attrs.contains(key)) {
                    attrs.insert(key, value);
                }
            } else if (inItem && (n == QLatin1String("title") || n == QLatin1String("guid") || n == QLatin1String("link")
                                  || n == QLatin1String("comments") || n == QLatin1String("pubDate")
                                  || n == QLatin1String("size") || n == QLatin1String("prowlarrindexer")
                                  || n == QLatin1String("jackettindexer") || n == QLatin1String("category")
                                  || n == QLatin1String("description"))) {
                const QString key = n.toString();
                const QString text = r.readElementText(QXmlStreamReader::SkipChildElements).trimmed();
                if (key == QLatin1String("category")) {
                    if (!text.isEmpty() && !itemCats.contains(text)) itemCats << text;
                } else if (key == QLatin1String("prowlarrindexer") || key == QLatin1String("jackettindexer")) {
                    item.insert(QStringLiteral("indexer"), text);
                } else if (key == QLatin1String("size")) {
                    item.insert(key, text.toLongLong());
                } else {
                    item.insert(key, text);
                }
            } else if (inChannel && !inItem && n == QLatin1String("title")) {
                channelTitle = r.readElementText(QXmlStreamReader::SkipChildElements).trimmed();
            }
        } else if (t == QXmlStreamReader::EndElement) {
            const QStringRef n = r.name();
            if (inItem && n == QLatin1String("item")) {
                inItem = false;
                item.insert(QStringLiteral("enclosure"), enclosure);
                item.insert(QStringLiteral("attrs"), attrs);
                item.insert(QStringLiteral("categories"), itemCats);
                if (!item.contains(QStringLiteral("size")) || item.value(QStringLiteral("size")).toLongLong() <= 0)
                    item.insert(QStringLiteral("size"), attrs.contains(QStringLiteral("size"))
                                ? attrs.value(QStringLiteral("size")).toLongLong() : enclosure.value(QStringLiteral("length")));
                items << item;
            } else if (isCaps && n == QLatin1String("category")) {
                cat.insert(QStringLiteral("subcats"), subcats);
                cats << cat;
            }
        }
    }
    if (r.hasError() || (!rss && !isCaps)) {
        *ok = false;
        *error = ApiClient::tr("Unexpected answer (is this a Newznab or Torznab address?)");
        return QVariant();
    }
    *ok = true;
    if (isCaps) {
        caps.insert(QStringLiteral("caps"), true);
        caps.insert(QStringLiteral("server"), server);
        caps.insert(QStringLiteral("limits"), limits);
        caps.insert(QStringLiteral("categories"), cats);
        return caps;
    }
    out.insert(QStringLiteral("title"), channelTitle);
    out.insert(QStringLiteral("items"), items);
    return out;
}

// Strict percent-encoding (QUrlQuery leaves '+' alone, which servers read as space).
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

// May this request be sent a second time without asking (it may have reached the server already)? Reading only:
// GET (qBittorrent, *arr), SABnzbd modes that only report, NZBGet methods that only report.
bool safeToRepeat(const QString &type, const QString &method, const QString &path, const QVariant &body)
{
    if (type == QLatin1String("nzbget")) {
        const QString m = body.toMap().value(QStringLiteral("method")).toString();
        return m.startsWith(QLatin1String("list")) || m == QLatin1String("status") || m == QLatin1String("history")
                || m == QLatin1String("version") || m == QLatin1String("config") || m == QLatin1String("log");
    }
    if (type == QLatin1String("transmission")) {
        const QString m = body.toMap().value(QStringLiteral("method")).toString();
        return m == QLatin1String("torrent-get") || m == QLatin1String("session-get")
                || m == QLatin1String("session-stats") || m == QLatin1String("free-space");
    }
    if (type == QLatin1String("unraid")) {                // GraphQL: reading unless it is a mutation
        return !body.toMap().value(QStringLiteral("query")).toString().trimmed().startsWith(QLatin1String("mutation"));
    }
    if (type == QLatin1String("rtorrent")) {
        const QString m = body.toMap().value(QStringLiteral("method")).toString();
        return m == QLatin1String("d.multicall2") || m == QLatin1String("f.multicall") || m == QLatin1String("t.multicall")
                || m == QLatin1String("p.multicall") || m == QLatin1String("system.client_version")
                || (m.startsWith(QLatin1String("throttle.global_")) && !m.endsWith(QLatin1String(".set")))
                || m == QLatin1String("directory.default");
    }
    if (type == QLatin1String("deluge")) {
        const QString m = body.toMap().value(QStringLiteral("method")).toString();
        return m == QLatin1String("web.update_ui") || m == QLatin1String("web.connected")
                || m == QLatin1String("web.get_hosts") || m == QLatin1String("daemon.get_version")
                || m.startsWith(QLatin1String("core.get_"));
    }
    if (method.toUpper() != QLatin1String("GET"))
        return false;
    if (type == QLatin1String("mylar3")) {             // its actions are GETs too: only the reading commands repeat
        const QUrlQuery q(path.startsWith(QLatin1Char('?')) ? path.mid(1) : path);
        static const QStringList reading = { QStringLiteral("getVersion"), QStringLiteral("getIndex"),
            QStringLiteral("getComic"), QStringLiteral("getUpcoming"), QStringLiteral("getWanted"),
            QStringLiteral("getHistory"), QStringLiteral("findComic"), QStringLiteral("getComicInfo"),
            QStringLiteral("getIssueInfo"), QStringLiteral("getReadList"), QStringLiteral("getStoryArc") };
        return reading.contains(q.queryItemValue(QStringLiteral("cmd")));
    }
    if (type == QLatin1String("tautulli")) {           // its actions are GETs too: only stopping a stream changes
        const QUrlQuery q(path);
        return !q.queryItemValue(QStringLiteral("cmd")).startsWith(QLatin1String("terminate"));
    }
    if (type == QLatin1String("sabnzbd")) {
        const QUrlQuery q(path.startsWith(QLatin1Char('?')) ? path.mid(1) : path);
        static const QStringList reading = { QStringLiteral("queue"), QStringLiteral("history"),
            QStringLiteral("version"), QStringLiteral("fullstatus"), QStringLiteral("status"),
            QStringLiteral("get_cats"), QStringLiteral("get_scripts"), QStringLiteral("get_config"),
            QStringLiteral("warnings"), QStringLiteral("server_stats") };
        return reading.contains(q.queryItemValue(QStringLiteral("mode"))) && !q.hasQueryItem(QStringLiteral("name"));
    }
    return true;
}

// A qBittorrent service with this login: refused logins are remembered per key, so a corrected
// username/password (or another address) gets its own attempt at once
QString qbitKey(const QVariantMap &service)
{
    const QVariantMap s = original(service);
    return s.value(QStringLiteral("id")).toString() + QLatin1Char('|') + s.value(QStringLiteral("url")).toString()
            + QLatin1Char('|') + s.value(QStringLiteral("username")).toString() + QLatin1Char('|')
            + QString::fromLatin1(QCryptographicHash::hash(s.value(QStringLiteral("password")).toString().toUtf8(),
                                                           QCryptographicHash::Sha256).toHex());
}

// How many redirects a request has followed (handleFinished)
const QNetworkRequest::Attribute kRedirectsAttribute = static_cast<QNetworkRequest::Attribute>(QNetworkRequest::User + 52);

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
        for (const char *k : {"message", "error", "errorMessage", "title", "detail"}) {
            const QString s = m.value(QLatin1String(k)).toString();
            if (!s.isEmpty())
                return s;
        }
        // FastAPI (Tankarr) on invalid input (422): {"detail": [{"loc": [...], "msg": "...", "type": "..."}]}
        const QVariantList detail = m.value(QStringLiteral("detail")).toList();
        if (!detail.isEmpty() && detail.first().type() == QVariant::Map) {
            const QString s = detail.first().toMap().value(QStringLiteral("msg")).toString();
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
    m_jar = new QNetworkCookieJar(this);
    m_netGen = MdnsResolver::networkGeneration();
    followNetwork(true);
}

void ApiClient::followNetwork(bool force)
{
    const int gen = MdnsResolver::networkGeneration();
    // A failed session: a fresh manager, but not for every failing request of a burst (at most one per 30 s on the
    // same network). The first manager (constructor) doesn't count.
    if (force && m_nam && gen == m_netGen && m_forcedClock.isValid() && m_forcedClock.elapsed() < 30000)
        return;
    if (force && m_nam)
        m_forcedClock.start();
    if (!force && gen == m_netGen) {
        // Qt can keep "not accessible" after the network came back; it would refuse every request
        if (m_nam->networkAccessible() == QNetworkAccessManager::NotAccessible)
            m_nam->setNetworkAccessible(QNetworkAccessManager::Accessible);
        return;
    }
    const bool changed = m_nam != nullptr;
    const int before = m_netGen;
    m_netGen = gen;
    QNetworkAccessManager *old = m_nam;
    m_nam = new QNetworkAccessManager(this);
    m_nam->setCookieJar(m_jar);
    m_jar->setParent(this);                         // not owned by (and deleted with) one manager
    if (!changed)
        return;
    qWarning() << "Soarr: new network, starting over";
    m_reach.clear();
    const bool networkChanged = !force || gen != before;
    QList<QNetworkReply *> running;
    for (QNetworkReply *r : old->findChildren<QNetworkReply *>())
        if (r->isRunning())
            running << r;
    if (networkChanged) {
        // Still out on the old network (on this manager or one left over from a forced reset): aborted;
        // handleFinished sends what only reads again (NetworkChanged)
        for (const QPointer<QNetworkAccessManager> &o : m_oldNams)
            if (o)
                for (QNetworkReply *r : o->findChildren<QNetworkReply *>())
                    if (r->isRunning())
                        running << r;
        m_oldNams.clear();
        for (QNetworkReply *r : running) {
            r->setProperty("soarrNetworkChanged", true);
            r->abort();
        }
        old->deleteLater();
        return;
    }
    if (running.isEmpty()) {
        old->deleteLater();
        return;
    }
    // Same network: the others finish on the old manager, which goes after the last of them
    m_oldNams << QPointer<QNetworkAccessManager>(old);
    QSharedPointer<int> left(new int(running.size()));
    for (QNetworkReply *r : running)
        connect(r, &QNetworkReply::finished, old, [old, left]() { if (--*left == 0) old->deleteLater(); });
}

void ApiClient::call(const QVariantMap &service, const QString &method, const QString &path,
                     const QVariant &body, const QJSValue &callback, int timeoutMs)
{
    send(service, method, path, normalize(body), callback, timeoutMs, 0);
}

// TMDB (themoviedb.org) for Discover's movie and series lists: not the user's own server (an approved outside
// connection), so only when the user allowed it (Settings) and there is a key; the key never passes through QML. A v4 read access token
// (a long JWT) goes in the Authorization header, a v3 API key in the query.
void ApiClient::sendTmdb(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs,
                         int retried)
{
    followNetwork();
    const QString key = ServiceManager::tmdbKeyIfAllowed();
    if (key.isEmpty()) {
        deliver(callback, false, 0, QVariant(), tr("Online discovery is off (Settings)"));
        return;
    }
    if (!path.startsWith(QLatin1Char('/'))) {               // "@other.host/…" would leave the approved host
        deliver(callback, false, 0, QVariant(), tr("Invalid TMDB path"));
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
    QNetworkReply *reply = m_nam->get(req);
    prepare(reply, svc, timeoutMs);
    connect(reply, &QNetworkReply::finished, this, [=]() {
        handleFinished(reply, svc, method, path, QVariant(), callback, timeoutMs, retried | Rerouted | LoggedIn);
    });
}

// ListenBrainz (listenbrainz.org) for the music lists on Discover: only when the user switched that on
// (Settings); no key, no account, reading only. Approved by Dos (2026-12-09) for exactly this.
void ApiClient::sendListenBrainz(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs,
                                 int retried)
{
    followNetwork();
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
    if (!rest.startsWith(QLatin1Char('/'))) {               // "@other.host/…" would leave the approved host
        deliver(callback, false, 0, QVariant(), tr("Invalid ListenBrainz path"));
        return;
    }
    QString base = QString::fromLocal8Bit(qgetenv("SOARR_LB_URL"));       // tests: the mock server
    if (!base.isEmpty())
        base += labs ? QStringLiteral("/labs") : QStringLiteral("/1");
    else
        base = labs ? QStringLiteral("https://labs.api.listenbrainz.org") : QStringLiteral("https://api.listenbrainz.org/1");
    QNetworkRequest req(QUrl(base + rest));
    req.setRawHeader("Accept", "application/json");          // redirects: handleFinished (same host only)
    req.setRawHeader("User-Agent", "Soarr");
    QVariantMap svc;
    svc.insert(QStringLiteral("type"), QStringLiteral("listenbrainz"));
    QNetworkReply *reply = m_nam->get(req);
    prepare(reply, svc, timeoutMs);
    connect(reply, &QNetworkReply::finished, this, [=]() {
        handleFinished(reply, svc, method, path, QVariant(), callback, timeoutMs, retried | Rerouted | LoggedIn);
    });
}

// Open Library (openlibrary.org) for the book lists on Discover: only when the user switched that on (Settings);
// no key, no account, reading only. Approved by Dos (2026-12-11) for exactly this, covers included (coverBase).
void ApiClient::sendOpenLibrary(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs,
                                int retried)
{
    followNetwork();
    if (!ServiceManager::booksAllowed()) {
        deliver(callback, false, 0, QVariant(), tr("Book discovery is off (Settings)"));
        return;
    }
    if (method.toUpper() != QLatin1String("GET")) {
        deliver(callback, false, 0, QVariant(), tr("Only reading from Open Library"));
        return;
    }
    if (!path.startsWith(QLatin1Char('/'))) {               // "@other.host/…" would leave the approved host
        deliver(callback, false, 0, QVariant(), tr("Invalid Open Library path"));
        return;
    }
    QString base = QString::fromLocal8Bit(qgetenv("SOARR_OL_URL"));       // tests: the mock server
    if (base.isEmpty())
        base = QStringLiteral("https://openlibrary.org");
    QNetworkRequest req(QUrl(base + path));
    req.setRawHeader("Accept", "application/json");          // redirects: handleFinished (same host only)
    req.setRawHeader("User-Agent", "Soarr (Sailfish OS app)");  // Open Library asks clients to name themselves
    QVariantMap svc;
    svc.insert(QStringLiteral("type"), QStringLiteral("openlibrary"));
    QNetworkReply *reply = m_nam->get(req);
    prepare(reply, svc, timeoutMs);
    connect(reply, &QNetworkReply::finished, this, [=]() {
        handleFinished(reply, svc, method, path, QVariant(), callback, timeoutMs, retried | Rerouted | LoggedIn);
    });
}

// ComicVine (comicvine.gamespot.com) for the comic lists on Discover: only when the user switched that on (Settings)
// and entered their own key; reading only. Approved by Dos (2026-12-25) for exactly this, its cover images included.
// path: "/issues/?filter=…" (the API's own resource path); the key and format=json are added here.
void ApiClient::sendComicVine(const QString &method, const QString &path, const QJSValue &callback, int timeoutMs,
                              int retried)
{
    followNetwork();
    if (!ServiceManager::comicsAllowed()) {
        deliver(callback, false, 0, QVariant(), tr("Comic discovery is off (Settings)"));
        return;
    }
    const QString key = ServiceManager::comicVineKeyIfAllowed();
    if (key.isEmpty()) {
        deliver(callback, false, 0, QVariant(), tr("Enter your ComicVine API key (Settings)"));
        return;
    }
    if (method.toUpper() != QLatin1String("GET")) {
        deliver(callback, false, 0, QVariant(), tr("Only reading from ComicVine"));
        return;
    }
    if (!path.startsWith(QLatin1Char('/'))) {               // "@other.host/…" would leave the approved host
        deliver(callback, false, 0, QVariant(), tr("Invalid ComicVine path"));
        return;
    }
    QString base = QString::fromLocal8Bit(qgetenv("SOARR_CV_URL"));       // tests: the mock server
    if (base.isEmpty())
        base = QStringLiteral("https://comicvine.gamespot.com/api");
    QUrl url(base + path);
    QUrlQuery q(url.query());
    q.addQueryItem(QStringLiteral("api_key"), key);
    q.addQueryItem(QStringLiteral("format"), QStringLiteral("json"));
    url.setQuery(q);
    QNetworkRequest req(url);
    req.setRawHeader("Accept", "application/json");
    req.setRawHeader("User-Agent", "Soarr (Sailfish OS app)");   // ComicVine refuses clients without a name
    QVariantMap svc;
    svc.insert(QStringLiteral("type"), QStringLiteral("comicvine"));
    QNetworkReply *reply = m_nam->get(req);
    prepare(reply, svc, timeoutMs);
    connect(reply, &QNetworkReply::finished, this, [=]() {
        handleFinished(reply, svc, method, path, QVariant(), callback, timeoutMs, retried | Rerouted | LoggedIn);
    });
}

// AniList (graphql.anilist.co) for the manga lists on Discover: only when the user switched that on (Settings); no
// key, no account. Reading only: a GraphQL query (a "mutation" is refused). Approved by Dos (2026-12-27) for exactly
// this, its covers (s4.anilist.co) included. body: {query, variables}
void ApiClient::sendAniList(const QVariant &body, const QJSValue &callback, int timeoutMs, int retried)
{
    followNetwork();
    if (!ServiceManager::mangaAllowed()) {
        deliver(callback, false, 0, QVariant(), tr("Manga discovery is off (Settings)"));
        return;
    }
    const QVariantMap b = plain(body).toMap();
    const QString query = b.value(QStringLiteral("query")).toString();
    if (query.trimmed().isEmpty() || query.contains(QLatin1String("mutation"), Qt::CaseInsensitive)) {
        deliver(callback, false, 0, QVariant(), tr("Only reading from AniList"));
        return;
    }
    QString base = QString::fromLocal8Bit(qgetenv("SOARR_AL_URL"));       // tests: the mock server
    if (base.isEmpty())
        base = QStringLiteral("https://graphql.anilist.co");
    QNetworkRequest req{QUrl(base)};
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setRawHeader("Accept", "application/json");
    req.setRawHeader("User-Agent", "Soarr (Sailfish OS app)");
    QVariantMap out;
    out.insert(QStringLiteral("query"), query);
    out.insert(QStringLiteral("variables"), plain(b.value(QStringLiteral("variables"))));
    QVariantMap svc;
    svc.insert(QStringLiteral("type"), QStringLiteral("anilist"));
    QNetworkReply *reply = m_nam->post(req, QJsonDocument::fromVariant(out).toJson(QJsonDocument::Compact));
    prepare(reply, svc, timeoutMs);
    connect(reply, &QNetworkReply::finished, this, [=]() {
        handleFinished(reply, svc, QStringLiteral("POST"), QString(), body, callback, timeoutMs, retried | Rerouted | LoggedIn);
    });
}

// Where book covers come from: Open Library's cover host, only while book discovery is on (else "")
QString ApiClient::coverBase() const
{
    if (!ServiceManager::booksAllowed())
        return QString();
    const QString test = QString::fromLocal8Bit(qgetenv("SOARR_OL_COVERS"));   // tests: the mock server
    return test.isEmpty() ? QStringLiteral("https://covers.openlibrary.org") : test;
}

void ApiClient::send(const QVariantMap &service, const QString &methodIn, const QString &path,
                     const QVariant &body, const QJSValue &callback, int timeoutMs, int retried)
{
    followNetwork();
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
        sendTmdb(methodIn, path, callback, timeoutMs, retried);
        return;
    }
    if (type == QLatin1String("listenbrainz")) {
        sendListenBrainz(methodIn, path, callback, timeoutMs, retried);
        return;
    }
    if (type == QLatin1String("comicvine")) {
        sendComicVine(methodIn, path, callback, timeoutMs, retried);
        return;
    }
    if (type == QLatin1String("anilist")) {
        sendAniList(body, callback, timeoutMs, retried);
        return;
    }
    if (type == QLatin1String("openlibrary")) {
        sendOpenLibrary(methodIn, path, callback, timeoutMs, retried);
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

    // Redirects aren't followed by Qt (it would take the API key and login to any host): handleFinished
    // follows them on the same server only
    QNetworkRequest req;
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
    } else if (type == QLatin1String("transmission")) {
        // RPC {method, arguments}; a torrent file {metainfo: {__upload: file}} goes as its content, base64.
        // The session code it handed out last goes along (a 409 answer brings a new one: handleFinished).
        url = QUrl(base + QStringLiteral("/transmission/rpc"));
        QVariantMap rpc = plain(body).toMap();
        QVariantMap args = plain(rpc.value(QStringLiteral("arguments"))).toMap();
        const QVariantMap meta = plain(args.value(QStringLiteral("metainfo"))).toMap();
        if (meta.contains(QStringLiteral("__upload"))) {
            QByteArray bytes;
            QString error;
            if (!uploadBytes(plain(meta.value(QStringLiteral("__upload"))).toMap(), &bytes, &error)) {
                deliver(callback, false, 0, QVariant(), error);
                return;
            }
            args.insert(QStringLiteral("metainfo"), QString::fromLatin1(bytes.toBase64()));
        }
        rpc.insert(QStringLiteral("arguments"), args);
        payload = QJsonDocument::fromVariant(rpc).toJson(QJsonDocument::Compact);
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
        method = QStringLiteral("POST");
        if (!user.isEmpty())
            req.setRawHeader("Authorization", basicAuth(user, pass));
        const QByteArray sid = m_trSessions.value(base);
        if (!sid.isEmpty())
            req.setRawHeader("X-Transmission-Session-Id", sid);
    } else if (type == QLatin1String("proxmox")) {
        // Proxmox VE: /api2/json + path; the API token ("user@realm!name=secret") in the Authorization header.
        // Actions are POSTs without a body (form-encoded, as Proxmox wants it)
        url = QUrl(base + QStringLiteral("/api2/json") + path);
        if (!apiKey.isEmpty())
            req.setRawHeader("Authorization", "PVEAPIToken=" + apiKey.toUtf8());
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
        payload = formEncode(plain(body).toMap());
    } else if (type == QLatin1String("unraid")) {
        // Unraid 7 API: GraphQL at /graphql, {query, variables}; the key in x-api-key
        url = QUrl(base + QStringLiteral("/graphql"));
        req.setRawHeader("x-api-key", apiKey.toUtf8());
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
        payload = QJsonDocument::fromVariant(plain(body)).toJson(QJsonDocument::Compact);
        method = QStringLiteral("POST");
    } else if (type == QLatin1String("tautulli")) {
        // /api/v2?apikey=…&cmd=… (the key in the query, as Tautulli wants it; errors hide queries: safeError)
        url = QUrl(base + QStringLiteral("/api/v2"));
        QUrlQuery q(path.startsWith(QLatin1Char('?')) ? path.mid(1) : path);
        q.addQueryItem(QStringLiteral("apikey"), apiKey);
        url.setQuery(q);
        if (!user.isEmpty())
            req.setRawHeader("Authorization", basicAuth(user, pass));
    } else if (type == QLatin1String("newznab")) {
        // Newznab / Torznab: <address>/api?t=…&apikey=… (unless the address ends with /api already; Prowlarr's
        // and Jackett's feeds end with /api). An answer is XML (newznabAnswer)
        url = QUrl(base.endsWith(QLatin1String("/api")) ? base : base + QStringLiteral("/api"));
        QUrlQuery q(path.startsWith(QLatin1Char('?')) ? path.mid(1) : path);
        if (!apiKey.isEmpty())
            q.addQueryItem(QStringLiteral("apikey"), apiKey);
        url.setQuery(q);
        req.setRawHeader("Accept", "application/rss+xml, application/xml, text/xml");
        if (!user.isEmpty())
            req.setRawHeader("Authorization", basicAuth(user, pass));
    } else if (type == QLatin1String("jackett")) {
        // Jackett: its search takes the key in the query (apikey=); the rest of its API wants the web
        // interface's session cookie (jackettLogin, with the admin password when one is set)
        url = QUrl(base + path);
        QUrlQuery q(url.query());
        if (!apiKey.isEmpty() && !q.hasQueryItem(QStringLiteral("apikey")))
            q.addQueryItem(QStringLiteral("apikey"), apiKey);
        url.setQuery(q);
        if (isStructured(body))
            payload = QJsonDocument::fromVariant(body).toJson(QJsonDocument::Compact);
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    } else if (type == QLatin1String("mylar3")) {
        // Mylar3: /api?apikey=…&cmd=… (Headphones' API); actions are GETs too (safeToRepeat)
        url = QUrl(base + QStringLiteral("/api"));
        QUrlQuery q(path.startsWith(QLatin1Char('?')) ? path.mid(1) : path);
        q.addQueryItem(QStringLiteral("apikey"), apiKey);
        url.setQuery(q);
        if (!user.isEmpty())
            req.setRawHeader("Authorization", basicAuth(user, pass));
    } else if (type == QLatin1String("tankarr")) {
        // Tankarr: its own API under /api, the key in X-Api-Key (it refuses one in the query)
        url = QUrl(base + path);
        if (!apiKey.isEmpty())
            req.setRawHeader("X-Api-Key", apiKey.toUtf8());
        if (isStructured(body))
            payload = QJsonDocument::fromVariant(body).toJson(QJsonDocument::Compact);
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    } else if (type == QLatin1String("tracearr")) {
        // Tracearr's public API: the key (trr_pub_…) as a bearer token
        url = QUrl(base + path);
        if (!apiKey.isEmpty())
            req.setRawHeader("Authorization", "Bearer " + apiKey.toUtf8());
        if (isStructured(body))
            payload = QJsonDocument::fromVariant(body).toJson(QJsonDocument::Compact);
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    } else if (type == QLatin1String("rtorrent")) {
        // XML-RPC: {method, params} as a methodCall to <address>/RPC2 (unless the address ends with it already);
        // basic auth when set (ruTorrent / web server in front)
        url = QUrl(base.endsWith(QLatin1String("/RPC2"), Qt::CaseInsensitive) ? base : base + QStringLiteral("/RPC2"));
        const QVariantMap rpc = plain(body).toMap();
        QString error;
        payload = xmlRpcCall(rpc.value(QStringLiteral("method")).toString(),
                             plain(rpc.value(QStringLiteral("params"))).toList(), &error);
        if (payload.isEmpty()) {
            deliver(callback, false, 0, QVariant(), error);
            return;
        }
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("text/xml"));
        req.setRawHeader("Accept", "text/xml");
        method = QStringLiteral("POST");
        if (!user.isEmpty())
            req.setRawHeader("Authorization", basicAuth(user, pass));
    } else if (type == QLatin1String("deluge")) {
        // JSON-RPC {method, params, id}; a parameter {__upload: file} goes as the file's content, base64
        // (core.add_torrent_file). The login is a session cookie (delugeLogin).
        url = QUrl(base + QStringLiteral("/json"));
        QVariantMap rpc = plain(body).toMap();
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
        reply = m_nam->post(req, multi);
        multi->setParent(reply);
    } else if (method == QLatin1String("GET")) {
        reply = m_nam->get(req);
    } else if (method == QLatin1String("POST")) {
        reply = m_nam->post(req, payload);
    } else if (method == QLatin1String("PUT")) {
        reply = m_nam->put(req, payload);
    } else if (method == QLatin1String("DELETE") && payload.isEmpty()) {
        reply = m_nam->deleteResource(req);
    } else {
        QBuffer *buf = new QBuffer;
        buf->setData(payload);
        buf->open(QIODevice::ReadOnly);
        reply = m_nam->sendCustomRequest(req, method.toUtf8(), buf);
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
                               int timeoutMs, int retried)
{
    reply->deleteLater();
    const QString type = service.value(QStringLiteral("type")).toString();
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QByteArray raw = reply->readAll();

    // Aborted because the phone changed networks (followNetwork): once more on the new network if it only reads;
    // a change (add, grab, delete) may have reached the server already, so that is reported, not repeated.
    // Never counted as "unreachable" (nothing timed out, and home may well answer on the new network).
    const bool repeatable = safeToRepeat(type, method, path, body);
    if (reply->property("soarrNetworkChanged").toBool()) {
        if (repeatable && !(retried & NetworkChanged))
            send(original(service), method, path, body, callback, timeoutMs, (retried & ~Rerouted) | NetworkChanged);
        else
            deliver(callback, false, 0, QVariant(), repeatable
                    ? tr("The network changed; try again")
                    : tr("The network changed while this was sent; check whether it went through"));
        return;
    }
    // Qt's network session failed (it can stay so after a network change): a fresh manager, then once more.
    // Nothing was sent then, so a change can be repeated too.
    if (reply->error() == QNetworkReply::NetworkSessionFailedError && !(retried & NetworkChanged)) {
        followNetwork(true);
        send(service, method, path, body, callback, timeoutMs, retried | NetworkChanged);
        return;
    }

    // The home address didn't connect (or the name didn't resolve) and there is an outside address: note that
    // we're away and send it there once. Not after a long (search) timeout: that would only double the wait.
    const QNetworkReply::NetworkError failure = reply->error();
    // Refused / no such host: it never got there. Timeouts and dropped networks: it may have, so only a request
    // that just reads is sent again (a delete or grab could otherwise happen twice).
    const bool neverSent = failure == QNetworkReply::ConnectionRefusedError || failure == QNetworkReply::HostNotFoundError
            || failure == QNetworkReply::NetworkSessionFailedError;
    const bool maybeSent = failure == QNetworkReply::TimeoutError || failure == QNetworkReply::UnknownNetworkError
            || failure == QNetworkReply::TemporaryNetworkFailureError
            || (failure == QNetworkReply::OperationCanceledError && timeoutMs <= 30000);
    const bool unreachable = status == 0 && (neverSent || (maybeSent && repeatable));
    if (unreachable && !(retried & Rerouted) && !ServiceManager::outsideBase(service).isEmpty()) {
        markAway(reachKey(service));
        send(viaOutside(service), method, path, body, callback, timeoutMs, retried | Rerouted);
        return;
    }

    // A .local address that doesn't connect (the remembered home address on another network that uses the
    // same range, or the server moved): forget it and go the normal way once (lookup, then outside address).
    const QString orig = reply->request().attribute(MdnsResolver::OriginalHostAttribute).toString();
    const QNetworkReply::NetworkError e = reply->error();
    // A change only when it surely never arrived (refused, no such host); a dropped network may have delivered it.
    if (!orig.isEmpty() && !(retried & Rerouted) && status == 0
            && (e == QNetworkReply::ConnectionRefusedError || e == QNetworkReply::HostNotFoundError
                || (repeatable && (e == QNetworkReply::UnknownNetworkError
                                   || e == QNetworkReply::TemporaryNetworkFailureError)))) {
        MdnsResolver::forget(orig);
        send(service, method, path, body, callback, timeoutMs, retried | Rerouted);
        return;
    }

    // No username yet (just added, its login not entered): no login attempt. Failed logins count towards
    // qBittorrent's ban (5 by default), and the overview polls every service.
    if (type == QLatin1String("qbittorrent") && (status == 401 || status == 403)
            && service.value(QStringLiteral("username")).toString().isEmpty()) {
        deliver(callback, false, status, QVariant(), tr("qBittorrent needs a username and password (edit the service)"));
        return;
    }
    // Jackett: a search (…/results…) goes by the API key alone; 401 there is a wrong key
    if (type == QLatin1String("jackett") && status == 401 && path.contains(QLatin1String("/results"))) {
        deliver(callback, false, 401, QVariant(), tr("Wrong API key (see the top of Jackett's page)"));
        return;
    }
    // Jackett: its API sends a request without a session to the login page (302) or answers 401: log in
    // (the admin password, or none), then once more
    if (type == QLatin1String("jackett") && !(retried & LoggedIn)
            && (status == 401 || ((status == 301 || status == 302)
                                  && QString::fromUtf8(reply->rawHeader("Location")).contains(QLatin1String("/UI/Login"))))) {
        qbitLoginShared(service, [=](bool lok, const QString &lerr) {
            if (lok)
                send(service, method, path, body, callback, timeoutMs, retried | LoggedIn);
            else
                deliver(callback, false, status, QVariant(), lerr);
        });
        return;
    }
    // Still refused after logging in: Jackett answers a wrong password with the same redirect as a right one
    if (type == QLatin1String("jackett") && (status == 401 || ((status == 301 || status == 302)
            && QString::fromUtf8(reply->rawHeader("Location")).contains(QLatin1String("/UI/Login"))))) {
        deliver(callback, false, 401, QVariant(), tr("Jackett login failed (check the admin password)"));
        return;
    }
    // A redirect: followed only on the same server (http → https, a path with a slash), at most 3 times, and only
    // for requests without a body (that one isn't kept); anything else is reported. Qt would follow it anywhere
    // and send the API key and login along.
    if (status >= 300 && status < 400 && status != 304) {
        const QUrl target = reply->url().resolved(QUrl(QString::fromUtf8(reply->rawHeader("Location"))));
        const QString origHost = reply->request().attribute(MdnsResolver::OriginalHostAttribute).toString();
        const bool sameHost = !target.host().isEmpty()
                && (target.host().compare(reply->url().host(), Qt::CaseInsensitive) == 0
                    || (!origHost.isEmpty() && target.host().compare(origHost, Qt::CaseInsensitive) == 0));
        const bool downgrade = reply->url().scheme() == QLatin1String("https") && target.scheme() != QLatin1String("https");
        const int hops = reply->request().attribute(kRedirectsAttribute).toInt();
        const bool withBody = method != QLatin1String("GET") && method != QLatin1String("DELETE") && status != 303;
        if (!sameHost || downgrade) {
            deliver(callback, false, status, QVariant(),
                    tr("The server sends Soarr on to %1: enter that address in the service instead")
                    .arg(target.toString(QUrl::RemoveUserInfo | QUrl::RemoveQuery)));
            return;
        }
        if (hops >= 3 || withBody) {
            deliver(callback, false, status, QVariant(),
                    tr("The server moved this address to %1: enter that address in the service instead")
                    .arg(target.toString(QUrl::RemoveUserInfo | QUrl::RemoveQuery)));
            return;
        }
        QNetworkRequest next = reply->request();
        next.setUrl(target);
        next.setAttribute(kRedirectsAttribute, hops + 1);
        if (!origHost.isEmpty() && target.host().compare(origHost, Qt::CaseInsensitive) == 0) {
            next.setAttribute(MdnsResolver::OriginalHostAttribute, QVariant());
            next.setRawHeader("Host", QByteArray());
            if (!MdnsResolver::rewrite(next)) {
                deliver(callback, false, 0, QVariant(), tr("%1 not found on the local network (mDNS)").arg(origHost));
                return;
            }
        } else if (!origHost.isEmpty()) {
            const int port = target.port(-1);
            next.setRawHeader("Host", (port > 0 ? origHost + QLatin1Char(':') + QString::number(port) : origHost).toUtf8());
        }
        const QString nextMethod = method == QLatin1String("DELETE") && status != 303 ? method : QStringLiteral("GET");
        QNetworkReply *again = nextMethod == QLatin1String("DELETE") ? m_nam->deleteResource(next) : m_nam->get(next);
        prepare(again, service, timeoutMs);
        connect(again, &QNetworkReply::finished, this, [=]() {
            handleFinished(again, service, nextMethod, path, body, callback, timeoutMs, retried);
        });
        return;
    }

    // Transmission: a missing or old session code. The answer carries the new one: keep it, send once more.
    if (type == QLatin1String("transmission") && status == 409 && !(retried & SessionId)) {
        const QByteArray sid = reply->rawHeader("X-Transmission-Session-Id");
        if (!sid.isEmpty()) {
            m_trSessions.insert(baseUrl(service), sid);
            send(service, method, path, body, callback, timeoutMs, retried | SessionId);
            return;
        }
    }

    if (type == QLatin1String("qbittorrent") && (status == 401 || status == 403) && !(retried & LoggedIn)) {
        qbitLoginShared(service, [=](bool ok, const QString &err) {
            if (ok)
                send(service, method, path, body, callback, timeoutMs, retried | LoggedIn);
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
    } else if (type == QLatin1String("comicvine") && data.type() == QVariant::Map
               && data.toMap().contains(QStringLiteral("status_code"))
               && data.toMap().value(QStringLiteral("status_code")).toInt() != 1) {
        // {error: "Invalid API Key" / "Rate limit exceeded…", status_code: 100 / 107 …} (also with HTTP 200)
        ok = false;
        error = QStringLiteral("ComicVine: ") + data.toMap().value(QStringLiteral("error")).toString();
    } else if (type == QLatin1String("anilist") && data.type() == QVariant::Map
               && data.toMap().value(QStringLiteral("errors")).type() == QVariant::List
               && !data.toMap().value(QStringLiteral("errors")).toList().isEmpty()) {
        // {errors: [{message, status}], data: null} (also with HTTP 200; 429 when too many requests)
        ok = false;
        error = QStringLiteral("AniList: ") + data.toMap().value(QStringLiteral("errors")).toList().first().toMap()
                .value(QStringLiteral("message")).toString();
    } else if (ok && type == QLatin1String("anilist") && data.type() == QVariant::Map) {
        data = data.toMap().value(QStringLiteral("data"));
    } else if (ok && type == QLatin1String("comicvine") && data.type() == QVariant::Map) {
        data = data.toMap().value(QStringLiteral("results"));      // {error: "OK", status_code: 1, results}
    } else if (ok && (type == QLatin1String("listenbrainz") || type == QLatin1String("openlibrary"))
               && data.type() == QVariant::String) {
        // A web page instead of data: ListenBrainz at times answers every app with a browser check (HTTP 200)
        ok = false;
        error = type == QLatin1String("listenbrainz")
            ? tr("ListenBrainz sent a web page instead of the list (it may be checking for browsers). Try again later.")
            : tr("Open Library sent a web page instead of the list. Try again later.");
    } else if (type == QLatin1String("unraid") && data.type() == QVariant::Map
               && data.toMap().value(QStringLiteral("errors")).type() == QVariant::List
               && !data.toMap().value(QStringLiteral("errors")).toList().isEmpty()) {
        // GraphQL: {errors: [{message}]} (also with HTTP 200, and with a partial data)
        ok = false;
        error = data.toMap().value(QStringLiteral("errors")).toList().first().toMap().value(QStringLiteral("message")).toString();
    } else if (ok && type == QLatin1String("unraid")) {
        data = data.toMap().value(QStringLiteral("data"));
    } else if (ok && type == QLatin1String("proxmox")) {
        data = data.toMap().value(QStringLiteral("data"));       // {data: …}
    } else if (ok && type == QLatin1String("mylar3") && data.type() == QVariant::Map
               && data.toMap().value(QStringLiteral("success")).type() == QVariant::Bool
               && !data.toMap().value(QStringLiteral("success")).toBool()) {
        // {success: false, error: {code, message}} with HTTP 200 (API off, wrong key, missing parameter)
        ok = false;
        error = data.toMap().value(QStringLiteral("error")).toMap().value(QStringLiteral("message")).toString();
        if (error.isEmpty())
            error = tr("Mylar3 said no");
    } else if (ok && type == QLatin1String("mylar3") && data.type() == QVariant::String
               && QString::fromUtf8(raw).trimmed().startsWith(QLatin1Char('<'))) {
        // An HTML page (its error page, e.g. a search without a ComicVine key, or a login page)
        ok = false;
        error = tr("Mylar3 couldn't do this (is its ComicVine API key set?)");
    } else if (ok && type == QLatin1String("rtorrent")) {
        data = xmlRpcAnswer(raw, &ok, &error);
    } else if (type == QLatin1String("newznab") && (ok || raw.contains("<error"))) {
        // Also an error answer: indexers send <error code description/> with HTTP 200 or 4xx
        data = newznabAnswer(raw, &ok, &error);
    } else if (ok && type == QLatin1String("transmission")) {
        // {result: "success" or what went wrong, arguments}
        const QVariantMap m = data.toMap();
        const QString result = m.value(QStringLiteral("result")).toString();
        if (result == QLatin1String("success")) {
            data = m.value(QStringLiteral("arguments"));
        } else {
            ok = false;
            error = result.isEmpty() ? tr("Unexpected answer (is this address the service's own?)") : result;
        }
    } else if (ok && type == QLatin1String("deluge")) {
        // {result, error: null or {message, code}}; code 1: not logged in (yet, or the session ran out)
        const QVariantMap m = data.toMap();
        const QVariant e = m.value(QStringLiteral("error"));
        if (!m.contains(QStringLiteral("result")) && !m.contains(QStringLiteral("error"))) {
            ok = false;
            error = tr("Unexpected answer (is this address the service's own?)");
        } else if (e.isValid() && !e.isNull()) {
            const QVariantMap em = e.toMap();
            if (em.value(QStringLiteral("code")).toInt() == 1 && !(retried & LoggedIn)) {
                if (service.value(QStringLiteral("password")).toString().isEmpty()) {
                    deliver(callback, false, status, QVariant(), tr("Deluge needs its password (edit the service)"));
                    return;
                }
                qbitLoginShared(service, [=](bool lok, const QString &lerr) {
                    if (lok)
                        send(service, method, path, body, callback, timeoutMs, retried | LoggedIn);
                    else
                        deliver(callback, false, status, QVariant(), lerr);
                });
                return;
            }
            ok = false;
            error = em.value(QStringLiteral("message")).toString();
        } else {
            data = m.value(QStringLiteral("result"));
        }
    }

    if (!ok && error.isEmpty()) {
        QString fallback = safeError(reply->errorString());
        if (type == QLatin1String("transmission") && status == 401)
            fallback = service.value(QStringLiteral("username")).toString().isEmpty()
                    ? tr("Transmission needs a username and password (edit the service)")
                    : tr("Transmission login failed (check username / password)");
        else if (status == 401 || status == 403)
            fallback = tr("Unauthorized (check API key / credentials)");
        else if (type == QLatin1String("mylar3") && (status == 408 || status == 503))
            fallback = tr("Mylar3 is busy, try again in a moment");      // its web server ran out of free threads
        else if (type == QLatin1String("mylar3") && status == 500)
            // Its error page names the code that failed: a ComicVine search (no key) or something else
            fallback = raw.contains("findComic") || raw.contains("comicvine") || raw.contains("ComicVine")
                    ? tr("Mylar3 couldn't do this (is its ComicVine API key set?)")
                    : tr("Mylar3 ran into an error (see its log)");
        else if (reply->error() == QNetworkReply::OperationCanceledError)
            fallback = tr("Request timed out");
        // Nothing answered at the outside address either (it is tried after home): most often the VPN is off
        if (status == 0 && service.contains(QStringLiteral("__home"))
                && (neverSent || maybeSent || failure == QNetworkReply::OperationCanceledError)) {
            deliver(callback, false, 0, data, tr("Not reachable at home or outside: is your VPN on?"));
            return;
        }
        if (type == QLatin1String("tmdb") && data.toMap().contains(QStringLiteral("status_message")))
            fallback = QStringLiteral("TMDB: ") + data.toMap().value(QStringLiteral("status_message")).toString();
        // Mylar3 busy: its answer is only "Request Timeout"; the plain message says more
        // Tankarr's 401 says only "Not authenticated": Soarr's own text points at the key
        error = (type == QLatin1String("mylar3") && (status == 408 || status == 503))
                || (type == QLatin1String("tankarr") && status == 401) ? fallback : extractError(data, fallback);
    }

    deliver(callback, ok, status, data, error);
}

void ApiClient::qbitLoginShared(const QVariantMap &service, std::function<void(bool, QString)> done)
{
    const QString key = qbitKey(service);
    const auto refused = m_qbitRefused.constFind(key);
    if (refused != m_qbitRefused.constEnd()
            && QDateTime::currentMSecsSinceEpoch() - refused.value().first < 10 * 60 * 1000) {
        done(false, refused.value().second);
        return;
    }
    QList<std::function<void(bool, QString)> > &waiting = m_qbitWaiting[key];
    waiting << done;
    if (waiting.size() > 1)
        return;                                     // a login for this service is already out
    const QString loginType = service.value(QStringLiteral("type")).toString();
    auto login = loginType == QLatin1String("deluge") ? &ApiClient::delugeLogin
               : loginType == QLatin1String("jackett") ? &ApiClient::jackettLogin : &ApiClient::qbitLogin;
    (this->*login)(service, [this, key](bool ok, const QString &err) {
        if (ok)
            m_qbitRefused.remove(key);
        const QList<std::function<void(bool, QString)> > all = m_qbitWaiting.take(key);
        for (const auto &f : all)
            f(ok, err);
    });
}

void ApiClient::qbitLogin(const QVariantMap &service, std::function<void(bool, QString)> done)
{
    followNetwork();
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

    QNetworkReply *reply = m_nam->post(req, formEncode(form));
    prepare(reply, service, 20000);
    connect(reply, &QNetworkReply::finished, this, [this, reply, service, done]() {
        reply->deleteLater();
        if (reply->property("soarrNetworkChanged").toBool()) {     // aborted by a network change: log in again there
            qbitLogin(original(service), done);
            return;
        }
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
                err = safeError(reply->errorString());
            if (raw == "Fails." || status == 401 || status == 403)
                m_qbitRefused.insert(qbitKey(service), qMakePair(QDateTime::currentMSecsSinceEpoch(), err));
        }
        done(ok, err);
    });
}

void ApiClient::delugeLogin(const QVariantMap &service, std::function<void(bool, QString)> done)
{
    followNetwork();
    switch (route(service, [=]() { delugeLogin(service, done); })) {
    case Wait:
        return;
    case Outside:
        delugeLogin(viaOutside(service), done);
        return;
    case Primary:
        break;
    }

    const QString base = baseUrl(service);
    QNetworkRequest req(QUrl(base + QStringLiteral("/json")));
    if (!MdnsResolver::rewrite(req)) {
        const QString host = req.url().host();
        const QVariantMap outside = viaOutside(service);
        if (!outside.isEmpty() && MdnsResolver::missingRecently(host)) {
            delugeLogin(outside, done);
            return;
        }
        m_mdns.resolve(host, [=](const QString &ip) {
            if (!ip.isEmpty())
                delugeLogin(service, done);
            else if (!outside.isEmpty())
                delugeLogin(outside, done);
            else
                done(false, tr("%1 not found on the local network (mDNS)").arg(host));
        });
        return;
    }
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setRawHeader("Accept", "application/json");

    QVariantMap rpc;
    rpc.insert(QStringLiteral("method"), QStringLiteral("auth.login"));
    rpc.insert(QStringLiteral("params"), QVariantList() << service.value(QStringLiteral("password")));
    rpc.insert(QStringLiteral("id"), 1);

    QNetworkReply *reply = m_nam->post(req, QJsonDocument::fromVariant(rpc).toJson(QJsonDocument::Compact));
    prepare(reply, service, 20000);
    connect(reply, &QNetworkReply::finished, this, [this, reply, service, done]() {
        reply->deleteLater();
        if (reply->property("soarrNetworkChanged").toBool()) {     // aborted by a network change: log in again there
            delugeLogin(original(service), done);
            return;
        }
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QVariantMap m = QJsonDocument::fromJson(reply->readAll()).toVariant().toMap();
        // {result: true} logged in; {result: false} wrong password
        const bool answered = reply->error() == QNetworkReply::NoError && status == 200 && m.contains(QStringLiteral("result"));
        const bool ok = answered && m.value(QStringLiteral("result")).toBool();
        QString err;
        if (!ok) {
            err = answered ? tr("Deluge login failed (check the password)") : safeError(reply->errorString());
            if (answered)
                m_qbitRefused.insert(qbitKey(service), qMakePair(QDateTime::currentMSecsSinceEpoch(), err));
        }
        done(ok, err);
    });
}

void ApiClient::jackettLogin(const QVariantMap &service, std::function<void(bool, QString)> done)
{
    followNetwork();
    switch (route(service, [=]() { jackettLogin(service, done); })) {
    case Wait:
        return;
    case Outside:
        jackettLogin(viaOutside(service), done);
        return;
    case Primary:
        break;
    }

    const QString base = baseUrl(service);
    QNetworkRequest req(QUrl(base + QStringLiteral("/UI/Dashboard")));
    if (!MdnsResolver::rewrite(req)) {
        const QString host = req.url().host();
        const QVariantMap outside = viaOutside(service);
        if (!outside.isEmpty() && MdnsResolver::missingRecently(host)) {
            jackettLogin(outside, done);
            return;
        }
        m_mdns.resolve(host, [=](const QString &ip) {
            if (!ip.isEmpty())
                jackettLogin(service, done);
            else if (!outside.isEmpty())
                jackettLogin(outside, done);
            else
                done(false, tr("%1 not found on the local network (mDNS)").arg(host));
        });
        return;
    }
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));

    // The login form: its admin password (empty when none is set); the session cookie goes into the jar
    QVariantMap form;
    form.insert(QStringLiteral("password"), service.value(QStringLiteral("password")).toString());
    QNetworkReply *reply = m_nam->post(req, formEncode(form));
    prepare(reply, service, 20000);
    connect(reply, &QNetworkReply::finished, this, [this, reply, service, done]() {
        reply->deleteLater();
        if (reply->property("soarrNetworkChanged").toBool()) {     // aborted by a network change: log in again there
            jackettLogin(original(service), done);
            return;
        }
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        reply->readAll();
        // Logged in: 302 to the dashboard. A wrong password: 302 back to the login page (or the page itself)
        const QString to = QString::fromUtf8(reply->rawHeader("Location"));
        const bool answered = status == 200 || status == 301 || status == 302;
        const bool ok = (status == 301 || status == 302) && !to.contains(QLatin1String("/UI/Login"));
        QString err;
        if (!ok) {
            err = answered ? tr("Jackett login failed (check the admin password)") : safeError(reply->errorString());
            if (answered)
                m_qbitRefused.insert(qbitKey(service), qMakePair(QDateTime::currentMSecsSinceEpoch(), err));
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
    const int gen = m_netGen;
    if (!MdnsResolver::isMdnsHost(host)) {
        probe(key, host, port, gen);
        return;
    }
    m_mdns.resolve(host, [=](const QString &ip) {
        if (ip.isEmpty())
            checked(key, false, gen);
        else if (MdnsResolver::onLocalNetwork(ip))
            checked(key, true, gen);
        else
            probe(key, ip, port, gen);
    });
}

void ApiClient::probe(const QString &key, const QString &host, quint16 port, int gen)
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
        checked(key, ok, gen);
    };
    connect(socket, &QTcpSocket::connected, this, [=]() { finish(true); });
    connect(socket, static_cast<void (QAbstractSocket::*)(QAbstractSocket::SocketError)>(&QAbstractSocket::error),
            this, [=](QAbstractSocket::SocketError) { finish(false); });
    connect(timer, &QTimer::timeout, this, [=]() { finish(false); });
    timer->start(kProbeMs);
    socket->connectToHost(host, port);
}

void ApiClient::checked(const QString &key, bool home, int gen)
{
    if (gen != m_netGen)
        ;                                                   // from the old network: decides nothing
    else if (home)
        m_reach.insert(key, qMakePair(true, now()));
    else
        markAway(key);
    const QList<std::function<void()> > waiters = m_checks.take(key);
    for (const auto &w : waiters)
        w();
}

bool ApiClient::isMac(const QString &mac) const
{
    static const QRegularExpression re(QStringLiteral("^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$"));
    return re.match(mac.trimmed()).hasMatch();
}

bool ApiClient::wakeOnLan(const QString &mac) const
{
    if (!isMac(mac))
        return false;
    const QByteArray hw = QByteArray::fromHex(mac.trimmed().remove(QLatin1Char(':')).remove(QLatin1Char('-')).toLatin1());
    QByteArray packet(6, char(0xff));
    for (int i = 0; i < 16; ++i)
        packet += hw;
    const QByteArray portEnv = qgetenv("SOARR_WOL_PORT");
    const quint16 port = portEnv.isEmpty() ? 9 : quint16(portEnv.toUInt());
    QUdpSocket sock;
    QList<QHostAddress> targets;
    const QByteArray testTarget = qgetenv("SOARR_WOL_TARGET");      // the tests: only there, nothing on the network
    if (!testTarget.isEmpty())
        targets << QHostAddress(QString::fromLatin1(testTarget));
    else
        targets << QHostAddress(QHostAddress::Broadcast);
    for (const QNetworkInterface &nif : testTarget.isEmpty() ? QNetworkInterface::allInterfaces() : QList<QNetworkInterface>()) {
        if (!(nif.flags() & QNetworkInterface::IsUp) || !(nif.flags() & QNetworkInterface::CanBroadcast))
            continue;
        for (const QNetworkAddressEntry &e : nif.addressEntries())
            if (e.ip().protocol() == QAbstractSocket::IPv4Protocol && !e.broadcast().isNull() && !targets.contains(e.broadcast()))
                targets << e.broadcast();
    }
    bool sent = false;
    for (const QHostAddress &t : targets)
        sent = sock.writeDatagram(packet, t, port) == packet.size() || sent;
    return sent;
}
