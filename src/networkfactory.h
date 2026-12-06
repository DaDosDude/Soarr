#ifndef NETWORKFACTORY_H
#define NETWORKFACTORY_H

#include <QQmlNetworkAccessManagerFactory>

// NAM for QML Image elements: resolves *.local via mDNS and ignores SSL
// errors only for hosts the user marked as "accept invalid certificates".
class NetworkFactory : public QQmlNetworkAccessManagerFactory
{
public:
    QNetworkAccessManager *create(QObject *parent) override;
};

#endif
