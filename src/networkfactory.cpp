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
