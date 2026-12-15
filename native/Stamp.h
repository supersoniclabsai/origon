#include <stdint.h>
#include <stddef.h>
int64_t checkStamp(const unsigned char *response, size_t length, const unsigned char *digest, const char *rootPath);
// Unboxed Lean 4 ABI. Constructors are numbered in declaration order.
uint8_t origon_step(uint8_t phase, uint8_t kind, uint64_t slot, uint64_t index, uint8_t linked, uint8_t consistent);
uint8_t origon_accept(uint8_t phase);
