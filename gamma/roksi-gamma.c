// roksi-gamma — software monitor gamma for Rocksy / driftwm.
//
// driftwm implements zwlr_gamma_control_v1, so a client can hand the
// compositor a per-output gamma ramp.  This little daemon keeps that ramp
// alive (the compositor drops it when the client disconnects) and re-applies
// it whenever the value in ~/.cache/roksi/gamma changes:
//
//   roksi-gamma --set 25   write the value, signal the daemon, start it if
//                          nothing is running yet
//   roksi-gamma --get      print the saved value
//   roksi-gamma --daemon   run in the foreground (the shell starts this)
//
// The value is a percentage: 100 is the untouched monitor, 25 is a dim
// screen at a quarter of the original output.  The ramp is linear on all
// three channels, i.e. this is brightness through the gamma table, not the
// monitor's backlight.

#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>
#include <wayland-client.h>

#include "wlr-gamma-control-unstable-v1-client-protocol.h"

#ifndef MFD_CLOEXEC
#define MFD_CLOEXEC 0x0001U
#endif

#define GAMMA_MIN 5
#define GAMMA_MAX 100
#define GAMMA_DEFAULT 25

struct output {
    struct wl_list link;
    uint32_t name;
    struct wl_output *wl_output;
    struct zwlr_gamma_control_v1 *control;
    uint32_t gamma_size;
    uint32_t failed_size;
    int control_failed;
};

static struct wl_display *display;
static struct wl_registry *registry;
static struct zwlr_gamma_control_manager_v1 *gamma_manager;
static struct wl_list outputs;
static double gamma_scale = GAMMA_DEFAULT / 100.0;
static volatile sig_atomic_t reload_gamma = 0;
static volatile sig_atomic_t stop_daemon = 0;
static int signal_pipe[2] = {-1, -1};
static char cache_file[PATH_MAX];
static char pid_file[PATH_MAX];
static char log_file[PATH_MAX];
static int pid_fd = -1;

static void make_paths(void) {
    const char *home = getenv("HOME");
    const char *cache = getenv("XDG_CACHE_HOME");
    const char *runtime = getenv("XDG_RUNTIME_DIR");
    if (home == NULL || *home == '\0') home = "/tmp";
    if (cache != NULL && *cache != '\0') {
        snprintf(cache_file, sizeof cache_file, "%s/roksi/gamma", cache);
        snprintf(log_file, sizeof log_file, "%s/roksi/gamma.log", cache);
    } else {
        snprintf(cache_file, sizeof cache_file, "%s/.cache/roksi/gamma", home);
        snprintf(log_file, sizeof log_file, "%s/.cache/roksi/gamma.log", home);
    }
    if (runtime != NULL && *runtime != '\0') {
        snprintf(pid_file, sizeof pid_file, "%s/roksi-gamma.pid", runtime);
    } else {
        snprintf(pid_file, sizeof pid_file, "/tmp/roksi-gamma-%ld.pid", (long)getuid());
    }
}

static void ensure_parent(const char *path) {
    char dir[PATH_MAX];
    snprintf(dir, sizeof dir, "%s", path);
    char *slash = strrchr(dir, '/');
    if (slash == NULL) return;
    *slash = '\0';
    if (dir[0] == '\0') return;
    if (mkdir(dir, 0755) != 0 && errno != EEXIST) {
        fprintf(stderr, "roksi-gamma: mkdir %s: %s\n", dir, strerror(errno));
    }
}

static double read_scale(void) {
    FILE *f = fopen(cache_file, "r");
    int value = (int)lround(gamma_scale * 100.0);
    if (f != NULL) {
        if (fscanf(f, "%d", &value) != 1) value = (int)lround(gamma_scale * 100.0);
        fclose(f);
    }
    if (value < GAMMA_MIN) value = GAMMA_MIN;
    if (value > GAMMA_MAX) value = GAMMA_MAX;
    return value / 100.0;
}

static int write_cache(int value) {
    ensure_parent(cache_file);
    char tmp[PATH_MAX];
    snprintf(tmp, sizeof tmp, "%s.tmp.%ld", cache_file, (long)getpid());
    FILE *f = fopen(tmp, "w");
    if (f == NULL) return -1;
    fprintf(f, "%d\n", value);
    if (fclose(f) != 0) {
        unlink(tmp);
        return -1;
    }
    if (rename(tmp, cache_file) != 0) {
        unlink(tmp);
        return -1;
    }
    return 0;
}

static pid_t read_pid(void) {
    FILE *f = fopen(pid_file, "r");
    if (f == NULL) return -1;
    long value = -1;
    if (fscanf(f, "%ld", &value) != 1) value = -1;
    fclose(f);
    if (value <= 1) return -1;
    pid_t pid = (pid_t)value;
    if (kill(pid, 0) != 0) return -1;
    return pid;
}

static void apply_gamma(struct output *output) {
    if (output->control == NULL || output->gamma_size == 0) return;
    const uint32_t size = output->gamma_size;
    const size_t bytes = (size_t)size * 3 * sizeof(uint16_t);
    int fd = memfd_create("roksi-gamma", MFD_CLOEXEC);
    if (fd < 0) {
        fprintf(stderr, "roksi-gamma: memfd_create: %s\n", strerror(errno));
        return;
    }
    if (ftruncate(fd, (off_t)bytes) != 0) {
        fprintf(stderr, "roksi-gamma: ftruncate: %s\n", strerror(errno));
        close(fd);
        return;
    }
    uint16_t *ramp = mmap(NULL, bytes, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (ramp == MAP_FAILED) {
        fprintf(stderr, "roksi-gamma: mmap: %s\n", strerror(errno));
        close(fd);
        return;
    }
    for (uint32_t i = 0; i < size; i++) {
        double x = size > 1 ? (double)i / (double)(size - 1) : 1.0;
        uint16_t value = (uint16_t)lround(65535.0 * gamma_scale * x);
        ramp[i] = value;
        ramp[size + i] = value;
        ramp[2 * size + i] = value;
    }
    munmap(ramp, bytes);
    zwlr_gamma_control_v1_set_gamma(output->control, fd);
    close(fd);
}

static void apply_all(void) {
    struct output *output;
    wl_list_for_each(output, &outputs, link) apply_gamma(output);
}

static void gamma_size(void *data, struct zwlr_gamma_control_v1 *control, uint32_t size) {
    (void)control;
    struct output *output = data;
    output->gamma_size = size;
    apply_gamma(output);
}

static void gamma_failed(void *data, struct zwlr_gamma_control_v1 *control) {
    (void)control;
    struct output *output = data;
    fprintf(stderr, "roksi-gamma: output %u rejected the gamma ramp (size=%u)\n",
            output->name, output->gamma_size);
    /* The ramp size we cached may be stale (compositor sent gamma_size
     * before the backend populated the real LUT size, e.g. daemon started
     * during session startup). Recreate the control once per size so a
     * fresh gamma_size event arrives; the main loop does the destroy after
     * dispatch returns. If the same size fails again, leave it alone. */
    if (output->gamma_size != output->failed_size) {
        output->failed_size = output->gamma_size;
        output->control_failed = 1;
    }
}

static const struct zwlr_gamma_control_v1_listener gamma_listener = {
    .gamma_size = gamma_size,
    .failed = gamma_failed,
};

static void add_control(struct output *output) {
    if (gamma_manager == NULL || output->control != NULL) return;
    output->control =
        zwlr_gamma_control_manager_v1_get_gamma_control(gamma_manager, output->wl_output);
    zwlr_gamma_control_v1_add_listener(output->control, &gamma_listener, output);
}

static void registry_global(void *data, struct wl_registry *reg, uint32_t name,
                            const char *interface, uint32_t version) {
    (void)data;
    if (strcmp(interface, wl_output_interface.name) == 0) {
        struct output *output = calloc(1, sizeof *output);
        if (output == NULL) return;
        output->name = name;
        output->wl_output =
            wl_registry_bind(reg, name, &wl_output_interface, version < 4 ? version : 4);
        wl_list_insert(&outputs, &output->link);
        add_control(output);
    } else if (strcmp(interface, zwlr_gamma_control_manager_v1_interface.name) == 0) {
        gamma_manager = wl_registry_bind(reg, name,
                                         &zwlr_gamma_control_manager_v1_interface,
                                         version < 1 ? version : 1);
        struct output *output;
        wl_list_for_each(output, &outputs, link) add_control(output);
    }
}

static void registry_global_remove(void *data, struct wl_registry *reg, uint32_t name) {
    (void)data;
    (void)reg;
    struct output *output;
    struct output *tmp;
    wl_list_for_each_safe(output, tmp, &outputs, link) {
        if (output->name != name) continue;
        if (output->control != NULL) zwlr_gamma_control_v1_destroy(output->control);
        if (output->wl_output != NULL) wl_output_destroy(output->wl_output);
        wl_list_remove(&output->link);
        free(output);
        break;
    }
}

static const struct wl_registry_listener registry_listener = {
    .global = registry_global,
    .global_remove = registry_global_remove,
};

static void signal_byte(unsigned char byte) {
    if (signal_pipe[1] >= 0) {
        ssize_t ignored = write(signal_pipe[1], &byte, 1);
        (void)ignored;
    }
}

static void on_hup(int signal_number) {
    (void)signal_number;
    reload_gamma = 1;
    signal_byte(1);
}

static void on_term(int signal_number) {
    (void)signal_number;
    stop_daemon = 1;
    signal_byte(2);
}

static int signal_ready(int fd, uint32_t mask, void *data) {
    (void)mask;
    (void)data;
    unsigned char buffer[32];
    while (read(fd, buffer, sizeof buffer) > 0) {
    }
    if (reload_gamma) {
        reload_gamma = 0;
        gamma_scale = read_scale();
        apply_all();
        if (display != NULL) wl_display_flush(display);
    }
    return 0;
}

static int lock_daemon(void) {
    pid_fd = open(pid_file, O_RDWR | O_CREAT, 0644);
    if (pid_fd < 0) {
        fprintf(stderr, "roksi-gamma: open %s: %s\n", pid_file, strerror(errno));
        return -1;
    }
    if (flock(pid_fd, LOCK_EX | LOCK_NB) != 0) {
        close(pid_fd);
        pid_fd = -1;
        return -1;
    }
    if (ftruncate(pid_fd, 0) != 0) {
        fprintf(stderr, "roksi-gamma: ftruncate pid: %s\n", strerror(errno));
        close(pid_fd);
        pid_fd = -1;
        return -1;
    }
    char buffer[32];
    int length = snprintf(buffer, sizeof buffer, "%ld\n", (long)getpid());
    if (write(pid_fd, buffer, (size_t)length) != length) {
        fprintf(stderr, "roksi-gamma: write pid: %s\n", strerror(errno));
        close(pid_fd);
        pid_fd = -1;
        return -1;
    }
    return 0;
}

static int spawn_daemon(void) {
    pid_t pid = fork();
    if (pid < 0) return -1;
    if (pid == 0) {
        setsid();
        int log = open(log_file, O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (log < 0) log = open("/dev/null", O_WRONLY);
        if (log >= 0) {
            dup2(log, STDIN_FILENO);
            dup2(log, STDOUT_FILENO);
            dup2(log, STDERR_FILENO);
            if (log > STDERR_FILENO) close(log);
        }
        char self[PATH_MAX];
        ssize_t length = readlink("/proc/self/exe", self, sizeof self - 1);
        if (length > 0) {
            self[length] = '\0';
            execl(self, "roksi-gamma", "--daemon", (char *)NULL);
        }
        _exit(127);
    }
    return 0;
}

static int run_daemon(void) {
    make_paths();
    if (lock_daemon() != 0) return 0;
    gamma_scale = read_scale();

    if (pipe2(signal_pipe, O_CLOEXEC | O_NONBLOCK) != 0) {
        signal_pipe[0] = -1;
        signal_pipe[1] = -1;
        fprintf(stderr, "roksi-gamma: pipe2: %s\n", strerror(errno));
    }

    struct sigaction action;
    memset(&action, 0, sizeof action);
    action.sa_handler = on_hup;
    sigemptyset(&action.sa_mask);
    sigaction(SIGHUP, &action, NULL);
    action.sa_handler = on_term;
    sigaction(SIGTERM, &action, NULL);
    sigaction(SIGINT, &action, NULL);
    signal(SIGPIPE, SIG_IGN);

    display = wl_display_connect(NULL);
    if (display == NULL) {
        fprintf(stderr, "roksi-gamma: no Wayland display\n");
        return 1;
    }
    registry = wl_display_get_registry(display);
    wl_registry_add_listener(registry, &registry_listener, NULL);
    if (wl_display_roundtrip(display) < 0) {
        fprintf(stderr, "roksi-gamma: registry roundtrip: %s\n", strerror(errno));
        return 1;
    }
    if (gamma_manager == NULL) {
        fprintf(stderr, "roksi-gamma: compositor has no zwlr_gamma_control_v1\n");
        return 1;
    }
    if (wl_display_roundtrip(display) < 0) {
        fprintf(stderr, "roksi-gamma: gamma roundtrip: %s\n", strerror(errno));
        return 1;
    }
    apply_all();
    wl_display_flush(display);

    const int display_fd = wl_display_get_fd(display);
    while (!stop_daemon) {
        struct pollfd fds[2];
        nfds_t count = 0;
        fds[count].fd = display_fd;
        fds[count].events = POLLIN;
        fds[count].revents = 0;
        count++;
        if (signal_pipe[0] >= 0) {
            fds[count].fd = signal_pipe[0];
            fds[count].events = POLLIN;
            fds[count].revents = 0;
            count++;
        }
        int ready = poll(fds, count, -1);
        if (ready < 0) {
            if (errno == EINTR) continue;
            fprintf(stderr, "roksi-gamma: poll: %s\n", strerror(errno));
            break;
        }
        if (count > 1 && (fds[1].revents & POLLIN)) signal_ready(signal_pipe[0], 0, NULL);
        if (reload_gamma) {
            reload_gamma = 0;
            gamma_scale = read_scale();
            apply_all();
            wl_display_flush(display);
        }
        if (fds[0].revents & (POLLIN | POLLHUP | POLLERR)) {
            if (wl_display_dispatch(display) < 0) {
                if (errno == EINTR) continue;
                fprintf(stderr, "roksi-gamma: dispatch: %s\n", strerror(errno));
                break;
            }
        }
        {
            struct output *output;
            int recreated = 0;
            wl_list_for_each(output, &outputs, link) {
                if (!output->control_failed) continue;
                output->control_failed = 0;
                if (output->control != NULL) {
                    zwlr_gamma_control_v1_destroy(output->control);
                    output->control = NULL;
                }
                output->gamma_size = 0;
                add_control(output);
                recreated = 1;
            }
            if (recreated) wl_display_flush(display);
        }
    }

    struct output *output;
    struct output *tmp;
    wl_list_for_each_safe(output, tmp, &outputs, link) {
        if (output->control != NULL) zwlr_gamma_control_v1_destroy(output->control);
        if (output->wl_output != NULL) wl_output_destroy(output->wl_output);
        wl_list_remove(&output->link);
        free(output);
    }
    if (gamma_manager != NULL) zwlr_gamma_control_manager_v1_destroy(gamma_manager);
    if (registry != NULL) wl_registry_destroy(registry);
    if (signal_pipe[0] >= 0) close(signal_pipe[0]);
    if (signal_pipe[1] >= 0) close(signal_pipe[1]);
    if (display != NULL) wl_display_disconnect(display);
    if (pid_fd >= 0) {
        unlink(pid_file);
        close(pid_fd);
    }
    return 0;
}

static int parse_value(const char *text) {
    char *end = NULL;
    long value = strtol(text, &end, 10);
    if (end == text || *end != '\0') return -1;
    if (value < GAMMA_MIN) value = GAMMA_MIN;
    if (value > GAMMA_MAX) value = GAMMA_MAX;
    return (int)value;
}

static int set_mode(const char *text) {
    int value = parse_value(text);
    if (value < 0) {
        fprintf(stderr, "roksi-gamma: bad value: %s\n", text);
        return 2;
    }
    make_paths();
    if (write_cache(value) != 0) {
        fprintf(stderr, "roksi-gamma: cannot write %s: %s\n", cache_file, strerror(errno));
        return 1;
    }
    pid_t pid = read_pid();
    if (pid > 1) {
        if (kill(pid, SIGHUP) == 0) return 0;
    }
    if (spawn_daemon() != 0) return 1;
    return 0;
}

static int get_mode(void) {
    make_paths();
    FILE *f = fopen(cache_file, "r");
    int value = GAMMA_DEFAULT;
    if (f != NULL) {
        if (fscanf(f, "%d", &value) != 1) value = GAMMA_DEFAULT;
        fclose(f);
    }
    if (value < GAMMA_MIN) value = GAMMA_MIN;
    if (value > GAMMA_MAX) value = GAMMA_MAX;
    printf("%d\n", value);
    return 0;
}

int main(int argc, char **argv) {
    wl_list_init(&outputs);
    if (argc == 3 && strcmp(argv[1], "--set") == 0) return set_mode(argv[2]);
    if (argc == 2 && strcmp(argv[1], "--get") == 0) return get_mode();
    if (argc == 2 && strcmp(argv[1], "--daemon") == 0) return run_daemon();
    fprintf(stderr,
            "usage: roksi-gamma --set PERCENT\n"
            "       roksi-gamma --get\n"
            "       roksi-gamma --daemon\n");
    return 2;
}
