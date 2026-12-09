// usage: cursor : times each variant of cursor.S and prints the spread of its time for a pass
#define _GNU_SOURCE
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef void (*chain)(void *, long);
#define VARIANTS(X) \
    X(chain_yy_0, "loads doc+0x50, stores [reg]        ") \
    X(chain_f5_0, "loads and stores doc+0x50           ") \
    X(chain_dc_0, "first load doc+0x50, the rest [reg] ") \
    X(chain_ed_0, "loads doc+0x50, stores [reg per pass]") \
    X(chain_pp_0, "loads and stores [reg]              ") \
    X(chain_yy_8, "loads doc+0x50, stores [reg]        ") \
    X(chain_f5_8, "loads and stores doc+0x50           ") \
    X(chain_dc_8, "first load doc+0x50, the rest [reg] ") \
    X(chain_ed_8, "loads doc+0x50, stores [reg per pass]") \
    X(chain_pp_8, "loads and stores [reg]              ") \
    X(chain_yy_8_24, "loads doc+0x50, stores [reg]        ") \
    X(chain_f5_8_24, "loads and stores doc+0x50           ") \
    X(chain_dc_8_24, "first load doc+0x50, the rest [reg] ") \
    X(chain_yy_8_40, "loads doc+0x50, stores [reg]        ") \
    X(chain_f5_8_40, "loads and stores doc+0x50           ") \
    X(chain_dc_8_40, "first load doc+0x50, the rest [reg] ")
#define DECLARE(name, text) extern void name(void *, long);
VARIANTS(DECLARE)
#define ENTRY(name, text) { #name, text, name },
static const struct { const char *name, *text; chain run; } variants[] = { VARIANTS(ENTRY) };
enum { count = sizeof variants / sizeof variants[0] };

struct document { char pad[0x50]; char *cur; char *end; };

static double now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1e9 + t.tv_nsec;
}

static int ascending(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return x < y ? -1 : x > y;
}

static void measure(long passes, int rounds) {
    size_t bytes = (size_t)passes * 0x30 + 4096;
    char *buffer = aligned_alloc(4096, (bytes + 4095) & ~(size_t)4095);
    struct document *doc = aligned_alloc(64, 128);
    double *times = malloc(sizeof(double) * count * rounds);
    memset(buffer, 0, bytes);
    memset(doc, 0, 128);
    for (int round = -3; round < rounds; round++) {
        for (int i = 0; i < count; i++) {
            doc->cur = buffer;
            doc->end = (char *)-1;
            double start = now();
            variants[i].run(doc, passes);
            double elapsed = (now() - start) / passes;
            if (round >= 0) times[i * rounds + round] = elapsed;
        }
    }
    printf("== %ld passes a run, %d runs; ns for a pass\n", passes, rounds);
    printf("%-13s %-37s %7s %7s %7s %7s %7s  %s\n", "variant", "", "least", "10th", "median", "90th", "most", "runs within 3% of the least");
    for (int i = 0; i < count; i++) {
        double *t = times + i * rounds;
        qsort(t, rounds, sizeof(double), ascending);
        int near = 0;
        for (int r = 0; r < rounds; r++) near += t[r] <= t[0] * 1.03;
        printf("%-13s %-37s %7.3f %7.3f %7.3f %7.3f %7.3f  %d of %d\n", variants[i].name, variants[i].text,
               t[0], t[rounds / 10], t[rounds / 2], t[rounds * 9 / 10], t[rounds - 1], near, rounds);
    }
    free(times);
    free(doc);
    free(buffer);
}

int main(void) {
    measure(200000, 301);
    measure(5000, 3001);
    return 0;
}
