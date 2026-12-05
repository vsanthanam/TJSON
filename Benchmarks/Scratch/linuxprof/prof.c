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
#include <crt_externs.h>
#include <mach/mach_time.h>
#include <mach-o/getsect.h>
#include <mach/mach.h>
#else
#include <link.h>
#include <time.h>
#include <ucontext.h>
#endif

#define CAP (1 << 22)
static uint64_t *samples;
static volatile size_t count;
static volatile int stopped;

static uint64_t *callers;
static volatile size_t caller_count;
static uint64_t text_lo, text_hi, stack_hi;

static int in_text(uint64_t a) {
    return a >= text_lo && a < text_hi;
}

static void record(uint64_t pc, uint64_t sp, uint64_t fp, uint64_t lr) {
    size_t i = count;
    if (i < CAP) {
        samples[i] = pc;
        count = i + 1;
    }
    if (in_text(pc) || !text_hi) return;
    uint64_t from = in_text(lr) ? lr : 0;
    if (fp) {
        for (int depth = 0; !from && depth < 64 && fp >= sp && fp + 16 <= stack_hi && !(fp & 7); depth++) {
            uint64_t ret = ((const uint64_t *)fp)[1];
            uint64_t up = ((const uint64_t *)fp)[0];
            if (in_text(ret)) from = ret;
            if (up <= fp) break;
            fp = up;
        }
    } else {
        for (uint64_t p = sp & ~(uint64_t)7; !from && p + 8 <= stack_hi && p < sp + 16384; p += 8) {
            uint64_t v = *(const uint64_t *)p;
            if (in_text(v)) from = v;
        }
    }
    i = caller_count;
    if (from && i < CAP) {
        callers[i] = from;
        caller_count = i + 1;
    }
}

#if defined(__APPLE__)
static mach_port_t target;

static void *sampler(void *arg) {
    mach_timebase_info_data_t base;
    mach_timebase_info(&base);
    uint64_t step = (uint64_t)100000 * base.denom / base.numer;
    uint64_t next = mach_absolute_time() + step;
    while (!stopped) {
        while (mach_absolute_time() < next) {}
        next += step;
        if (thread_suspend(target) != KERN_SUCCESS) continue;
#if defined(__x86_64__)
        x86_thread_state64_t state;
        mach_msg_type_number_t size = x86_THREAD_STATE64_COUNT;
        if (thread_get_state(target, x86_THREAD_STATE64, (thread_state_t)&state, &size) == KERN_SUCCESS) {
            record((uint64_t)state.__rip, (uint64_t)state.__rsp, (uint64_t)state.__rbp, 0);
        }
#else
        arm_thread_state64_t state;
        mach_msg_type_number_t size = ARM_THREAD_STATE64_COUNT;
        if (thread_get_state(target, ARM_THREAD_STATE64, (thread_state_t)&state, &size) == KERN_SUCCESS) {
            record((uint64_t)arm_thread_state64_get_pc(state), (uint64_t)arm_thread_state64_get_sp(state), (uint64_t)arm_thread_state64_get_fp(state), 0);
        }
#endif
        thread_resume(target);
    }
    return NULL;
}

static void bounds(void) {
    unsigned long size = 0;
    const struct mach_header_64 *header = (const struct mach_header_64 *)_NSGetMachExecuteHeader();
    uint8_t *text = getsegmentdata(header, "__TEXT", &size);
    text_lo = (uint64_t)text;
    text_hi = text_lo + size;
    stack_hi = (uint64_t)pthread_get_stackaddr_np(pthread_self());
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
static int on_phdr(struct dl_phdr_info *info, size_t size, void *data) {
    for (int i = 0; i < info->dlpi_phnum; i++) {
        const ElfW(Phdr) *ph = &info->dlpi_phdr[i];
        if (ph->p_type == PT_LOAD && (ph->p_flags & PF_X)) {
            text_lo = info->dlpi_addr + ph->p_vaddr;
            text_hi = text_lo + ph->p_memsz;
        }
    }
    return 1;
}

static void bounds(void) {
    pthread_attr_t attr;
    void *lo = NULL;
    size_t size = 0;
    dl_iterate_phdr(on_phdr, NULL);
    if (pthread_getattr_np(pthread_self(), &attr) == 0) {
        pthread_attr_getstack(&attr, &lo, &size);
        pthread_attr_destroy(&attr);
        stack_hi = (uint64_t)lo + size;
    }
}

static timer_t timer;

static void on_prof(int sig, siginfo_t *info, void *ctx) {
    ucontext_t *uc = (ucontext_t *)ctx;
#if defined(__x86_64__)
    record((uint64_t)uc->uc_mcontext.gregs[REG_RIP], (uint64_t)uc->uc_mcontext.gregs[REG_RSP], 0, 0);
#else
    record((uint64_t)uc->uc_mcontext.pc, (uint64_t)uc->uc_mcontext.sp, 0, (uint64_t)uc->uc_mcontext.regs[30]);
#endif
}

static void start(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_sigaction = on_prof;
    sa.sa_flags = SA_SIGINFO | SA_RESTART;
    sigaction(SIGPROF, &sa, NULL);
    struct sigevent ev;
    memset(&ev, 0, sizeof(ev));
    ev.sigev_notify = SIGEV_SIGNAL;
    ev.sigev_signo = SIGPROF;
    struct itimerspec it = {{0, 100000}, {0, 100000}};
    if (timer_create(CLOCK_MONOTONIC, &ev, &timer) == 0) timer_settime(timer, 0, &it, NULL);
}

static void stop(void) {
    struct itimerspec off = {{0, 0}, {0, 0}};
    timer_settime(timer, 0, &off, NULL);
}
#endif

static int cmp(const void *a, const void *b) {
    uint64_t x = *(const uint64_t *)a, y = *(const uint64_t *)b;
    return x < y ? -1 : x > y;
}

static void emit(FILE *f, uint64_t *list, size_t n, const char *mark) {
    qsort(list, n, sizeof(uint64_t), cmp);
    size_t i = 0;
    while (i < n) {
        size_t j = i;
        while (j < n && list[j] == list[i]) j++;
        Dl_info di;
        if (dladdr((void *)list[i], &di) && di.dli_fname) {
            fprintf(f, "%zu\t%s%s\t%llx\n", j - i, mark, di.dli_fname, (unsigned long long)(list[i] - (uint64_t)di.dli_fbase));
        } else {
            fprintf(f, "%zu\t%s?\t%llx\n", j - i, mark, (unsigned long long)list[i]);
        }
        i = j;
    }
}

static void dump(void) {
    stop();
    const char *path = getenv("PROF_OUT");
    FILE *f = fopen(path ? path : "prof.out", "w");
    if (!f) return;
    emit(f, samples, count, "");
    emit(f, callers, caller_count, "@");
    fclose(f);
}

__attribute__((constructor)) static void init(void) {
    samples = malloc(sizeof(uint64_t) * CAP);
    callers = malloc(sizeof(uint64_t) * CAP);
    bounds();
    start();
    atexit(dump);
}
