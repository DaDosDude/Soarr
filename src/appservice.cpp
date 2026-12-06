#include "appservice.h"
#include "linkhandler.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDebug>

static const char kInterface[] = "org.freedesktop.Application";

AppService::AppService(LinkHandler *links) : QDBusAbstractAdaptor(links), m_links(links) { }

const char *AppService::busName() { return "harbour-soarr.harbour-soarr"; }
const char *AppService::objectPath() { return "/harbour_soarr/harbour_soarr"; }

bool AppService::registerOrForward(LinkHandler *links, const QStringList &uris)
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        qWarning() << "Soarr: no session bus; magnet links from other apps won't reach Soarr";
        return true;
    }
    const QString name = QString::fromLatin1(busName());
    if (bus.registerService(name)) {
        new AppService(links);   // owned by links
        new UrlService(links);
        if (!bus.registerObject(QString::fromLatin1(objectPath()), links, QDBusConnection::ExportAdaptors))
            qWarning() << "Soarr: could not export" << objectPath() << bus.lastError().message();
        return true;
    }
    // Already running: pass the links on (or bring it to the front) and let this process end.
    QDBusInterface other(name, QString::fromLatin1(objectPath()), QString::fromLatin1(kInterface), bus);
    QDBusMessage reply = uris.isEmpty() ? other.call(QStringLiteral("Activate"), QVariantMap())
                                        : other.call(QStringLiteral("Open"), uris, QVariantMap());
    if (reply.type() == QDBusMessage::ErrorMessage) {
        qWarning() << "Soarr: bus name taken but the running instance did not answer:" << reply.errorMessage();
        return true;   // run anyway rather than do nothing
    }
    return false;
}

void AppService::Activate(const QVariantMap &platformData)
{
    Q_UNUSED(platformData)
    m_links->activate();
}

void AppService::Open(const QStringList &uris, const QVariantMap &platformData)
{
    Q_UNUSED(platformData)
    m_links->open(uris);
}

void AppService::ActivateAction(const QString &action, const QVariantList &parameter, const QVariantMap &platformData)
{
    Q_UNUSED(action)
    Q_UNUSED(parameter)
    Q_UNUSED(platformData)
    m_links->activate();
}

UrlService::UrlService(LinkHandler *links) : QDBusAbstractAdaptor(links), m_links(links) { }

void UrlService::openUrl(const QStringList &uris) { m_links->open(uris); }

void UrlService::openUrl(const QString &uri) { m_links->open(QStringList() << uri); }
