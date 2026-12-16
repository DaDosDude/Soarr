#include "servicemanager.h"
#include "secretstore.h"

#include <QDebug>
#include <QJSValue>
#include <QDir>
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
        << typeEntry("nzbget", "NZBGet", "download", "userpass", "http://nas:6789")
        << typeEntry("sabnzbd", "SABnzbd", "download", "apikey", "http://nas:8080")
        << typeEntry("qbittorrent", "qBittorrent", "download", "userpass", "http://nas:8080")
        << typeEntry("prowlarr", "Prowlarr", "indexer", "apikey", "http://nas:9696")
        << typeEntry("bazarr", "Bazarr", "subtitles", "apikey", "http://nas:6767")
        // Other services: only opened (in the browser or inside Soarr), nothing managed; no key
        << typeEntry("plex", "Plex", "other", "none", "http://nas:32400")
        << typeEntry("jellyfin", "Jellyfin", "other", "none", "http://nas:8096")
        << typeEntry("emby", "Emby", "other", "none", "http://nas:8096")
        << typeEntry("overseerr", "Overseerr", "other", "none", "http://nas:5055")
        << typeEntry("jellyseerr", "Jellyseerr", "other", "none", "http://nas:5055")
        << typeEntry("tautulli", "Tautulli", "other", "none", "http://nas:8181")
        << typeEntry("homeassistant", "Home Assistant", "other", "none", "http://nas:8123")
        << typeEntry("portainer", "Portainer", "other", "none", "https://nas:9443")
        << typeEntry("unraid", "Unraid", "other", "none", "http://nas")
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

void ServiceManager::remove(const QString &id)
{
    const int i = indexOf(id);
    if (i < 0)
        return;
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
    return setting(QStringLiteral("startPage"), onlineDiscover() || onlineMusic() || onlineBooks() ? QStringLiteral("discover")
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
    else if (!onlineDiscover() && !onlineMusic() && !onlineBooks() && start == QLatin1String("discover"))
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
    QMutexLocker lock(&g_tmdbMutex);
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
