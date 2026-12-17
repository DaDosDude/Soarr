#ifndef LOGBUFFER_H
#define LOGBUFFER_H

#include <QObject>
#include <QString>
#include <QStringList>

// Soarr's own recent log (the last lines of qDebug/qWarning/QML console output), in memory only, for "Copy log" on
// the About page: under Sailjail users can't easily get the app's output for a bug report. Every message still goes
// on to the normal output. Secrets are scrubbed when the text is taken (scrub()): API keys, passwords, tokens and
// logins in addresses, and query strings; host names stay (they help to understand a problem).
class LogBuffer : public QObject
{
    Q_OBJECT
public:
    explicit LogBuffer(QObject *parent = nullptr);
    // Starts keeping the log (once, before the QML engine)
    static void install();
    // The kept lines, scrubbed, oldest first; header: a first line such as "Soarr 0.5.1"
    Q_INVOKABLE QString text(const QString &header = QString()) const;
    // Text with secrets removed (also used by the tests)
    Q_INVOKABLE static QString scrub(const QString &line);
};

#endif
