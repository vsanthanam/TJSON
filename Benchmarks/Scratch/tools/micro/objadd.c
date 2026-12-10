#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

struct doc {
    char pad[0x50];
    char *cur;
    char *end;
    char *keys;
};

struct loop {
    const char *name;
    void (*run)(struct doc *, long);
};

extern struct loop __start_loops[], __stop_loops[];

static double now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec * 1e9 + (double)t.tv_nsec;
}

static int ascending(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

static void measure(long passes, int rounds) {
    size_t count = (size_t)(__stop_loops - __start_loops);
    size_t bytes = ((size_t)passes * 2 + 2) * 24 + 4096;
    char *buffer = aligned_alloc(4096, (bytes + 4095) & ~(size_t)4095);
    double *times = malloc(sizeof(double) * count * (size_t)rounds);
    size_t *order = malloc(sizeof(size_t) * count);
    struct doc *doc = aligned_alloc(64, 256);
    unsigned long long state = 88172645463325252ULL;
    memset(buffer, 0, bytes);
    memset(doc, 0, 256);
    doc->end = buffer + bytes;
    doc->keys = buffer;
    for (size_t index = 0; index < count; index++) order[index] = index;
    for (int round = 0; round < rounds; round++) {
        for (size_t left = count; left > 1; left--) {
            state ^= state << 13;
            state ^= state >> 7;
            state ^= state << 17;
            size_t pick = (size_t)(state % left);
            size_t held = order[left - 1];
            order[left - 1] = order[pick];
            order[pick] = held;
        }
        for (size_t step = 0; step < count; step++) {
            size_t index = order[step];
            doc->cur = buffer;
            double start = now();
            __start_loops[index].run(doc, passes);
            times[index * (size_t)rounds + (size_t)round] = (now() - start) / (double)passes;
            if (doc->cur != buffer + ((size_t)passes * 2 + 1) * 24) {
                printf("%s did not finish\n", __start_loops[index].name);
                exit(1);
            }
        }
    }
    printf("== %ld passes a run, %d runs in a new order each round; ns for a pass\n", passes, rounds);
    printf("loop       least    10th  median    90th\n");
    for (size_t index = 0; index < count; index++) {
        double *t = times + index * (size_t)rounds;
        qsort(t, (size_t)rounds, sizeof(double), ascending);
        printf("%-9s %6.3f  %6.3f  %6.3f  %6.3f\n", __start_loops[index].name, t[0], t[rounds / 10], t[rounds / 2], t[rounds * 9 / 10]);
    }
    free(buffer);
    free(times);
    free(order);
    free(doc);
}

int main(void) {
    measure(200000, 61);
    measure(5000, 301);
    return 0;
}
