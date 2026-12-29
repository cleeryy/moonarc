//
//  MoonArcCryptoBridge.h
//  MoonArc for macOS
//
//  Tiny OpenSSL helpers used to bridge PEM credentials into Security.framework
//  (SecIdentity / SecCertificate) for URLSession mTLS.
//

#ifndef MOONARC_CRYPTO_BRIDGE_H
#define MOONARC_CRYPTO_BRIDGE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Decodes the first certificate of a PEM string into DER. Returns 0 on success;
/// free *outDer with moonarc_free().
int moonarc_pem_to_der(const char *pem, uint8_t **outDer, size_t *outLen);

/// Packs a PEM certificate and private key into a password-protected PKCS#12
/// blob suitable for SecPKCS12Import(). Returns 0 on success; free *outDer with
/// moonarc_free().
int moonarc_pkcs12_from_pem(const char *certPem, const char *keyPem, const char *password,
                            uint8_t **outDer, size_t *outLen);

void moonarc_free(void *ptr);

#ifdef __cplusplus
}
#endif

#endif /* MOONARC_CRYPTO_BRIDGE_H */
