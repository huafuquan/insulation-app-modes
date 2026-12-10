#include <sys/stat.h>
#include <sys/file.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <stddef.h>
static int INStartupReadBytes(int fd, void *bytes, size_t length) {
    size_t offset = 0;
    while (offset < length) { ssize_t n = pread(fd, (char *)bytes + offset, length-offset, offset); if (n < 0 && errno == EINTR) continue; if (n <= 0) return 0; offset += n; }
    return 1;
}
static int INStartupWriteBytes(int fd, const void *bytes, size_t length) {
    size_t offset = 0;
    while (offset < length) { ssize_t n = pwrite(fd, (const char *)bytes + offset, length-offset, offset); if (n < 0 && errno == EINTR) continue; if (n <= 0) return 0; offset += n; }
    return ftruncate(fd, length) == 0 && fsync(fd) == 0;
}
