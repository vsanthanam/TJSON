#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

struct loop {
    const char *name;
    unsigned long long (*run)(unsigned long long *, long);
    long stores;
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
    enum { rounds = 101 };
    const long passes = 500000;
    size_t count = (size_t)(__stop_loops - __start_loops);
    unsigned long long *block = aligned_alloc(4096, 4096);
    unsigned long long *slot = block + 10;
    double *times = malloc(sizeof(double) * count * rounds);
    size_t *order = malloc(sizeof(size_t) * count);
    unsigned long long state = 88172645463325252ULL;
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
            *slot = 0;
            double start = now();
            unsigned long long end = loop->run(block, passes);
            times[order[k] * rounds + (size_t)round] = (now() - start) / (double)(passes * loop->stores);
            if (end != 24ULL * (unsigned long long)(passes * loop->stores)) {
                printf("%s did not finish\n", loop->name);
                return 1;
            }
        }
    }
    double after = cycle();
    double clock = before < after ? before : after;
    printf("a cycle of the clock: %.4f ns before, %.4f ns after\n", before, after);
    printf("%-10s %39s %39s\n", "loop", "ns for a store and its load", "cycles");
    printf("%-10s %9s %9s %9s %9s %9s %9s %9s %9s\n", "", "least", "10th", "median", "90th", "least", "10th", "median", "90th");
    for (size_t i = 0; i < count; i++) {
        double *row = times + i * rounds;
        qsort(row, rounds, sizeof(double), ascending);
        printf("%-10s %9.3f %9.3f %9.3f %9.3f %9.2f %9.2f %9.2f %9.2f\n", __start_loops[i].name, row[0], row[rounds / 10], row[rounds / 2], row[rounds * 9 / 10], row[0] / clock, row[rounds / 10] / clock, row[rounds / 2] / clock, row[rounds * 9 / 10] / clock);
    }
    return 0;
}
