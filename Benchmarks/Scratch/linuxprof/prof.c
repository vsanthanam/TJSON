#define _GNU_SOURCE 1
#include <dlfcn.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#if defined(__APPLE__)
#include <sys/ucontext.h>
#else
#include <ucontext.h>
#endif

#define CAP (1 << 22)
static uint64_t *samples;
static volatile size_t count;
static pthread_t target;

static void on_prof(int sig, siginfo_t *info, void *ctx) {
    if (!pthread_equal(pthread_self(), target)) {
        pthread_kill(target, SIGPROF);
        return;
    }
    ucontext_t *uc = (ucontext_t *)ctx;
#if defined(__APPLE__) && defined(__x86_64__)
    uint64_t pc = (uint64_t)uc->uc_mcontext->__ss.__rip;
#elif defined(__APPLE__)
    uint64_t pc = (uint64_t)__darwin_arm_thread_state64_get_pc(uc->uc_mcontext->__ss);
#elif defined(__x86_64__)
    uint64_t pc = (uint64_t)uc->uc_mcontext.gregs[REG_RIP];
#else
    uint64_t pc = (uint64_t)uc->uc_mcontext.pc;
#endif
    size_t i = count;
    if (i < CAP) {
        samples[i] = pc;
        count = i + 1;
    }
}

static int cmp(const void *a, const void *b) {
    uint64_t x = *(const uint64_t *)a, y = *(const uint64_t *)b;
    return x < y ? -1 : x > y;
}

static void dump(void) {
    struct itimerval off = {{0, 0}, {0, 0}};
    setitimer(ITIMER_PROF, &off, NULL);
    const char *path = getenv("PROF_OUT");
    FILE *f = fopen(path ? path : "prof.out", "w");
    if (!f) return;
    size_t n = count;
    qsort(samples, n, sizeof(uint64_t), cmp);
    size_t i = 0;
    while (i < n) {
        size_t j = i;
        while (j < n && samples[j] == samples[i]) j++;
        Dl_info di;
        if (dladdr((void *)samples[i], &di) && di.dli_fname) {
            fprintf(f, "%zu\t%s\t%llx\n", j - i, di.dli_fname, (unsigned long long)(samples[i] - (uint64_t)di.dli_fbase));
        } else {
            fprintf(f, "%zu\t?\t%llx\n", j - i, (unsigned long long)samples[i]);
        }
        i = j;
    }
    fclose(f);
}

__attribute__((constructor)) static void init(void) {
    samples = malloc(sizeof(uint64_t) * CAP);
    target = pthread_self();
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_sigaction = on_prof;
    sa.sa_flags = SA_SIGINFO | SA_RESTART;
    sigaction(SIGPROF, &sa, NULL);
    struct itimerval it = {{0, 200}, {0, 200}};
    setitimer(ITIMER_PROF, &it, NULL);
    atexit(dump);
}
