#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int denied(const char *path, int flags) {
    int file = open(path, flags);
    if (file >= 0) {
        close(file);
        return 0;
    }
    return errno == EPERM || errno == EACCES;
}

int main(int argc, char **argv) {
    if (argc != 4) return 2;
    int file = open(argv[1], O_RDONLY);
    if (file < 0) {
        perror("read snapshot");
        return 3;
    }
    char snapshot[64] = {0};
    ssize_t size = read(file, snapshot, sizeof(snapshot) - 1);
    close(file);
    if (size < 0 || strcmp(snapshot, "{\"fixture\":\"synthetic-widget\"}\n") != 0) return 4;
    if (!denied(argv[1], O_WRONLY) || !denied(argv[2], O_RDONLY) || !denied(argv[3], O_RDONLY)) {
        fputs("Sandbox permitted an unexpected write or sibling read\n", stderr);
        return 5;
    }
    puts("Sandbox allowed the snapshot and denied writes, a sibling file, and the sibling vault");
    return 0;
}
