/* smcread —— 从 AppleSMC 读键，验证 GPUTemp 发布的 SMC 键。
   用法：./smcread TG0D [TG0P ...]；字节布局与 AppleSMC 80 字节结构体一致。 */
#include <stdio.h>
#include <string.h>
#include <IOKit/IOKitLib.h>

typedef struct {
    unsigned key;                      /* 0 */
    unsigned char pad1[24];            /* 4..27 */
    unsigned dataSize;                 /* 28 */
    unsigned dataType;                 /* 32 */
    unsigned char dataAttributes;      /* 36 */
    unsigned char pad2[3];             /* 37..39 */
    char result;                       /* 40 */
    char status;                       /* 41 */
    char data8;                        /* 42 */
    unsigned char pad3[1];             /* 43 */
    unsigned data32;                   /* 44 */
    unsigned char bytes[32];           /* 48 */
} keydata_t;

enum { kSMCHandleYPCEvent = 2, kSMCGetKeyInfo = 9, kSMCReadKey = 5 };

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "用法: %s KEY [KEY...]\n", argv[0]); return 2; }
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) { fprintf(stderr, "找不到 AppleSMC（VirtualSMC 没加载？）\n"); return 1; }
    io_connect_t conn = 0;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &conn);
    IOObjectRelease(svc);
    if (kr != KERN_SUCCESS) { fprintf(stderr, "IOServiceOpen 失败: 0x%x\n", kr); return 1; }

    int rc = 0;
    for (int i = 1; i < argc; i++) {
        unsigned key = ((unsigned char)argv[i][0] << 24) | ((unsigned char)argv[i][1] << 16) |
                       ((unsigned char)argv[i][2] << 8) | (unsigned char)argv[i][3];
        keydata_t in, out;
        memset(&in, 0, sizeof(in)); memset(&out, 0, sizeof(out));
        in.key = key; in.data8 = kSMCGetKeyInfo;
        size_t sz = sizeof(out);
        kr = IOConnectCallStructMethod(conn, kSMCHandleYPCEvent, &in, sizeof(in), &out, &sz);
        if (kr != KERN_SUCCESS || out.result != 0) {
            printf("%s: 不存在 (kr=0x%x result=%d)\n", argv[i], kr, out.result);
            rc = 1; continue;
        }
        unsigned size = out.dataSize;
        unsigned type = out.dataType;
        keydata_t rd;
        memset(&rd, 0, sizeof(rd)); memset(&out, 0, sizeof(out));
        rd.key = key; rd.dataSize = size; rd.data8 = kSMCReadKey;
        sz = sizeof(out);
        kr = IOConnectCallStructMethod(conn, kSMCHandleYPCEvent, &rd, sizeof(rd), &out, &sz);
        if (kr != KERN_SUCCESS || out.result != 0) {
            printf("%s: 读失败 (kr=0x%x result=%d size=%u)\n", argv[i], kr, out.result, size);
            rc = 1; continue;
        }
        unsigned char *b = out.bytes;
        printf("%s: size=%u type=%c%c%c%c raw=", argv[i], size,
               (char)(type >> 24), (char)(type >> 16), (char)(type >> 8), (char)type);
        for (unsigned k = 0; k < size && k < 32; k++) printf("%02x", b[k]);
        if (type == 0x73703738 /* sp78 */ && size >= 2) {
            int whole = (signed char)b[0];
            printf("  => %.2f °C", whole + b[1] / 256.0);
        } else if (size >= 4) {
            unsigned v = (b[0] << 24) | (b[1] << 16) | (b[2] << 8) | b[3];
            printf("  => %u (u32)", v);
        }
        printf("\n");
    }
    IOServiceClose(conn);
    return rc;
}
