#include <sailfishapp.h>

#include <QGuiApplication>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickView>
#include <QScopedPointer>

#include "apiclient.h"
#include "appservice.h"
#include "linkhandler.h"
#include "logbuffer.h"
#include "networkfactory.h"
#include "servicemanager.h"

int main(int argc, char *argv[])
{
    LogBuffer::install();           // Soarr's recent log for "Copy log" (About), kept in memory only
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    // Must match [X-Sailjail] in the .desktop file.
    app->setOrganizationName(QStringLiteral("harbour-soarr"));
    app->setApplicationName(QStringLiteral("harbour-soarr"));
#ifdef APP_VERSION
    app->setApplicationVersion(QStringLiteral(APP_VERSION));
#endif

    // Magnet links: from the command line, or over D-Bus (AppService). A second start hands
    // its links to the running Soarr and ends here.
    LinkHandler links;
    const QStringList args = app->arguments().mid(1);
    if (!AppService::registerOrForward(&links, LinkHandler::supported(args)))
        return 0;
    links.open(args);

    QScopedPointer<QQuickView> view(SailfishApp::createView());
    QQmlEngine *engine = view->engine();
    engine->setNetworkAccessManagerFactory(new NetworkFactory);

    ServiceManager services;
    ApiClient api(engine);
    engine->rootContext()->setContextProperty(QStringLiteral("Services"), &services);
    engine->rootContext()->setContextProperty(QStringLiteral("Api"), &api);
    engine->rootContext()->setContextProperty(QStringLiteral("Links"), &links);
    LogBuffer log;
    engine->rootContext()->setContextProperty(QStringLiteral("Log"), &log);

    view->setSource(SailfishApp::pathToMainQml());
    view->show();
    const int rc = app->exec();
    // The view (and its QML) goes first: Services, Api and Links are context properties it can still reach
    // while it is torn down; as locals they would otherwise be destroyed before it.
    view.reset();
    return rc;
}
