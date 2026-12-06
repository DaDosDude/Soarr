#include <QGuiApplication>
#include <QQuickView>
#include <QUrl>
namespace SailfishApp { inline QGuiApplication *application(int &c, char **v){return new QGuiApplication(c,v);} inline QQuickView *createView(){return new QQuickView;} inline QUrl pathToMainQml(){return QUrl();} }
