#ifndef LINKHANDLER_H
#define LINKHANDLER_H

#include <QObject>
#include <QStringList>

// Links handed to Soarr from outside (a magnet link tapped in the browser, a .torrent or .nzb
// file opened from the downloads, or either given on the command line). Queued until the QML side takes them, so a link that arrives while the
// UI is still loading is not lost. Exposed to QML as `Links`; the D-Bus side is AppService.
class LinkHandler : public QObject
{
    Q_OBJECT
public:
    explicit LinkHandler(QObject *parent = nullptr);

    // Keeps what Soarr can handle (magnet: links, .torrent / .nzb files as absolute paths; file:// URLs
    // become paths) and signals pendingChanged().
    Q_INVOKABLE void open(const QStringList &uris);
    // Returns the queued links and clears the queue.
    Q_INVOKABLE QStringList takePending();
    // Bring the window to the front (launcher tap while running, or D-Bus Activate).
    void activate() { emit activateRequested(); }

    static QStringList supported(const QStringList &uris);

signals:
    void pendingChanged();
    void activateRequested();

private:
    QStringList m_pending;
};

#endif // LINKHANDLER_H
