/*
 * Prints the host wall clock of the simulation in microseconds, read from the
 * simdev's hclk register (vcml::meta::simdev, offset 0x20). The simdev is
 * found in the device tree like simexit does (compatible "sifive,test0").
 * Used by S98npb to time the benchmark itself, without the boot.
 */

#define _GNU_SOURCE
#include <dirent.h>
#include <fcntl.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <errno.h>
#include <stdlib.h>

#define DT_ROOT       "/proc/device-tree"
#define SIMDEV_COMPAT "sifive,test0"
#define REG_HCLK      0x20

static uint64_t get_simdev_base(void) {
    // the Linux kernel exposes the DT to user space as a virtual directory hierarchy
    // when in reality it is a binary data structure, but thanks to the kernel we can
    // inspect it using file operations
    DIR *d = opendir(DT_ROOT);
    if (!d) return 0;

    struct dirent *e;// dirent: used to inspect files inside a directory
    uint64_t base = 0;

    while ((e = readdir(d))) {
        char path[256], buf[256];

        // Check if node has matching compatible string
        snprintf(path, sizeof(path), DT_ROOT "/%s/compatible", e->d_name);
        int fd = open(path, O_RDONLY);
        if (fd < 0) continue;
        ssize_t n = read(fd, buf, sizeof(buf));
        close(fd);

        // if we have a compatible string, check if the node is SIMDEV
        if (n > 0 && memmem(buf, n, SIMDEV_COMPAT, sizeof(SIMDEV_COMPAT) - 1)) {
            // Read address cells, e.g., reg = <0x0 0x00100000 0x0 0x1000>
            snprintf(path, sizeof(path), DT_ROOT "/%s/reg", e->d_name);
            fd = open(path, O_RDONLY);

            if (fd >= 0) {
                uint32_t reg[2]; // reg[0] = 0x0, reg[1] = 0x00100000 ...
                // reg[0] represents the upper 32 bits, reg[1] the lower 32 bits of the addr
                // bswap32 is used to match the endianness of the CPU (regs are stored as big-endians)
                if (read(fd, reg, sizeof(reg)) == sizeof(reg))
                    base = ((uint64_t)__builtin_bswap32(reg[0]) << 32) | __builtin_bswap32(reg[1]);
                close(fd);
            }
            break;
        }
    }
    closedir(d);
    return base;
}

// Discover simdev base address
static int init_simdev(void) {
    uint64_t base = get_simdev_base();

    if (!base) {
        fprintf(stderr, "hclk: simdev not found\n");
        return 1;
    }

    printf("0x%" PRIx64 "\n", base);
    return 0;
}

// Read HCLK register using previously discovered base
static int read_hclk(uint64_t base) {
    int fd = open("/dev/mem", O_RDWR | O_SYNC);
    if (fd < 0) {
        perror("hclk: /dev/mem");
        return 1;
    }

    volatile uint8_t *regs = mmap(
        NULL, 4096,
        PROT_READ | PROT_WRITE,
        MAP_SHARED, fd, base
    );

    if (regs == MAP_FAILED) {
        perror("hclk: mmap");
        close(fd);
        return 1;
    }

    uint64_t value =
        *(volatile uint64_t *)(regs + REG_HCLK);

    printf("%" PRIu64 "\n", value);

    munmap((void *)regs, 4096);
    close(fd);

    return 0;
}

int main(int argc, char **argv) {
    if (argc == 2 && strcmp(argv[1], "init") == 0)
        return init_simdev();

    if (argc == 3 && strcmp(argv[1], "read") == 0) {
        char *end;
        errno = 0;

        uint64_t base = strtoull(argv[2], &end, 0);

        if (errno || *end != '\0') {
            fprintf(stderr, "hclk: invalid base address\n");
            return 1;
        }

        return read_hclk(base);
    }

    fprintf(stderr, "Usage: hclk init | hclk read <base>\n");
    return 1;
}