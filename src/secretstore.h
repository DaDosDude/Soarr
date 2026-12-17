#ifndef SECRETSTORE_H
#define SECRETSTORE_H

#include <QByteArray>
#include <QList>
#include <QString>

// Encrypts API keys / passwords at rest (SHA-256 CTR keystream + HMAC).
// The key is 32 random bytes in a 0600 file in AppDataLocation
// (~/.local/share/harbour-soarr/harbour-soarr/secret.key), separate from the
// config file. Keeps secrets out of the config as plain text; it is not a
// hardware-backed keyring.
//
// Not keyed on /etc/machine-id: Sailjail hides that file, so inside the
// sandbox the "device key" was a constant anyone could compute, and blobs
// written outside the sandbox (run from terminal) didn't decrypt inside it.
// See docs/KNOWN-PITFALLS.md.
// TODO: optional Sailfish Secrets backend for non-Harbour builds.
class SecretStore
{
public:
    // Empty string if plain is empty or no key is available.
    static QString encrypt(const QString &plain);
    // Empty string if cipher is empty, tampered with or from another key.
    // *legacy is set when the blob was written with an old (machine-id) key
    // and should be re-encrypted.
    static QString decrypt(const QString &cipher, bool *legacy = nullptr);
    // False if the key file could not be read or created.
    static bool available();

    // A backup file's content, protected by a password the user picks (not by this phone's key, so it opens on
    // another phone): key = PBKDF2-HMAC-SHA256(password, random salt, iterations), then the same CTR keystream +
    // HMAC as above. Layout: "SOARRBK1", iterations (4 bytes), salt (16), nonce (16), ciphertext, MAC (32).
    // Slow on purpose (guessing passwords): call it off the UI thread.
    static QByteArray sealWithPassword(const QByteArray &plain, const QString &password, int iterations = 100000);
    // False: wrong password, damaged, or not a Soarr backup
    static bool openWithPassword(const QByteArray &sealed, const QString &password, QByteArray *plain);
    static QByteArray pbkdf2(const QByteArray &password, const QByteArray &salt, int iterations, int length = 32);

private:
    static QByteArray fileKey();
    static QList<QByteArray> legacyKeys();
    static QByteArray keystream(const QByteArray &key, const QByteArray &nonce, int length);
    static bool decryptWith(const QByteArray &key, const QByteArray &raw, QByteArray *plain);
};

#endif
