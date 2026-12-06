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
    explicit ImageNam(QObject *parent) : QNetworkAccessManager(parent) { }

protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &original,
                                 QIODevice *outgoingData) override
    {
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
};
}

QNetworkAccessManager *NetworkFactory::create(QObject *parent)
{
    // TODO: shared QNetworkDiskCache for posters (needs cross-thread safety).
    return new ImageNam(parent);
}
