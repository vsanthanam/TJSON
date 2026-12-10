#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

struct loop {
    const char *name;
    long (*run)(long);
    long length;
    long lead;
    long additions;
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
    enum { rounds = 51, passes = 100000, warming = 2000, ticks = 20000 };
    size_t count = (size_t)(__stop_loops - __start_loops);
    double *times = malloc(sizeof(double) * count * rounds);
    size_t *order = malloc(sizeof(size_t) * count);
    unsigned long long state = 88172645463325252ULL;
    double before = cycle();
    clock_chain(ticks);
    for (size_t i = 0; i < count; i++) order[i] = i;
    for (int round = 0; round < rounds; round++) {
        for (size_t i = count - 1; i > 0; i--) {
            state ^= state << 13; state ^= state >> 7; state ^= state << 17;
            size_t j = (size_t)(state % (i + 1));
            size_t t = order[i]; order[i] = order[j]; order[j] = t;
        }
        for (size_t k = 0; k < count; k++) {
            struct loop *loop = __start_loops + order[k];
            loop->run(warming);
            double start = now();
            clock_chain(ticks);
            double middle = now();
            long sum = loop->run(passes);
            double end = now();
            clock_chain(ticks);
            double tick = (middle - start < now() - end ? middle - start : now() - end) / ((double)ticks * 12.0);
            times[order[k] * rounds + (size_t)round] = (end - middle) / (double)passes / tick;
            if (sum != loop->additions * passes) {
                printf("%s %ld %ld returned %ld, not %ld\n", loop->name, loop->length, loop->lead, sum, loop->additions * passes);
                return 1;
            }
        }
    }
    double after = cycle();
    printf("a cycle of the clock: %.4f ns before, %.4f ns after\n", before, after);
    printf("cycles for a pass, each run against the clock chain run before and after it, median of %d rounds,\n", rounds);
    printf("by the number of no-ops before the additions (0 first)\n");
    printf("loop, instructions in a pass\n");
    for (size_t i = 0; i < count; i++) {
        struct loop *loop = __start_loops + i;
        qsort(times + i * rounds, rounds, sizeof(double), ascending);
        if (loop->lead == 0) printf("%s%s %2ld ", i ? "\n" : "", loop->name, loop->length);
        printf(" %5.2f", times[i * rounds + rounds / 2]);
    }
    printf("\n");
    return 0;
}
