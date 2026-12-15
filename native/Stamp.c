#include "Stamp.h"
#include <time.h>
#include <openssl/ts.h>
#include <openssl/pem.h>
#include <openssl/err.h>

#ifdef _WIN32
#define timegm _mkgmtime
#endif
#if OPENSSL_VERSION_NUMBER < 0x30400000L
#define TS_VERIFY_CTX_set0_store TS_VERIFY_CTX_set_store
#define TS_VERIFY_CTX_set0_imprint TS_VERIFY_CTX_set_imprint
#endif
// The DER request contains only a SHA-256 imprint, version 1 and certReq=true.
int64_t checkStamp(const unsigned char *response, size_t length, const unsigned char *digest, const char *rootPem) {
    int64_t result = 0;
    if(!response || !digest || !rootPem || !length || length>65536) return 0;
    const unsigned char *p=response;
    TS_RESP *resp=d2i_TS_RESP(NULL,&p,length);
    TS_VERIFY_CTX *ctx=TS_VERIFY_CTX_new();
    X509_STORE *store=X509_STORE_new();
    BIO *bio=BIO_new_mem_buf(rootPem,-1);
    X509 *root=bio ? PEM_read_bio_X509(bio,NULL,NULL,NULL) : NULL;
    unsigned char *imprint=OPENSSL_memdup(digest,32);
    if (!resp || p!=response+length || !ctx || !store || !root || !imprint) goto done;
    if (X509_STORE_add_cert(store,root)!=1) goto done;
    TS_VERIFY_CTX_set0_store(ctx,store); store=NULL;
    TS_VERIFY_CTX_set0_imprint(ctx,imprint,32); imprint=NULL;
    TS_VERIFY_CTX_set_flags(ctx,TS_VFY_SIGNATURE|TS_VFY_VERSION|TS_VFY_IMPRINT|TS_VFY_SIGNER);
    TS_TST_INFO *info=TS_RESP_get_tst_info(resp);
    if (!info) goto done;
    TS_MSG_IMPRINT *msg=TS_TST_INFO_get_msg_imprint(info);
    if (!msg || OBJ_obj2nid(TS_MSG_IMPRINT_get_algo(msg)->algorithm)!=NID_sha256) goto done;
    if (TS_RESP_verify_response(ctx,resp)!=1) goto done;
    struct tm tm={0};
    if(ASN1_TIME_to_tm(TS_TST_INFO_get_time(info), &tm)==1) result=(int64_t)timegm(&tm);
done:
    TS_VERIFY_CTX_free(ctx); TS_RESP_free(resp); X509_STORE_free(store); OPENSSL_free(imprint);
    X509_free(root); BIO_free(bio); ERR_clear_error();
    return result;
}
