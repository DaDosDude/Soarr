#include "linkhandler.h"

#include <QDir>
#include <QUrl>
#include <QUrlQuery>

LinkHandler::LinkHandler(QObject *parent) : QObject(parent) { }

QStringList LinkHandler::supported(const QStringList &uris)
{
    QStringList out;
    for (const QString &u : uris) {
        const QString t = u.trimmed();
        if (t.startsWith(QLatin1String("magnet:"), Qt::CaseInsensitive)) {
            // From the Android link helper: a file too large to carry, given by its path in Android's shared
            // storage (/storage/emulated/0/… = ~/android_storage/… here, readable with the Downloads permission)
            const QString android = QUrlQuery(QUrl(t)).queryItemValue(QStringLiteral("x.soarr.android"),
                                                                       QUrl::FullyDecoded);
            if (!android.isEmpty()) {
                const QString prefix = QStringLiteral("/storage/emulated/0/");
                const QString rel = android.startsWith(prefix) ? android.mid(prefix.size()) : QString();
                if (!rel.isEmpty() && !rel.split(QLatin1Char('/')).contains(QStringLiteral(".."))
                        && (rel.endsWith(QLatin1String(".torrent"), Qt::CaseInsensitive)
                            || rel.endsWith(QLatin1String(".nzb"), Qt::CaseInsensitive)))
                    out << QDir::homePath() + QStringLiteral("/android_storage/") + rel;
                continue;
            }
            out << t;
            continue;
        }
        // A .torrent or .nzb file (from the browser's downloads or a file manager): passed on as a path
        const QString path = t.startsWith(QLatin1String("file:"), Qt::CaseInsensitive) ? QUrl(t).toLocalFile() : t;
        if (path.startsWith(QLatin1Char('/')) && (path.endsWith(QLatin1String(".torrent"), Qt::CaseInsensitive)
                                                  || path.endsWith(QLatin1String(".nzb"), Qt::CaseInsensitive)))
            out << path;
    }
    return out;
}

void LinkHandler::open(const QStringList &uris)
{
    const QStringList links = supported(uris);
    if (links.isEmpty()) {
        activate();
        return;
    }
    m_pending << links;
    emit pendingChanged();
}

QStringList LinkHandler::takePending()
{
    QStringList out = m_pending;
    m_pending.clear();
    return out;
}
