#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

struct loop {
    const char *name;
    long (*run)(const unsigned char *, const unsigned char *, const unsigned char *);
    long offset;
    long bytes;
};

extern struct loop __start_loops[], __stop_loops[];
extern long clock_chain(long);

static double now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec * 1e9 + (double)t.tv_nsec;
}

static int ascending(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

static double cycle(void) {
    double least = 0;
    for (int run = 0; run < 101; run++) {
        double start = now();
        clock_chain(200000);
        double took = (now() - start) / (200000.0 * 12.0);
        if (run == 0 || took < least) least = took;
    }
    return least;
}

int main(void) {
    enum { rounds = 51, lengths = 4, size = 16384, passes = 400 };
    static const long length[lengths] = { 1, 8, 32, 256 };
    size_t count = (size_t)(__stop_loops - __start_loops);
    unsigned char table[256] = { 0 };
    unsigned char *text[lengths];
    long others[lengths];
    double *times = malloc(sizeof(double) * count * lengths * rounds);
    size_t *order = malloc(sizeof(size_t) * count);
    unsigned long long state = 88172645463325252ULL;
    table[' '] = table['\t'] = table['\n'] = table['\r'] = 4;
    for (int l = 0; l < lengths; l++) {
        text[l] = aligned_alloc(4096, size);
        memset(text[l], ' ', size);
        others[l] = 0;
        for (long at = length[l]; at < size; at += length[l] + 1) { text[l][at] = 'x'; others[l]++; }
        if (text[l][size - 1] != 'x') { text[l][size - 1] = 'x'; others[l]++; }
    }
    double before = cycle();
    for (size_t i = 0; i < count; i++) order[i] = i;
    for (int round = 0; round < rounds; round++) {
        for (size_t i = count - 1; i > 0; i--) {
            state ^= state << 13; state ^= state >> 7; state ^= state << 17;
            size_t j = (size_t)(state % (i + 1));
            size_t t = order[i]; order[i] = order[j]; order[j] = t;
        }
        for (size_t k = 0; k < count; k++) {
            struct loop *loop = __start_loops + order[k];
            for (int l = 0; l < lengths; l++) {
                long found = 0;
                double start = now();
                for (int pass = 0; pass < passes; pass++) found += loop->run(text[l], text[l] + size, table);
                times[(order[k] * lengths + (size_t)l) * rounds + (size_t)round] = (now() - start) / ((double)passes * size);
                if (found != others[l] * passes) {
                    printf("%s counted %ld, not %ld\n", loop->name, found, others[l] * passes);
                    return 1;
                }
            }
        }
    }
    double after = cycle();
    double clock = before < after ? before : after;
    printf("a cycle of the clock: %.4f ns before, %.4f ns after\n", before, after);
    printf("cycles for a byte of text, least and median of %d rounds, by the length of the runs of spaces\n", rounds);
    printf("%-6s %-9s", "loop", "lines");
    for (int l = 0; l < lengths; l++) printf("   %4ld: least median", length[l]);
    printf("\n");
    for (size_t i = 0; i < count; i++) {
        struct loop *loop = __start_loops + i;
        printf("%-6s %-9s", loop->name, loop->offset + loop->bytes > 64 ? "two" : "one");
        for (int l = 0; l < lengths; l++) {
            double *row = times + (i * lengths + (size_t)l) * rounds;
            qsort(row, rounds, sizeof(double), ascending);
            printf("   %11.2f %6.2f", row[0] / clock, row[rounds / 2] / clock);
        }
        printf("\n");
    }
    return 0;
}
