#ifndef APPSERVICE_H
#define APPSERVICE_H

#include <QDBusAbstractAdaptor>
#include <QStringList>
#include <QVariantMap>

class LinkHandler;

// org.freedesktop.Application on the session bus, as Lipstick calls it for apps with
// X-DBusActivatable=true (Sailfish OS >= 4.5): Open(uris) for a tapped magnet link, Activate()
// for a launcher tap. Bus name = OrganizationName.ApplicationName from [X-Sailjail]; when Soarr
// is not running, Sailjail starts it via ExecDBus (it generates the .service file itself).
class AppService : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Application")
public:
    explicit AppService(LinkHandler *links);

    static const char *busName();     // harbour-soarr.harbour-soarr
    static const char *objectPath();  // /harbour_soarr/harbour_soarr (freedesktop rule: '.'→'/', '-'→'_')

    // Owns the bus name and exports the interface. If another Soarr already owns it, hands
    // `uris` (or an activation) to that one and returns false: this process should then exit.
    static bool registerOrForward(LinkHandler *links, const QStringList &uris);

public slots:
    void Activate(const QVariantMap &platformData);
    void Open(const QStringList &uris, const QVariantMap &platformData);
    void ActivateAction(const QString &action, const QVariantList &parameter, const QVariantMap &platformData);

private:
    LinkHandler *m_links;
};

// What the system link handler (libcontentaction) calls for a tapped magnet link: the method in
// X-Maemo-Method of the .desktop file, on X-Maemo-Service / X-Maemo-Object-Path (the same bus name
// and path as AppService). It does not use org.freedesktop.Application; without these keys it runs
// Exec with the URL as argument, which Sailjail refuses. Both signatures are accepted.
class UrlService : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "harbour.soarr")
public:
    explicit UrlService(LinkHandler *links);

public slots:
    void openUrl(const QStringList &uris);
    void openUrl(const QString &uri);

private:
    LinkHandler *m_links;
};

#endif // APPSERVICE_H
