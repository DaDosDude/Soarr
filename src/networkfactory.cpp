#include "networkfactory.h"
#include "mdnsresolver.h"
#include "servicemanager.h"

#include <QCoreApplication>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QThread>
#ifndef QT_NO_SSL
#include <QSslError>
#endif

namespace {
// NAM for QML Image elements (posters). Points *.local hosts at their mDNS
// address, like ApiClient does, and ignores SSL errors only for hosts the
// user marked as "accept invalid certificates".
class ImageNam : public QNetworkAccessManager
{
public:
    explicit ImageNam(QObject *parent) : QNetworkAccessManager(parent), m_netGen(MdnsResolver::networkGeneration()) { }

protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &original,
                                 QIODevice *outgoingData) override
    {
        // Another network (Wi-Fi ↔ mobile data, VPN): drop the old connections; and Qt can keep "not
        // accessible" after a change, which would refuse every picture until a restart
        const int gen = MdnsResolver::networkGeneration();
        if (gen != m_netGen) {
            m_netGen = gen;
            // Posters still loading on the old network are cut off first (they end, as failed, instead of hanging
            // on a stopped connection); then the old connections go
            for (QNetworkReply *r : findChildren<QNetworkReply *>())
                if (r->isRunning())
                    r->abort();
            clearAccessCache();
        }
        if (networkAccessible() == NotAccessible)
            setNetworkAccessible(Accessible);
        QNetworkRequest req(original);
        // Open Library's covers only while book discovery is on (approved for Discover books only). Many of them
        // redirect to archive.org, where Open Library keeps them: approved with them (Dos, 2026-12-11), so under the
        // same switch. (Lidarr's album pictures come from its own cache, images.lidarr.audio, without such a redirect.)
        QString host = req.url().host().toLower();
        while (host.endsWith(QLatin1Char('.')))                 // "archive.org." is archive.org too
            host.chop(1);
        if ((host == QLatin1String("openlibrary.org") || host.endsWith(QLatin1String(".openlibrary.org"))
                || host == QLatin1String("archive.org") || host.endsWith(QLatin1String(".archive.org")))
                && !ServiceManager::booksAllowed())
            req.setUrl(QUrl());              // fails at once, never sent
        // AniList's covers only while manga discovery is on (approved for Discover manga only, 2026-12-27)
        if ((host == QLatin1String("anilist.co") || host.endsWith(QLatin1String(".anilist.co")))
                && !ServiceManager::mangaAllowed())
            req.setUrl(QUrl());
        // ComicVine's covers only while comic discovery is on (approved for Discover comics only, 2026-12-25)
        if ((host == QLatin1String("comicvine.gamespot.com") || host.endsWith(QLatin1String(".comicvine.gamespot.com")))
                && !ServiceManager::comicsAllowed())
            req.setUrl(QUrl());
        if (!MdnsResolver::rewrite(req)) {
            // Image loading runs in its own thread, so a short blocking lookup
            // is fine there; never on the GUI thread.
            if (QThread::currentThread() != QCoreApplication::instance()->thread())
                MdnsResolver::resolveBlocking(req.url().host());
            MdnsResolver::rewrite(req);
        }
        QNetworkReply *reply = QNetworkAccessManager::createRequest(op, req, outgoingData);
#ifndef QT_NO_SSL
        connect(reply, &QNetworkReply::sslErrors, reply, [reply](const QList<QSslError> &errors) {
            if (ServiceManager::isInsecureHost(MdnsResolver::originalHost(reply))
                    || MdnsResolver::onlyRewriteMismatch(reply, errors))
                reply->ignoreSslErrors();
        });
#endif
        return reply;
    }

private:
    int m_netGen;
};
}

QNetworkAccessManager *NetworkFactory::create(QObject *parent)
{
    // TODO: shared QNetworkDiskCache for posters (needs cross-thread safety).
    return new ImageNam(parent);
}
