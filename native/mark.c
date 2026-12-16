#if defined(_WIN32) && !defined(_WIN32_WINNT)
#define _WIN32_WINNT 0x0A00
#endif
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <openssl/evp.h>

enum { MARK_SIZE = 29 };

static int matches(FILE *file, const unsigned char *expected) {
    unsigned char buf[32768], digest[32];
    size_t n;
    EVP_MD_CTX *ctx = EVP_MD_CTX_new();
    if (!ctx) return 0;
    int ok = EVP_DigestInit_ex(ctx, EVP_sha256(), NULL);
    while (ok && (n = fread(buf, 1, sizeof(buf), file)) != 0)
        ok = EVP_DigestUpdate(ctx, buf, n);
    ok = ok && !ferror(file) && EVP_DigestFinal_ex(ctx, digest, NULL)
        && memcmp(digest, expected, 32) == 0;
    EVP_MD_CTX_free(ctx);
    return ok;
}

#ifdef _WIN32
#include <windows.h>
#include <io.h>
#include <fcntl.h>
#include <wchar.h>

int origon_mark(const char *path, const unsigned char *expected, char *mark) {
    wchar_t name[32768], actual[32768];
    int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, name, 32736);
    if (size < 4 || name[1] != L':' || name[2] != L'\\' || wcschr(name+2, L':')) return 0;
    HANDLE base = CreateFileW(name, GENERIC_READ, FILE_SHARE_READ, NULL,
        OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    if (base == INVALID_HANDLE_VALUE) return 0;
    BY_HANDLE_FILE_INFORMATION info;
    DWORD length = GetFinalPathNameByHandleW(base, actual, 32768, FILE_NAME_NORMALIZED);
    if (length < 5 || length >= 32768 || _wcsicmp(actual+4, name) ||
        !GetFileInformationByHandle(base, &info) || info.nNumberOfLinks != 1 ||
        (info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT))) {
        CloseHandle(base);
        return 0;
    }
    DWORD flags = 0;
    if (!GetVolumePathNameW(name, actual, 32768) ||
        !GetVolumeInformationW(actual, NULL, 0, NULL, NULL, &flags, NULL, 0) ||
        !(flags & FILE_NAMED_STREAMS)) {
        CloseHandle(base);
        return 0;
    }
    int fd = _open_osfhandle((intptr_t)base, _O_RDONLY | _O_BINARY);
    if (fd < 0) { CloseHandle(base); return 0; }
    FILE *f = _fdopen(fd, "rb");
    if (!f) { _close(fd); return 0; }
    if (expected && !matches(f, expected)) { fclose(f); return 0; }
    wcscat(name, L":Origon.Mark.v1");
    HANDLE stream = CreateFileW(name, expected ? GENERIC_WRITE : GENERIC_READ,
        FILE_SHARE_READ, NULL, expected ? CREATE_ALWAYS : OPEN_EXISTING,
        FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    int ok = 0;
    if (stream != INVALID_HANDLE_VALUE) {
        DWORD count = 0;
        if (expected) {
            FILETIME preserve = {0xffffffff, 0xffffffff};
            SetFileTime(stream, NULL, NULL, &preserve);
            ok = WriteFile(stream, mark, MARK_SIZE, &count, NULL);
        } else {
            ok = GetFileSize(stream, NULL) == MARK_SIZE &&
                 ReadFile(stream, mark, MARK_SIZE, &count, NULL);
        }
        ok = ok && count == MARK_SIZE;
        CloseHandle(stream);
    }
    fclose(f);
    return ok;
}

#else
#include <fcntl.h>
#include <unistd.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#ifdef __APPLE__
#include <sys/mount.h>
#endif

// Resolve each component under its open parent. The data fork is always read-only.
static int open_file(const char *path) {
    if (path[0] != '/') return -1;
    char *parts = strdup(path + 1);
    if (!parts) return -1;
    int fd = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    char *next = parts, *component;
    while (fd >= 0 && (component = strsep(&next, "/"))) {
        int flags = O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC;
        if (next) flags |= O_DIRECTORY;
        int child = !*component || !strcmp(component, ".") || !strcmp(component, "..")
            ? -1 : openat(fd, component, flags);
        close(fd);
        fd = child;
    }
    free(parts);
    return fd;
}

int origon_mark(const char *path, const unsigned char *expected, char *mark) {
    int fd = open_file(path);
    if (fd < 0) return 0;
    struct stat info;
    if (fstat(fd, &info) || !S_ISREG(info.st_mode) || info.st_nlink != 1) {
        close(fd);
        return 0;
    }
#ifdef __APPLE__
    // Avoid AppleDouble sidecar files on volumes without native attributes.
    struct statfs volume;
    if (fstatfs(fd, &volume) ||
        (strcmp(volume.f_fstypename, "apfs") && strcmp(volume.f_fstypename, "hfs"))) {
        close(fd);
        return 0;
    }
#endif
    FILE *f = fdopen(fd, "rb");
    if (!f) { close(fd); return 0; }
    int ok = 0;
    if (!expected || matches(f, expected)) {
#ifdef __APPLE__
        const char *key = "ai.supersoniclabs.origon.v1";
        ok = expected ? fsetxattr(fd, key, mark, MARK_SIZE, 0, 0) == 0
                      : fgetxattr(fd, key, mark, MARK_SIZE, 0, 0) == MARK_SIZE;
#else
        const char *key = "user.ai.supersoniclabs.origon.v1";
        ok = expected ? fsetxattr(fd, key, mark, MARK_SIZE, 0) == 0
                      : fgetxattr(fd, key, mark, MARK_SIZE) == MARK_SIZE;
#endif
    }
    fclose(f);
    return ok;
}
#endif
