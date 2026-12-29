//
//  MoonArcCryptoBridge.c
//  MoonArc for macOS
//

#include "MoonArcCryptoBridge.h"

#include <openssl/bio.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/pem.h>
#include <openssl/pkcs12.h>
#include <openssl/x509.h>
#include <stdlib.h>
#include <string.h>

void moonarc_free(void *ptr) {
    free(ptr);
}

int moonarc_pem_to_der(const char *pem, uint8_t **outDer, size_t *outLen) {
    if (pem == NULL || outDer == NULL || outLen == NULL) {
        return -1;
    }
    BIO *bio = BIO_new_mem_buf(pem, -1);
    if (bio == NULL) {
        return -1;
    }
    X509 *cert = PEM_read_bio_X509(bio, NULL, NULL, NULL);
    BIO_free(bio);
    if (cert == NULL) {
        return -1;
    }
    int len = i2d_X509(cert, NULL);
    if (len <= 0) {
        X509_free(cert);
        return -1;
    }
    uint8_t *buf = (uint8_t *)malloc((size_t)len);
    if (buf == NULL) {
        X509_free(cert);
        return -1;
    }
    uint8_t *p = buf;
    i2d_X509(cert, &p);
    X509_free(cert);
    *outDer = buf;
    *outLen = (size_t)len;
    return 0;
}

int moonarc_pkcs12_from_pem(const char *certPem, const char *keyPem, const char *password,
                            uint8_t **outDer, size_t *outLen) {
    if (certPem == NULL || keyPem == NULL || password == NULL || outDer == NULL || outLen == NULL) {
        return -1;
    }
    X509 *cert = NULL;
    EVP_PKEY *pkey = NULL;
    PKCS12 *p12 = NULL;
    BIO *bio = NULL;
    int rc = -1;

    BIO *certBio = BIO_new_mem_buf(certPem, -1);
    if (certBio == NULL) {
        goto cleanup;
    }
    cert = PEM_read_bio_X509(certBio, NULL, NULL, NULL);
    BIO_free(certBio);
    if (cert == NULL) {
        goto cleanup;
    }

    BIO *keyBio = BIO_new_mem_buf(keyPem, -1);
    if (keyBio == NULL) {
        goto cleanup;
    }
    pkey = PEM_read_bio_PrivateKey(keyBio, NULL, NULL, NULL);
    BIO_free(keyBio);
    if (pkey == NULL) {
        goto cleanup;
    }

    p12 = PKCS12_create(password, "MoonArc", pkey, cert, NULL, 0, 0, 0, 0, 0);
    if (p12 == NULL) {
        goto cleanup;
    }

    bio = BIO_new(BIO_s_mem());
    if (bio == NULL) {
        goto cleanup;
    }
    if (i2d_PKCS12_bio(bio, p12) != 1) {
        goto cleanup;
    }
    char *ptr = NULL;
    long len = BIO_get_mem_data(bio, &ptr);
    if (len <= 0 || ptr == NULL) {
        goto cleanup;
    }
    uint8_t *buf = (uint8_t *)malloc((size_t)len);
    if (buf == NULL) {
        goto cleanup;
    }
    memcpy(buf, ptr, (size_t)len);
    *outDer = buf;
    *outLen = (size_t)len;
    rc = 0;

cleanup:
    if (bio != NULL) BIO_free(bio);
    if (p12 != NULL) PKCS12_free(p12);
    if (pkey != NULL) EVP_PKEY_free(pkey);
    if (cert != NULL) X509_free(cert);
    if (rc != 0) {
        ERR_clear_error();
    }
    return rc;
}
