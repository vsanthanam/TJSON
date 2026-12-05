#define _GNU_SOURCE 1
#include <dlfcn.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>
#if defined(__APPLE__)
#include <mach/mach.h>
#else
#include <ucontext.h>
#endif

#define CAP (1 << 22)
static uint64_t *samples;
static volatile size_t count;
static volatile int stopped;

static void record(uint64_t pc) {
    size_t i = count;
    if (i < CAP) {
        samples[i] = pc;
        count = i + 1;
    }
}

#if defined(__APPLE__)
static mach_port_t target;

static void *sampler(void *arg) {
    while (!stopped) {
        usleep(200);
        if (thread_suspend(target) != KERN_SUCCESS) continue;
#if defined(__x86_64__)
        x86_thread_state64_t state;
        mach_msg_type_number_t size = x86_THREAD_STATE64_COUNT;
        if (thread_get_state(target, x86_THREAD_STATE64, (thread_state_t)&state, &size) == KERN_SUCCESS) {
            record((uint64_t)state.__rip);
        }
#else
        arm_thread_state64_t state;
        mach_msg_type_number_t size = ARM_THREAD_STATE64_COUNT;
        if (thread_get_state(target, ARM_THREAD_STATE64, (thread_state_t)&state, &size) == KERN_SUCCESS) {
            record((uint64_t)arm_thread_state64_get_pc(state));
        }
#endif
        thread_resume(target);
    }
    return NULL;
}

static void start(void) {
    pthread_t thread;
    target = mach_thread_self();
    pthread_create(&thread, NULL, sampler, NULL);
}

static void stop(void) {
    stopped = 1;
    usleep(20000);
}
#else
static void on_prof(int sig, siginfo_t *info, void *ctx) {
    ucontext_t *uc = (ucontext_t *)ctx;
#if defined(__x86_64__)
    record((uint64_t)uc->uc_mcontext.gregs[REG_RIP]);
#else
    record((uint64_t)uc->uc_mcontext.pc);
#endif
}

static void start(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_sigaction = on_prof;
    sa.sa_flags = SA_SIGINFO | SA_RESTART;
    sigaction(SIGPROF, &sa, NULL);
    struct itimerval it = {{0, 200}, {0, 200}};
    setitimer(ITIMER_PROF, &it, NULL);
}

static void stop(void) {
    struct itimerval off = {{0, 0}, {0, 0}};
    setitimer(ITIMER_PROF, &off, NULL);
}
#endif

static int cmp(const void *a, const void *b) {
    uint64_t x = *(const uint64_t *)a, y = *(const uint64_t *)b;
    return x < y ? -1 : x > y;
}

static void dump(void) {
    stop();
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
    start();
    atexit(dump);
}
