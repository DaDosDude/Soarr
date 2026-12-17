#include "secretstore.h"

#include <QCryptographicHash>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileDevice>
#include <QFileInfo>
#include <QMessageAuthenticationCode>
#include <QStandardPaths>
#include <QStringList>
#include <QUuid>

namespace {
const QByteArray kSalt("harbour-soarr/secretstore/v1");
const QString kPrefix = QStringLiteral("v1:");
const int kKeyLen = 32;
const int kNonceLen = 16;
const int kMacLen = 32;

QByteArray readFirst(const QStringList &paths)
{
    for (const QString &p : paths) {
        QFile f(p);
        if (f.open(QIODevice::ReadOnly)) {
            const QByteArray v = f.readAll().trimmed();
            if (!v.isEmpty())
                return v;
        }
    }
    return QByteArray();
}

QByteArray randomBytes(int n)
{
    QFile f(QStringLiteral("/dev/urandom"));
    if (f.open(QIODevice::ReadOnly)) {
        const QByteArray b = f.read(n);
        if (b.size() == n)
            return b;
    }
    return QByteArray();
}

// Constant-time comparison for the MAC.
bool sameBytes(const QByteArray &a, const QByteArray &b)
{
    if (a.size() != b.size())
        return false;
    unsigned char d = 0;
    for (int i = 0; i < a.size(); ++i)
        d |= static_cast<unsigned char>(a.at(i) ^ b.at(i));
    return d == 0;
}

QByteArray subKey(const QByteArray &k, const char *purpose)
{
    return QCryptographicHash::hash(k + purpose, QCryptographicHash::Sha256);
}
}

QByteArray SecretStore::fileKey()
{
    static QByteArray cached;
    if (!cached.isEmpty())
        return cached;

    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    const QString path = dir + QStringLiteral("/secret.key");
    QFile f(path);
    QByteArray key;
    if (f.open(QIODevice::ReadOnly)) {
        key = f.readAll();
        f.close();
    }
    if (key.size() != kKeyLen) {
        if (f.exists() && !key.isEmpty())
            qWarning() << "Soarr: secret key file has the wrong size, creating a new one";
        key = randomBytes(kKeyLen);
        if (key.size() != kKeyLen) {
            qWarning() << "Soarr: no random source, secrets can't be stored";
            return QByteArray();
        }
        QDir().mkpath(dir);
        if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            qWarning() << "Soarr: can't write" << path << f.errorString();
            return QByteArray();
        }
        f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        if (f.write(key) != kKeyLen || !f.flush()) {
            qWarning() << "Soarr: can't write" << path << f.errorString();
            f.close();
            f.remove();
            return QByteArray();
        }
        f.close();
    }
    cached = key;
    return cached;
}

// Keys of builds before the key file: sha256(machine-id + salt). Inside
// Sailjail machine-id was unreadable, which gave sha256(salt).
QList<QByteArray> SecretStore::legacyKeys()
{
    static QList<QByteArray> keys;
    static bool done = false;
    if (!done) {
        done = true;
        const QByteArray mid = readFirst({QStringLiteral("/etc/machine-id"),
                                          QStringLiteral("/var/lib/dbus/machine-id")});
        if (!mid.isEmpty())
            keys << QCryptographicHash::hash(mid + kSalt, QCryptographicHash::Sha256);
        keys << QCryptographicHash::hash(kSalt, QCryptographicHash::Sha256);
    }
    return keys;
}

bool SecretStore::available()
{
    return !fileKey().isEmpty();
}

QByteArray SecretStore::keystream(const QByteArray &key, const QByteArray &nonce, int length)
{
    QByteArray out;
    out.reserve(length + 32);
    quint32 counter = 0;
    while (out.size() < length) {
        QByteArray block = key + nonce;
        block.append(char((counter >> 24) & 0xff));
        block.append(char((counter >> 16) & 0xff));
        block.append(char((counter >> 8) & 0xff));
        block.append(char(counter & 0xff));
        out += QCryptographicHash::hash(block, QCryptographicHash::Sha256);
        ++counter;
    }
    out.truncate(length);
    return out;
}

QString SecretStore::encrypt(const QString &plain)
{
    if (plain.isEmpty())
        return QString();
    const QByteArray k = fileKey();
    if (k.isEmpty())
        return QString();
    const QByteArray encKey = subKey(k, "enc");
    const QByteArray macKey = subKey(k, "mac");
    const QByteArray nonce = QUuid::createUuid().toRfc4122();

    QByteArray data = plain.toUtf8();
    const QByteArray ks = keystream(encKey, nonce, data.size());
    for (int i = 0; i < data.size(); ++i)
        data[i] = char(data[i] ^ ks[i]);

    const QByteArray mac = QMessageAuthenticationCode::hash(nonce + data, macKey, QCryptographicHash::Sha256);
    return kPrefix + QString::fromLatin1((nonce + data + mac).toBase64());
}

bool SecretStore::decryptWith(const QByteArray &k, const QByteArray &raw, QByteArray *plain)
{
    const QByteArray encKey = subKey(k, "enc");
    const QByteArray macKey = subKey(k, "mac");
    const QByteArray nonce = raw.left(kNonceLen);
    QByteArray data = raw.mid(kNonceLen, raw.size() - kNonceLen - kMacLen);
    if (!sameBytes(QMessageAuthenticationCode::hash(nonce + data, macKey, QCryptographicHash::Sha256),
                   raw.right(kMacLen)))
        return false;
    const QByteArray ks = keystream(encKey, nonce, data.size());
    for (int i = 0; i < data.size(); ++i)
        data[i] = char(data[i] ^ ks[i]);
    *plain = data;
    return true;
}

QByteArray SecretStore::pbkdf2(const QByteArray &password, const QByteArray &salt, int iterations, int length)
{
    QByteArray out;
    QMessageAuthenticationCode mac(QCryptographicHash::Sha256, password);
    for (quint32 block = 1; out.size() < length; ++block) {
        mac.reset();
        mac.addData(salt);
        QByteArray index;
        index.append(char((block >> 24) & 0xff)).append(char((block >> 16) & 0xff))
             .append(char((block >> 8) & 0xff)).append(char(block & 0xff));
        mac.addData(index);
        QByteArray u = mac.result(), t = u;
        for (int i = 1; i < iterations; ++i) {
            mac.reset();
            mac.addData(u);
            u = mac.result();
            for (int j = 0; j < t.size(); ++j)
                t[j] = char(t[j] ^ u[j]);
        }
        out += t;
    }
    return out.left(length);
}

namespace {
const QByteArray kBackupMagic("SOARRBK1");
}

QByteArray SecretStore::sealWithPassword(const QByteArray &plain, const QString &password, int iterations)
{
    const QByteArray salt = randomBytes(16);
    const QByteArray nonce = randomBytes(kNonceLen);
    if (salt.size() != 16 || nonce.size() != kNonceLen || password.isEmpty())
        return QByteArray();
    const QByteArray k = pbkdf2(password.toUtf8(), salt, iterations);
    QByteArray head = kBackupMagic;
    head.append(char((iterations >> 24) & 0xff)).append(char((iterations >> 16) & 0xff))
        .append(char((iterations >> 8) & 0xff)).append(char(iterations & 0xff));
    head += salt + nonce;
    QByteArray data = plain;
    const QByteArray ks = keystream(subKey(k, "enc"), nonce, data.size());
    for (int i = 0; i < data.size(); ++i)
        data[i] = char(data[i] ^ ks[i]);
    const QByteArray mac = QMessageAuthenticationCode::hash(head + data, subKey(k, "mac"), QCryptographicHash::Sha256);
    return head + data + mac;
}

bool SecretStore::openWithPassword(const QByteArray &sealed, const QString &password, QByteArray *plain)
{
    const int headLen = kBackupMagic.size() + 4 + 16 + kNonceLen;
    if (sealed.size() < headLen + kMacLen || !sealed.startsWith(kBackupMagic))
        return false;
    const uchar *p = reinterpret_cast<const uchar *>(sealed.constData()) + kBackupMagic.size();
    const int iterations = int((quint32(p[0]) << 24) | (quint32(p[1]) << 16) | (quint32(p[2]) << 8) | quint32(p[3]));
    if (iterations < 1000 || iterations > 10000000)
        return false;
    const QByteArray salt = sealed.mid(kBackupMagic.size() + 4, 16);
    const QByteArray nonce = sealed.mid(kBackupMagic.size() + 20, kNonceLen);
    const QByteArray head = sealed.left(headLen);
    QByteArray data = sealed.mid(headLen, sealed.size() - headLen - kMacLen);
    const QByteArray k = pbkdf2(password.toUtf8(), salt, iterations);
    if (!sameBytes(QMessageAuthenticationCode::hash(head + data, subKey(k, "mac"), QCryptographicHash::Sha256),
                   sealed.right(kMacLen)))
        return false;
    const QByteArray ks = keystream(subKey(k, "enc"), nonce, data.size());
    for (int i = 0; i < data.size(); ++i)
        data[i] = char(data[i] ^ ks[i]);
    *plain = data;
    return true;
}

QString SecretStore::decrypt(const QString &cipher, bool *legacy)
{
    if (legacy)
        *legacy = false;
    if (cipher.isEmpty() || !cipher.startsWith(kPrefix))
        return QString();
    const QByteArray raw = QByteArray::fromBase64(cipher.mid(kPrefix.size()).toLatin1());
    if (raw.size() < kNonceLen + kMacLen)
        return QString();

    QByteArray plain;
    const QByteArray k = fileKey();
    if (!k.isEmpty() && decryptWith(k, raw, &plain))
        return QString::fromUtf8(plain);
    for (const QByteArray &old : legacyKeys()) {
        if (decryptWith(old, raw, &plain)) {
            if (legacy)
                *legacy = true;
            return QString::fromUtf8(plain);
        }
    }
    return QString();
}
