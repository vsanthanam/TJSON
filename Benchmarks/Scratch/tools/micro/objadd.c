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
    double before = cycle();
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
    double after = cycle();
    double clock = before < after ? before : after;
    printf("== %ld passes a run, %d runs in a new order each round; a cycle is %.4f ns before and %.4f ns after\n", passes, rounds, before, after);
    printf("loop       least    10th  median    90th   ns for a pass; then the same in cycles\n");
    enum { forms = 16, bins = 64 };
    char names[forms][8];
    long counts[forms][bins];
    int known = 0;
    memset(counts, 0, sizeof(counts));
    for (size_t index = 0; index < count; index++) {
        double *t = times + index * (size_t)rounds;
        const char *name = __start_loops[index].name;
        int form = 0;
        while (form < known && strncmp(names[form], name, 5) != 0) form++;
        if (form == known && known < forms) {
            memcpy(names[form], name, 5);
            names[form][5] = 0;
            known++;
        }
        if (form < forms) {
            for (int round = 0; round < rounds; round++) {
                long bin = (long)(t[round] / clock * 2.0 + 0.5);
                counts[form][bin < bins ? bin : bins - 1]++;
            }
        }
        qsort(t, (size_t)rounds, sizeof(double), ascending);
        printf("%-9s %6.3f  %6.3f  %6.3f  %6.3f   %5.2f  %5.2f  %5.2f  %5.2f\n", name, t[0], t[rounds / 10], t[rounds / 2], t[rounds * 9 / 10], t[0] / clock, t[rounds / 10] / clock, t[rounds / 2] / clock, t[rounds * 9 / 10] / clock);
    }
    printf("runs by cycles for a pass, to the nearest half, over every start\n");
    for (int form = 0; form < known; form++) {
        printf("%s ", names[form]);
        for (int bin = 0; bin < bins; bin++) {
            if (counts[form][bin] > 0) printf(" %g:%ld", bin / 2.0, counts[form][bin]);
        }
        printf("\n");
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
