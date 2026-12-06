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

private:
    static QByteArray fileKey();
    static QList<QByteArray> legacyKeys();
    static QByteArray keystream(const QByteArray &key, const QByteArray &nonce, int length);
    static bool decryptWith(const QByteArray &key, const QByteArray &raw, QByteArray *plain);
};

#endif
