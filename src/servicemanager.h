#ifndef SERVICEMANAGER_H
#define SERVICEMANAGER_H

#include <QHash>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

// Configured service instances (Sonarr, Radarr, downloaders, ...).
// Secrets are stored encrypted via SecretStore.
class ServiceManager : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList services READ services NOTIFY servicesChanged)
    Q_PROPERTY(QVariantList serviceTypes READ serviceTypes CONSTANT)
    // App-wide settings (Settings page, first-start dialog)
    Q_PROPERTY(bool setupDone READ setupDone WRITE setSetupDone NOTIFY prefsChanged)
    Q_PROPERTY(QString startPage READ startPage WRITE setStartPage NOTIFY prefsChanged)
    Q_PROPERTY(bool onlineDiscover READ onlineDiscover WRITE setOnlineDiscover NOTIFY prefsChanged)
    Q_PROPERTY(bool onlineMusic READ onlineMusic WRITE setOnlineMusic NOTIFY prefsChanged)
    Q_PROPERTY(bool onlineBooks READ onlineBooks WRITE setOnlineBooks NOTIFY prefsChanged)
    Q_PROPERTY(bool hasTmdbKey READ hasTmdbKey NOTIFY prefsChanged)
    Q_PROPERTY(bool builtinTmdbKey READ builtinTmdbKey CONSTANT)
    Q_PROPERTY(bool ownTmdbKey READ ownTmdbKey NOTIFY prefsChanged)

public:
    explicit ServiceManager(QObject *parent = nullptr);

    QVariantList services() const { return m_services; }
    QVariantList serviceTypes() const;

    Q_INVOKABLE QVariantMap get(const QString &id) const;
    Q_INVOKABLE QVariantMap typeInfo(const QString &type) const;
    Q_INVOKABLE QString save(const QVariantMap &service);
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void move(const QString &id, int delta);

    // Small UI preferences (e.g. gallery vs list), stored next to the services.
    Q_INVOKABLE QVariant setting(const QString &key, const QVariant &defaultValue = QVariant()) const;
    Q_INVOKABLE void setSetting(const QString &key, const QVariant &value);

    bool setupDone() const;
    void setSetupDone(bool done);
    // "dashboard", "calendar", "discover" or "service:<id>"
    QString startPage() const;
    void setStartPage(const QString &page);
    // The user allows talking to TMDB (themoviedb.org) for Discover; off by default. Everything else only
    // ever talks to the user's own servers.
    bool onlineDiscover() const;
    void setOnlineDiscover(bool on);
    bool hasTmdbKey() const;                  // Soarr's built-in key or the user's own
    bool builtinTmdbKey() const;              // built with tmdb.key (approved by Dos, 2026-12-06)
    bool ownTmdbKey() const;                  // the user entered one; it goes first
    Q_INVOKABLE void setTmdbKey(const QString &key);   // stored encrypted; empty removes it
    // For ApiClient: TMDB key if online discovery is allowed and a key is there, else empty.
    static QString tmdbKeyIfAllowed();
    // The user allows talking to ListenBrainz (listenbrainz.org, no key) for the music lists on Discover; off by
    // default. Approved by Dos (2026-12-09) for exactly that.
    bool onlineMusic() const;
    void setOnlineMusic(bool on);
    static bool musicAllowed();               // for ApiClient, thread-safe
    // The user allows talking to Open Library (openlibrary.org, covers.openlibrary.org; no key) for the book lists
    // on Discover; off by default. Approved by Dos (2026-12-11) for exactly that, covers included.
    bool onlineBooks() const;
    void setOnlineBooks(bool on);
    static bool booksAllowed();               // for ApiClient and the image loader, thread-safe

    // Thread-safe; used by the QML image loader NAM.
    static bool isInsecureHost(const QString &host);
    // The service's "outside address" as a base URL (empty if none). It may be a full URL or just a host
    // (host:port): then the normal URL with that host. Used when the .local name doesn't answer (VPN).
    static QString outsideBase(const QVariantMap &service);

signals:
    void servicesChanged();
    void prefsChanged();

private:
    int indexOf(const QString &id) const;
    void load();
    void persist() const;
    void updateInsecureHosts() const;
    void discoverStartPage(bool on);
    void loadTmdb();

    QVariantList m_services;
    // Ciphertexts that could not be decrypted (other device, lost key file),
    // keyed "<id>/<field>". Written back unchanged so a failed decrypt never
    // wipes the stored secret; dropped when the user saves that service.
    QHash<QString, QString> m_keepCipher;
};

#endif
