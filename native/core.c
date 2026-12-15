#include <stdint.h>
#include <string.h>
#include <openssl/evp.h>
#include <openssl/err.h>
#include <openssl/rand.h>
#include "sequence.inc"

// All pointers except plaintext/ciphertext have fixed sizes checked by the caller.
// 1 derive key, 2 derive Ed25519 public key, 3 sign, 4 verify, 5 seal, 6 open.
int origon_crypto(int op, const unsigned char *key,const unsigned char *in,int n,unsigned char *aux,unsigned char *out) {
    if(!key || n<0 || !in || !aux || !out) return 0;
    int ok=0;
    if(op==1) return PKCS5_PBKDF2_HMAC((const char*)in,n,key,32,600000,EVP_sha256(),32,out);
    if(op>=2 && op<=4){
        EVP_PKEY *p=op==4 ? EVP_PKEY_new_raw_public_key(EVP_PKEY_ED25519,NULL,key,32):
                             EVP_PKEY_new_raw_private_key(EVP_PKEY_ED25519,NULL,key,32);
        EVP_MD_CTX *ctx=EVP_MD_CTX_new();
        size_t size=op==2 ? 32:64;
        if(p&&ctx){
            if(op==2)ok=EVP_PKEY_get_raw_public_key(p,out,&size)==1 && size==32;
            if(op==3)ok=EVP_DigestSignInit(ctx,NULL,NULL,NULL,p)==1 && EVP_DigestSign(ctx,out,&size,in,n)==1 && size==64;
            if(op==4)ok=EVP_DigestVerifyInit(ctx,NULL,NULL,NULL,p)==1 && EVP_DigestVerify(ctx,aux,64,in,n)==1;
        }
        EVP_MD_CTX_free(ctx); EVP_PKEY_free(p);
    } else if(op==5 || op==6) {
        const unsigned char aad[]="origon-vault/1";
        int len=0,end=0;
        EVP_CIPHER_CTX *ctx=EVP_CIPHER_CTX_new();
        if(!ctx)return 0;
        if(op==5){
            ok=RAND_bytes(out,12)==1 && EVP_EncryptInit_ex(ctx,EVP_aes_256_gcm(),NULL,key,out)==1 &&
                EVP_EncryptUpdate(ctx,NULL,&len,aad,sizeof(aad)-1)==1 &&
                EVP_EncryptUpdate(ctx,out+12,&len,in,n)==1 && len==n &&
                EVP_EncryptFinal_ex(ctx,out+12+n,&end)==1 && end==0 &&
                EVP_CIPHER_CTX_ctrl(ctx,EVP_CTRL_GCM_GET_TAG,16,out+12+n)==1;
        }else if(n>=28){
            ok=EVP_DecryptInit_ex(ctx,EVP_aes_256_gcm(),NULL,key,in)==1 &&
               EVP_DecryptUpdate(ctx,NULL,&len,aad,sizeof(aad)-1)==1 &&
               EVP_DecryptUpdate(ctx,out,&len,in+12,n-28)==1 && len==n-28 &&
               EVP_CIPHER_CTX_ctrl(ctx,EVP_CTRL_GCM_SET_TAG,16,(void*)(in+n-16))==1 &&
               EVP_DecryptFinal_ex(ctx,out+len,&end)==1 && end==0;
            if(!ok)OPENSSL_cleanse(out,n-28);
        }
        EVP_CIPHER_CTX_free(ctx);
    }
    ERR_clear_error();
    return ok;
}
