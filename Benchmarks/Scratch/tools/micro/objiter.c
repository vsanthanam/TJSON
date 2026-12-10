#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

struct value {
    unsigned long long tag;
    unsigned long long payload;
    struct value *next;
};

struct loop {
    const char *name;
    unsigned long long (*run)(struct value *, long);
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

static void measure(long keys, int rounds) {
    size_t count = (size_t)(__stop_loops - __start_loops);
    long walks = 262144 / keys;
    struct value *values = aligned_alloc(4096, (((size_t)keys * 2 + 2) * sizeof(struct value) + 4095) & ~(size_t)4095);
    struct value *object = values;
    struct value *first = values + 1;
    double *times = malloc(sizeof(double) * count * (size_t)rounds);
    size_t *order = malloc(sizeof(size_t) * count);
    unsigned long long state = 88172645463325252ULL;
    for (long key = 0; key < keys; key++) {
        first[key * 2].tag = (7ULL << 8) | 5;
        first[key * 2].payload = 0;
        first[key * 2].next = first + key * 2 + 1;
        first[key * 2 + 1].tag = 4;
        first[key * 2 + 1].payload = (unsigned long long)key;
        first[key * 2 + 1].next = key + 1 < keys ? first + key * 2 + 2 : first;
    }
    object->tag = ((unsigned long long)keys << 8) | 7;
    object->payload = (unsigned long long)(first + (keys - 1) * 2);
    object->next = object;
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
            double start = now();
            unsigned long long sum = __start_loops[index].run(object, walks);
            times[index * (size_t)rounds + (size_t)round] = (now() - start) / (double)(walks * keys);
            if (sum != (unsigned long long)walks * (unsigned long long)(keys * (keys - 1) / 2)) {
                printf("%s returned a wrong sum\n", __start_loops[index].name);
                exit(1);
            }
        }
    }
    double after = cycle();
    double clock = before < after ? before : after;
    printf("== %ld keys, %ld walks a run, %d runs in a new order each round; a cycle is %.4f ns before and %.4f ns after\n", keys, walks, rounds, before, after);
    printf("loop    least  median    90th   ns for a key; then least and median in cycles for a walk of the object\n");
    for (size_t index = 0; index < count; index++) {
        double *t = times + index * (size_t)rounds;
        qsort(t, (size_t)rounds, sizeof(double), ascending);
        printf("%-6s %6.3f  %6.3f  %6.3f   %8.1f  %8.1f\n", __start_loops[index].name, t[0], t[rounds / 2], t[rounds * 9 / 10], t[0] * (double)keys / clock, t[rounds / 2] * (double)keys / clock);
    }
    free(values);
    free(times);
    free(order);
}

int main(void) {
    measure(8, 61);
    measure(64, 61);
    measure(1024, 61);
    return 0;
}
