#include "servicemanager.h"
#include "secretstore.h"

#include <QCryptographicHash>
#include <QCoreApplication>
#include <QDateTime>
#include <QJsonObject>
#include <QMetaObject>
#include <QDebug>
#include <QJSValue>
#include <QJSEngine>
#include <QJsonDocument>
#include <QDir>
#include <QFileInfo>
#include <QFile>
#include <QRegularExpression>
#include <QRunnable>
#include <QSaveFile>
#include <QMutex>
#include <QMutexLocker>
#include <QSet>
#include <QSettings>
#include <QStandardPaths>
#include <QUrl>
#include <QUuid>

namespace {
QMutex g_hostMutex;
QSet<QString> g_insecureHosts;

QVariantMap typeEntry(const char *type, const char *label, const char *category,
                      const char *auth, const char *example)
{
    QVariantMap m;
    m.insert(QStringLiteral("type"), QString::fromLatin1(type));
    m.insert(QStringLiteral("label"), QString::fromLatin1(label));
    m.insert(QStringLiteral("category"), QString::fromLatin1(category));
    m.insert(QStringLiteral("auth"), QString::fromLatin1(auth)); // apikey | userpass | none (other services)
    m.insert(QStringLiteral("example"), QString::fromLatin1(example));
    return m;
}

QString settingsPath()
{
    // Sailjail only allows ~/.config/<Org>/<App>/
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(dir);
    return dir + QStringLiteral("/services.conf");
}

// Online discovery state, read by ApiClient on every TMDB request
QMutex g_tmdbMutex;
bool g_onlineDiscover = false;
bool g_onlineMusic = false;               // ListenBrainz for Discover music (same mutex)
bool g_onlineBooks = false;               // Open Library for Discover books (same mutex)
bool g_onlineComics = false;              // ComicVine for Discover comics (same mutex)
bool g_onlineManga = false;               // AniList for Discover manga (same mutex)
QString g_comicVineKey;                   // the user's own ComicVine key (same mutex)
QString g_tmdbKey;

#ifndef SOARR_TMDB_KEY
#define SOARR_TMDB_KEY ""
#endif

QString normalizeUrl(QString url)
{
    url = url.trimmed();
    if (!url.isEmpty() && !url.startsWith(QLatin1String("http://")) && !url.startsWith(QLatin1String("https://")))
        url.prepend(QStringLiteral("http://"));
    while (url.endsWith(QLatin1Char('/')))
        url.chop(1);
    return url;
}
}

ServiceManager::ServiceManager(QObject *parent)
    : QObject(parent)
{
    m_cacheWriter.setMaxThreadCount(1);         // cache files written one after the other, in order
    load();
    loadTmdb();
}

QVariantList ServiceManager::serviceTypes() const
{
    static const QVariantList list = QVariantList()
        << typeEntry("sonarr", "Sonarr", "media", "apikey", "http://nas:8989")
        << typeEntry("radarr", "Radarr", "media", "apikey", "http://nas:7878")
        << typeEntry("lidarr", "Lidarr", "media", "apikey", "http://nas:8686")
        << typeEntry("whisparr", "Whisparr v2", "media", "apikey", "http://nas:6969")
        << typeEntry("whisparr3", "Whisparr v3", "media", "apikey", "http://nas:6969")
        << typeEntry("chaptarr", "Chaptarr", "media", "apikey", "http://nas:8789")
        << typeEntry("mylar3", "Mylar3", "media", "apikey", "http://nas:8090")
        << typeEntry("tankarr", "Tankarr", "media", "apikey", "http://nas:8787")
        << typeEntry("nzbget", "NZBGet", "download", "userpass", "http://nas:6789")
        << typeEntry("sabnzbd", "SABnzbd", "download", "apikey", "http://nas:8080")
        << typeEntry("qbittorrent", "qBittorrent", "download", "userpass", "http://nas:8080")
        << typeEntry("transmission", "Transmission", "download", "userpass", "http://nas:9091")
        << typeEntry("deluge", "Deluge", "download", "password", "http://nas:8112")
        << typeEntry("rtorrent", "rTorrent", "download", "userpass", "http://nas:8000")
        << typeEntry("prowlarr", "Prowlarr", "indexer", "apikey", "http://nas:9696")
        << typeEntry("jackett", "Jackett", "indexer", "apikey", "http://nas:9117")
        << typeEntry("newznab", "Newznab / Torznab indexer", "indexer", "apikey", "https://api.indexer.example")
        << typeEntry("bazarr", "Bazarr", "subtitles", "apikey", "http://nas:6767")
        << typeEntry("seerr", "Seerr (Overseerr, Jellyseerr)", "requests", "apikey", "http://nas:5055")
        // Other services: only opened (in the browser or inside Soarr), nothing managed; no key
        << typeEntry("plex", "Plex", "other", "none", "http://nas:32400")
        << typeEntry("jellyfin", "Jellyfin", "other", "none", "http://nas:8096")
        << typeEntry("emby", "Emby", "other", "none", "http://nas:8096")
        << typeEntry("overseerr", "Overseerr", "other", "none", "http://nas:5055")
        << typeEntry("jellyseerr", "Jellyseerr", "other", "none", "http://nas:5055")
        << typeEntry("tautulli", "Tautulli", "monitoring", "apikey", "http://nas:8181")
        << typeEntry("tracearr", "Tracearr", "monitoring", "apikey", "http://nas:3000")
        << typeEntry("homeassistant", "Home Assistant", "other", "none", "http://nas:8123")
        << typeEntry("portainer", "Portainer", "other", "none", "https://nas:9443")
        << typeEntry("unraid", "Unraid", "server", "apikey", "http://nas")
        << typeEntry("proxmox", "Proxmox VE", "server", "apikey", "https://nas:8006")
        << typeEntry("synology", "Synology DSM", "other", "none", "http://nas:5000")
        << typeEntry("ugreen", "UGREEN NAS", "other", "none", "http://nas:9999")
        << typeEntry("web", "Other web page", "other", "none", "http://nas:8080");
    return list;
}

QVariantMap ServiceManager::typeInfo(const QString &type) const
{
    for (const QVariant &v : serviceTypes()) {
        const QVariantMap m = v.toMap();
        if (m.value(QStringLiteral("type")).toString() == type)
            return m;
    }
    return QVariantMap();
}

int ServiceManager::indexOf(const QString &id) const
{
    for (int i = 0; i < m_services.size(); ++i)
        if (m_services.at(i).toMap().value(QStringLiteral("id")).toString() == id)
            return i;
    return -1;
}

QVariantMap ServiceManager::get(const QString &id) const
{
    const int i = indexOf(id);
    return i < 0 ? QVariantMap() : m_services.at(i).toMap();
}

QString ServiceManager::save(const QVariantMap &in)
{
    QVariantMap m;
    QString id = in.value(QStringLiteral("id")).toString();
    if (id.isEmpty())
        id = QUuid::createUuid().toString().mid(1, 36);
    m.insert(QStringLiteral("id"), id);
    m.insert(QStringLiteral("type"), in.value(QStringLiteral("type")).toString());
    m.insert(QStringLiteral("name"), in.value(QStringLiteral("name")).toString().trimmed());
    m.insert(QStringLiteral("url"), normalizeUrl(in.value(QStringLiteral("url")).toString()));
    m.insert(QStringLiteral("apiKey"), in.value(QStringLiteral("apiKey")).toString().trimmed());
    m.insert(QStringLiteral("username"), in.value(QStringLiteral("username")).toString());
    m.insert(QStringLiteral("password"), in.value(QStringLiteral("password")).toString());
    m.insert(QStringLiteral("insecure"), in.value(QStringLiteral("insecure")).toBool());
    QString outside = in.value(QStringLiteral("outside")).toString().trimmed();
    while (outside.endsWith(QLatin1Char('/')))
        outside.chop(1);
    m.insert(QStringLiteral("outside"), outside);
    // Other services: where a tap opens them ("browser" or "app") and whether the in-app page keeps its logins
    m.insert(QStringLiteral("openIn"), in.value(QStringLiteral("openIn")).toString() == QLatin1String("app")
                                       ? QStringLiteral("app") : QStringLiteral("browser"));
    m.insert(QStringLiteral("keepLogins"), in.value(QStringLiteral("keepLogins")).toBool());
    // Managed services: where "Open web interface" opens them: "" as in Settings (webUiIn), "browser" or "app"
    const QString webUi = in.value(QStringLiteral("webUi")).toString();
    m.insert(QStringLiteral("webUi"), webUi == QLatin1String("app") || webUi == QLatin1String("browser") ? webUi : QString());
    // Left off the overview (still used everywhere else: server bar, Downloads, Discover, "Send to")
    m.insert(QStringLiteral("hidden"), in.value(QStringLiteral("hidden")).toBool());
    // A secret that couldn't be decrypted at load is kept as its cipher until a new one is entered; saving the
    // service for something else (e.g. Edit server changing its address) must not throw it away.
    if (!m.value(QStringLiteral("apiKey")).toString().isEmpty())
        m_keepCipher.remove(id + QStringLiteral("/apiKey"));
    if (!m.value(QStringLiteral("password")).toString().isEmpty())
        m_keepCipher.remove(id + QStringLiteral("/password"));

    const int i = indexOf(id);
    if (i < 0)
        m_services.append(m);
    else
        m_services[i] = m;

    persist();
    updateInsecureHosts();
    emit servicesChanged();
    return id;
}

namespace {
QString cacheFile(const QString &name)
{
    static const QRegularExpression ok(QStringLiteral("^[A-Za-z0-9_-]{1,80}$"));
    if (!ok.match(name).hasMatch())
        return QString();
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    return dir.isEmpty() ? QString() : dir + QLatin1Char('/') + name + QStringLiteral(".json");
}

class CacheWrite : public QRunnable
{
public:
    CacheWrite(const QString &path, const QJsonDocument &doc) : m_path(path), m_doc(doc) {}
    void run() override
    {
        QDir().mkpath(QFileInfo(m_path).absolutePath());
        QSaveFile f(m_path);
        if (!f.open(QIODevice::WriteOnly))
            return;
        f.write(m_doc.toJson(QJsonDocument::Compact));
        f.commit();
    }
private:
    QString m_path;
    QJsonDocument m_doc;
};
}

ServiceManager::~ServiceManager()
{
    QThreadPool::globalInstance()->waitForDone(10000);
    m_cacheWriter.waitForDone(10000);
}

QVariant ServiceManager::cacheRead(const QString &name) const
{
    const QString path = cacheFile(name);
    QFile f(path);
    if (path.isEmpty() || !f.open(QIODevice::ReadOnly))
        return QVariant();
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    return doc.isNull() ? QVariant() : doc.toVariant();
}

void ServiceManager::cacheWrite(const QString &name, const QVariant &data)
{
    const QString path = cacheFile(name);
    if (path.isEmpty())
        return;
    const QVariant v = data.userType() == qMetaTypeId<QJSValue>() ? data.value<QJSValue>().toVariant() : data;
    m_cacheWriter.start(new CacheWrite(path, QJsonDocument::fromVariant(v)));
}

void ServiceManager::cacheRemove(const QString &name)
{
    const QString path = cacheFile(name);
    if (!path.isEmpty())
        QFile::remove(path);
}

QString ServiceManager::cacheKey(const QVariantMap &service) const
{
    const QVariantMap s = get(service.value(QStringLiteral("id")).toString()).isEmpty() ? service
                        : get(service.value(QStringLiteral("id")).toString());
    const QByteArray raw = (s.value(QStringLiteral("url")).toString() + QLatin1Char('|')
                            + s.value(QStringLiteral("apiKey")).toString() + QLatin1Char('|')
                            + s.value(QStringLiteral("username")).toString()).toUtf8();
    return QString::fromLatin1(QCryptographicHash::hash(raw, QCryptographicHash::Sha256).toHex().left(16));
}

// --- Backup and restore

int ServiceManager::backupIterations = 100000;

QString ServiceManager::backupDir()
{
    // The tests point it elsewhere (Qt's test mode doesn't move Downloads)
    const QByteArray testDir = qgetenv("SOARR_BACKUP_DIR");
    return testDir.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)
                             : QString::fromLocal8Bit(testDir);
}

QVariantList ServiceManager::backupFiles() const
{
    QVariantList out;
    const QDir dir(backupDir());
    const QFileInfoList files = dir.entryInfoList(QStringList() << QStringLiteral("*.soarr"), QDir::Files, QDir::Time);
    for (const QFileInfo &f : files) {
        QVariantMap m;
        m.insert(QStringLiteral("name"), f.completeBaseName());
        m.insert(QStringLiteral("path"), f.absoluteFilePath());
        m.insert(QStringLiteral("date"), double(f.lastModified().toMSecsSinceEpoch()));
        out << m;
    }
    return out;
}

namespace {
// Seals or opens a backup off the UI thread; the answer goes to ServiceManager::backupDone (queued: UI thread)
class BackupJob : public QRunnable
{
public:
    BackupJob(QObject *target, int job, bool seal, const QByteArray &data, const QString &path, const QString &password)
        : m_target(target), m_job(job), m_seal(seal), m_data(data), m_path(path), m_password(password) {}
    void run() override
    {
        bool ok = false;
        QVariant result;
        QString error;
        if (m_seal) {
            const QByteArray sealed = SecretStore::sealWithPassword(m_data, m_password, ServiceManager::backupIterations);
            QDir().mkpath(QFileInfo(m_path).absolutePath());
            QSaveFile f(m_path);
            if (sealed.isEmpty())
                error = QCoreApplication::translate("ServiceManager", "Could not protect the backup");
            else if (!f.open(QIODevice::WriteOnly) || f.write(sealed) != sealed.size() || !f.commit())
                error = QCoreApplication::translate("ServiceManager", "Could not write %1").arg(QFileInfo(m_path).fileName());
            else { ok = true; result = QFileInfo(m_path).fileName(); }
        } else {
            QFile f(m_path);
            QByteArray plain;
            if (!f.open(QIODevice::ReadOnly) || f.size() > 16 * 1024 * 1024)
                error = QCoreApplication::translate("ServiceManager", "Could not read %1").arg(QFileInfo(m_path).fileName());
            else if (!SecretStore::openWithPassword(f.readAll(), m_password, &plain))
                error = QCoreApplication::translate("ServiceManager", "Wrong password, or not a Soarr backup");
            else {
                const QVariantMap data = QJsonDocument::fromJson(plain).toVariant().toMap();
                if (data.value(QStringLiteral("format")).toString() != QLatin1String("soarr-backup"))
                    error = QCoreApplication::translate("ServiceManager", "Not a Soarr backup");
                else { ok = true; result = data; }
            }
        }
        QMetaObject::invokeMethod(m_target, "backupDone", Qt::QueuedConnection, Q_ARG(int, m_job), Q_ARG(bool, ok),
                                  Q_ARG(QVariant, result), Q_ARG(QString, error));
    }
private:
    QObject *m_target;
    int m_job;
    bool m_seal;
    QByteArray m_data;
    QString m_path;
    QString m_password;
};
}

void ServiceManager::exportBackup(const QString &password, const QJSValue &callback)
{
    QVariantMap data;
    data.insert(QStringLiteral("format"), QStringLiteral("soarr-backup"));
    data.insert(QStringLiteral("version"), 1);
    data.insert(QStringLiteral("created"), QDateTime::currentDateTimeUtc().toString(Qt::ISODate));
    data.insert(QStringLiteral("app"), QCoreApplication::applicationVersion());
    data.insert(QStringLiteral("services"), m_services);            // with their keys and logins, as entered
    QVariantMap prefs;
    {
        QSettings s(settingsPath(), QSettings::IniFormat);
        s.beginGroup(QStringLiteral("prefs"));
        for (const QString &k : s.childKeys())
            if (k != QLatin1String("tmdbKey") && k != QLatin1String("comicVineKey"))   // bound to this phone's key: as entered, below
                prefs.insert(k, s.value(k));
    }
    data.insert(QStringLiteral("prefs"), prefs);
    {
        // The user's own TMDB key (stored encrypted with this phone's key): in the backup as entered
        const QString own = SecretStore::decrypt(setting(QStringLiteral("tmdbKey")).toString());
        if (!own.isEmpty())
            data.insert(QStringLiteral("tmdbKey"), own);
        const QString cv = SecretStore::decrypt(setting(QStringLiteral("comicVineKey")).toString());
        if (!cv.isEmpty())
            data.insert(QStringLiteral("comicVineKey"), cv);
    }
    const QString name = QStringLiteral("Soarr backup %1.soarr")
            .arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd HH-mm")));
    const int job = ++m_backupJob;
    m_backupJobs.insert(job, callback);
    QThreadPool::globalInstance()->start(new BackupJob(this, job, true, QJsonDocument::fromVariant(data).toJson(QJsonDocument::Compact),
                                                       backupDir() + QLatin1Char('/') + name, password));
}

void ServiceManager::restoreBackup(const QString &path, const QString &password, const QJSValue &callback)
{
    const int job = ++m_backupJob;
    m_backupJobs.insert(job, callback);
    m_backupRestoring.insert(job, true);
    QThreadPool::globalInstance()->start(new BackupJob(this, job, false, QByteArray(), path, password));
}

void ServiceManager::backupDone(int job, bool ok, const QVariant &result, const QString &error)
{
    QJSValue cb = m_backupJobs.take(job);
    const bool restoring = m_backupRestoring.take(job);
    QVariant answer = result;
    if (ok && restoring)
        answer = applyBackup(result.toMap());
    if (cb.isCallable()) {
        QJSValue a = cb.engine() ? cb.engine()->toScriptValue(answer) : QJSValue();
        const QJSValue r = cb.call(QJSValueList() << QJSValue(ok) << (ok ? a : QJSValue(error)));
        if (r.isError())
            qWarning() << "Soarr: backup callback error:" << r.toString();
    }
}

// Overwrites everything: services and settings become the backup's
QVariantMap ServiceManager::applyBackup(const QVariantMap &data)
{
    const QVariantList old = m_services;
    for (const QVariant &v : old)
        remove(v.toMap().value(QStringLiteral("id")).toString());
    int added = 0;
    for (const QVariant &v : data.value(QStringLiteral("services")).toList()) {
        const QVariantMap svc = v.toMap();
        if (svc.value(QStringLiteral("type")).toString().isEmpty() || svc.value(QStringLiteral("url")).toString().isEmpty())
            continue;
        save(svc);
        ++added;
    }
    {
        QSettings s(settingsPath(), QSettings::IniFormat);
        s.remove(QStringLiteral("prefs"));                  // every setting goes; the backup's take their place
        s.sync();
    }
    const QVariantMap prefs = data.value(QStringLiteral("prefs")).toMap();
    for (auto it = prefs.constBegin(); it != prefs.constEnd(); ++it)
        if (it.key() != QLatin1String("tmdbKey") && it.key() != QLatin1String("comicVineKey"))
            setSetting(it.key(), it.value());
    {   // The Discover switches are also kept in memory (not through their setters: those move the start page)
        QMutexLocker lock(&g_tmdbMutex);
        g_onlineDiscover = prefs.value(QStringLiteral("onlineDiscover")).toBool();
        g_onlineMusic = prefs.value(QStringLiteral("onlineMusic")).toBool();
        g_onlineBooks = prefs.value(QStringLiteral("onlineBooks")).toBool();
        g_onlineComics = prefs.value(QStringLiteral("onlineComics")).toBool();
        g_onlineManga = prefs.value(QStringLiteral("onlineManga")).toBool();
    }
    setTmdbKey(data.value(QStringLiteral("tmdbKey")).toString());     // the own TMDB key, or none
    setComicVineKey(data.value(QStringLiteral("comicVineKey")).toString());
    emit prefsChanged();
    QVariantMap out;
    out.insert(QStringLiteral("services"), added);
    return out;
}

void ServiceManager::remove(const QString &id)
{
    const int i = indexOf(id);
    if (i < 0)
        return;
    cacheRemove(QStringLiteral("lib-") + id);       // its cached library goes with it
    m_services.removeAt(i);
    m_keepCipher.remove(id + QStringLiteral("/apiKey"));
    m_keepCipher.remove(id + QStringLiteral("/password"));
    persist();
    updateInsecureHosts();
    emit servicesChanged();
}

void ServiceManager::move(const QString &id, int delta)
{
    const int i = indexOf(id);
    const int j = i + delta;
    if (i < 0 || j < 0 || j >= m_services.size())
        return;
    m_services.swap(i, j);
    persist();
    emit servicesChanged();
}

QVariant ServiceManager::setting(const QString &key, const QVariant &defaultValue) const
{
    QSettings s(settingsPath(), QSettings::IniFormat);
    return s.value(QStringLiteral("prefs/") + key, defaultValue);
}

void ServiceManager::setSetting(const QString &key, const QVariant &value)
{
    QSettings s(settingsPath(), QSettings::IniFormat);
    // QJSValue can't be stored (see KNOWN-PITFALLS); only plain values come through here.
    s.setValue(QStringLiteral("prefs/") + key, value.userType() == qMetaTypeId<QJSValue>()
               ? value.value<QJSValue>().toVariant() : value);
    s.sync();
    if (s.status() != QSettings::NoError)
        qWarning() << "Soarr: can't write" << s.fileName() << "status" << s.status();
}

void ServiceManager::load()
{
    QSettings s(settingsPath(), QSettings::IniFormat);
    bool reencrypt = false;
    const int n = s.beginReadArray(QStringLiteral("services"));
    for (int i = 0; i < n; ++i) {
        s.setArrayIndex(i);
        QVariantMap m;
        const QString id = s.value(QStringLiteral("id")).toString();
        if (id.isEmpty())
            continue;
        m.insert(QStringLiteral("id"), id);
        m.insert(QStringLiteral("type"), s.value(QStringLiteral("type")).toString());
        m.insert(QStringLiteral("name"), s.value(QStringLiteral("name")).toString());
        m.insert(QStringLiteral("url"), s.value(QStringLiteral("url")).toString());
        m.insert(QStringLiteral("username"), s.value(QStringLiteral("username")).toString());
        m.insert(QStringLiteral("insecure"), s.value(QStringLiteral("insecure")).toBool());
        m.insert(QStringLiteral("outside"), s.value(QStringLiteral("outside")).toString());
        m.insert(QStringLiteral("openIn"), s.value(QStringLiteral("openIn"), QStringLiteral("browser")).toString());
        m.insert(QStringLiteral("keepLogins"), s.value(QStringLiteral("keepLogins"), false).toBool());
        m.insert(QStringLiteral("webUi"), s.value(QStringLiteral("webUi")).toString());
        m.insert(QStringLiteral("hidden"), s.value(QStringLiteral("hidden"), false).toBool());
        for (const char *field : {"apiKey", "password"}) {
            const QString key = QLatin1String(field);
            const QString cipher = s.value(key).toString();
            bool legacy = false;
            const QString plain = SecretStore::decrypt(cipher, &legacy);
            if (!cipher.isEmpty() && plain.isEmpty()) {
                qWarning() << "Soarr: can't decrypt" << key << "of service" << id << "- re-enter it";
                m_keepCipher.insert(id + QLatin1Char('/') + key, cipher);
            }
            reencrypt = reencrypt || legacy;
            m.insert(key, plain);
        }
        m_services.append(m);
    }
    s.endArray();
    updateInsecureHosts();
    if (reencrypt && SecretStore::available())
        persist();
}

void ServiceManager::persist() const
{
    QSettings s(settingsPath(), QSettings::IniFormat);
    s.remove(QStringLiteral("services"));
    s.beginWriteArray(QStringLiteral("services"), m_services.size());
    for (int i = 0; i < m_services.size(); ++i) {
        const QVariantMap m = m_services.at(i).toMap();
        const QString id = m.value(QStringLiteral("id")).toString();
        s.setArrayIndex(i);
        s.setValue(QStringLiteral("id"), id);
        s.setValue(QStringLiteral("type"), m.value(QStringLiteral("type")));
        s.setValue(QStringLiteral("name"), m.value(QStringLiteral("name")));
        s.setValue(QStringLiteral("url"), m.value(QStringLiteral("url")));
        s.setValue(QStringLiteral("username"), m.value(QStringLiteral("username")));
        s.setValue(QStringLiteral("insecure"), m.value(QStringLiteral("insecure")));
        s.setValue(QStringLiteral("outside"), m.value(QStringLiteral("outside")));
        s.setValue(QStringLiteral("openIn"), m.value(QStringLiteral("openIn")));
        s.setValue(QStringLiteral("keepLogins"), m.value(QStringLiteral("keepLogins")));
        s.setValue(QStringLiteral("webUi"), m.value(QStringLiteral("webUi")));
        s.setValue(QStringLiteral("hidden"), m.value(QStringLiteral("hidden")));
        for (const char *field : {"apiKey", "password"}) {
            const QString key = QLatin1String(field);
            const QString keep = m_keepCipher.value(id + QLatin1Char('/') + key);
            const QString plain = m.value(key).toString();
            QString cipher = keep.isEmpty() ? SecretStore::encrypt(plain) : keep;
            if (cipher.isEmpty() && !plain.isEmpty())
                qWarning() << "Soarr: no secret key available," << key << "of" << id << "is kept for this session only";
            s.setValue(key, cipher);
        }
    }
    s.endArray();
    s.sync();
    if (s.status() != QSettings::NoError)
        qWarning() << "Soarr: can't write" << s.fileName() << "status" << s.status();
}

QString ServiceManager::outsideBase(const QVariantMap &service)
{
    const QString outside = service.value(QStringLiteral("outside")).toString().trimmed();
    if (outside.isEmpty())
        return QString();
    if (outside.contains(QLatin1String("://")))
        return normalizeUrl(outside);
    // Just a host (or host:port): the normal URL with that host, same scheme, port and URL base
    QUrl u(normalizeUrl(service.value(QStringLiteral("url")).toString()));
    const int colon = outside.lastIndexOf(QLatin1Char(':'));
    bool portOk = false;
    const int port = colon > 0 ? outside.mid(colon + 1).toInt(&portOk) : 0;
    u.setHost(portOk ? outside.left(colon) : outside);
    if (portOk)
        u.setPort(port);
    return normalizeUrl(u.toString());
}

void ServiceManager::updateInsecureHosts() const
{
    QMutexLocker lock(&g_hostMutex);
    g_insecureHosts.clear();
    for (const QVariant &v : m_services) {
        const QVariantMap m = v.toMap();
        if (m.value(QStringLiteral("insecure")).toBool()) {
            g_insecureHosts.insert(QUrl(m.value(QStringLiteral("url")).toString()).host().toLower());
            const QString outside = ServiceManager::outsideBase(m);
            if (!outside.isEmpty())
                g_insecureHosts.insert(QUrl(outside).host().toLower());
        }
    }
}

bool ServiceManager::isInsecureHost(const QString &host)
{
    QMutexLocker lock(&g_hostMutex);
    return g_insecureHosts.contains(host.toLower());
}

// --- App-wide settings

bool ServiceManager::setupDone() const
{
    return setting(QStringLiteral("setupDone"), false).toBool();
}

void ServiceManager::setSetupDone(bool done)
{
    if (done == setupDone())
        return;
    setSetting(QStringLiteral("setupDone"), done);
    emit prefsChanged();
}

QString ServiceManager::startPage() const
{
    // Not picked yet: Discover while it is on, else the services overview
    return setting(QStringLiteral("startPage"), onlineDiscover() || onlineMusic() || onlineBooks() || onlineComics() || onlineManga()
                                                ? QStringLiteral("discover")
                                                                                  : QStringLiteral("dashboard")).toString();
}

void ServiceManager::setStartPage(const QString &page)
{
    if (page == startPage())
        return;
    setSetting(QStringLiteral("startPage"), page);
    emit prefsChanged();
}

bool ServiceManager::onlineDiscover() const
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineDiscover;
}

void ServiceManager::setOnlineDiscover(bool on)
{
    if (on == onlineDiscover())
        return;
    setSetting(QStringLiteral("onlineDiscover"), on);
    {
        QMutexLocker lock(&g_tmdbMutex);
        g_onlineDiscover = on;
    }
    discoverStartPage(on);
    emit prefsChanged();
}

// Discover switched on: it becomes the start page (unless another one was picked); all of Discover off: it can't be
void ServiceManager::discoverStartPage(bool on)
{
    const QString start = startPage();
    if (on && start == QLatin1String("dashboard"))
        setSetting(QStringLiteral("startPage"), QStringLiteral("discover"));
    else if (!onlineDiscover() && !onlineMusic() && !onlineBooks() && !onlineComics() && !onlineManga()
             && start == QLatin1String("discover"))
        setSetting(QStringLiteral("startPage"), QStringLiteral("dashboard"));
}

bool ServiceManager::onlineMusic() const
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineMusic;
}

void ServiceManager::setOnlineMusic(bool on)
{
    if (on == onlineMusic())
        return;
    setSetting(QStringLiteral("onlineMusic"), on);
    {
        QMutexLocker lock(&g_tmdbMutex);
        g_onlineMusic = on;
    }
    discoverStartPage(on);
    emit prefsChanged();
}

bool ServiceManager::musicAllowed()
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineMusic;
}

bool ServiceManager::onlineBooks() const
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineBooks;
}

void ServiceManager::setOnlineBooks(bool on)
{
    if (on == onlineBooks())
        return;
    setSetting(QStringLiteral("onlineBooks"), on);
    {
        QMutexLocker lock(&g_tmdbMutex);
        g_onlineBooks = on;
    }
    discoverStartPage(on);
    emit prefsChanged();
}

bool ServiceManager::booksAllowed()
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineBooks;
}

bool ServiceManager::onlineComics() const
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineComics;
}

void ServiceManager::setOnlineComics(bool on)
{
    if (on == onlineComics())
        return;
    setSetting(QStringLiteral("onlineComics"), on);
    {
        QMutexLocker lock(&g_tmdbMutex);
        g_onlineComics = on;
    }
    discoverStartPage(on);
    emit prefsChanged();
}

bool ServiceManager::comicsAllowed()
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineComics;
}

bool ServiceManager::onlineManga() const
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineManga;
}

void ServiceManager::setOnlineManga(bool on)
{
    if (on == onlineManga())
        return;
    setSetting(QStringLiteral("onlineManga"), on);
    {
        QMutexLocker lock(&g_tmdbMutex);
        g_onlineManga = on;
    }
    discoverStartPage(on);
    emit prefsChanged();
}

bool ServiceManager::mangaAllowed()
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineManga;
}

bool ServiceManager::hasComicVineKey() const
{
    QMutexLocker lock(&g_tmdbMutex);
    return !g_comicVineKey.isEmpty();
}

void ServiceManager::setComicVineKey(const QString &keyIn)
{
    const QString key = keyIn.trimmed();
    const QString cipher = key.isEmpty() ? QString() : SecretStore::encrypt(key);
    if (!key.isEmpty() && cipher.isEmpty())
        qWarning() << "Soarr: no secret key available, the ComicVine key is kept for this session only";
    setSetting(QStringLiteral("comicVineKey"), cipher);
    {
        QMutexLocker lock(&g_tmdbMutex);
        g_comicVineKey = key;
    }
    emit prefsChanged();
}

QString ServiceManager::comicVineKeyIfAllowed()
{
    QMutexLocker lock(&g_tmdbMutex);
    return g_onlineComics ? g_comicVineKey : QString();
}

bool ServiceManager::builtinTmdbKey() const
{
    return !QString::fromLatin1(SOARR_TMDB_KEY).isEmpty();
}

bool ServiceManager::ownTmdbKey() const
{
    QMutexLocker lock(&g_tmdbMutex);
    return !g_tmdbKey.isEmpty();
}

bool ServiceManager::hasTmdbKey() const
{
    return ownTmdbKey() || builtinTmdbKey();
}

void ServiceManager::setTmdbKey(const QString &keyIn)
{
    const QString key = keyIn.trimmed();
    const QString cipher = key.isEmpty() ? QString() : SecretStore::encrypt(key);
    if (!key.isEmpty() && cipher.isEmpty())
        qWarning() << "Soarr: no secret key available, the TMDB key is kept for this session only";
    setSetting(QStringLiteral("tmdbKey"), cipher);
    {
        QMutexLocker lock(&g_tmdbMutex);
        g_tmdbKey = key;
    }
    emit prefsChanged();
}

void ServiceManager::loadTmdb()
{
    const QString cipher = setting(QStringLiteral("tmdbKey")).toString();
    const QString key = SecretStore::decrypt(cipher);
    if (!cipher.isEmpty() && key.isEmpty())
        qWarning() << "Soarr: can't decrypt the TMDB key - re-enter it";
    const QString cvCipher = setting(QStringLiteral("comicVineKey")).toString();
    const QString cvKey = SecretStore::decrypt(cvCipher);
    if (!cvCipher.isEmpty() && cvKey.isEmpty())
        qWarning() << "Soarr: can't decrypt the ComicVine key - re-enter it";
    QMutexLocker lock(&g_tmdbMutex);
    g_onlineComics = setting(QStringLiteral("onlineComics"), false).toBool();
    g_onlineManga = setting(QStringLiteral("onlineManga"), false).toBool();
    g_comicVineKey = cvKey;
    g_onlineDiscover = setting(QStringLiteral("onlineDiscover"), false).toBool();
    g_onlineMusic = setting(QStringLiteral("onlineMusic"), false).toBool();
    g_onlineBooks = setting(QStringLiteral("onlineBooks"), false).toBool();
    g_tmdbKey = key;
}

QString ServiceManager::tmdbKeyIfAllowed()
{
    QMutexLocker lock(&g_tmdbMutex);
    if (!g_onlineDiscover)
        return QString();
    return g_tmdbKey.isEmpty() ? QString::fromLatin1(SOARR_TMDB_KEY) : g_tmdbKey;
}
