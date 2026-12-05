// camwatch.c - 实体键入口: 三击主页键 / 触摸右上角长按 启动相机页
// 输入设备按能力自动识别 (不依赖 event 编号)
#include <stdio.h>
#include <stdlib.h>
#include <stdarg.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <time.h>
#include <errno.h>
#include <sys/poll.h>
#include <linux/input.h>

#ifndef KEY_HOME
#define KEY_HOME 102
#endif

static int box_x0 = 400, box_y0 = 0, box_x1 = 480, box_y1 = 80;
static int hold_ms = 1500;
static int click_ms = 600;      // 连击判定窗口：仅用于三击主页键，不响应双击电源
static const char *cmd = NULL;
static const char *logpath = "/userdisk/cam/camwatch.log";

struct Dev {
    int fd;
    const char *name;
    int is_touch;
};
static struct Dev devs[8];
static int ndev = 0;

static int t_xmin = 0, t_xmax = 479, t_ymin = 0, t_ymax = 959, t_swap = 0;

#define TBIT(bit, arr) ((((const unsigned char *)(arr))[(bit) / 8] >> ((bit) % 8)) & 1)

static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000.0 + ts.tv_nsec / 1e6;
}

static void logmsg(const char *fmt, ...) {
    char buf[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    time_t t = time(NULL);
    struct tm tmv;
    localtime_r(&t, &tmv);
    char ts[64];
    strftime(ts, sizeof(ts), "%Y-%m-%d %H:%M:%S", &tmv);
    FILE *f = fopen(logpath, "a");
    if (f) {
        fprintf(f, "%s %s\n", ts, buf);
        fclose(f);
    }
}

static int camera_running(void) {
    DIR *d = opendir("/proc");
    if (!d) return 0;
    struct dirent *e;
    int found = 0;
    while ((e = readdir(d))) {
        if (e->d_name[0] < '0' || e->d_name[0] > '9') continue;
        char p[64], comm[64];
        snprintf(p, sizeof(p), "/proc/%s/comm", e->d_name);
        int fd = open(p, O_RDONLY);
        if (fd < 0) continue;
        int n = (int)read(fd, comm, sizeof(comm) - 1);
        close(fd);
        if (n <= 0) continue;
        comm[n] = 0;
        char *nl = strchr(comm, '\n');
        if (nl) *nl = 0;
        if (!strcmp(comm, "camera")) { found = 1; break; }
    }
    closedir(d);
    return found;
}

static double last_fire = -10000;

static void fire(const char *why) {
    double t = now_ms();
    if (t - last_fire < 5000) return;
    if (camera_running()) {
        logmsg("trigger ignored (%s): camera already running", why);
        return;
    }
    last_fire = t;
    logmsg("trigger camera (%s)", why);
    if (cmd) system(cmd);
    else system("setsid sh /userdisk/cam/camera.sh >/userdisk/cam/entry.log 2>&1 &");
}

static void add_fd(int fd, const char *name, int is_touch) {
    if (ndev >= 8) { close(fd); return; }
    devs[ndev].fd = fd;
    devs[ndev].name = name;
    devs[ndev].is_touch = is_touch;
    ndev++;
}

static int scale_axis(int v, int vmin, int vmax, int outmax) {
    if (vmax <= vmin) return v;
    int r = (v - vmin) * outmax / (vmax - vmin);
    if (r < 0) r = 0;
    if (r > outmax) r = outmax;
    return r;
}

// 按能力扫描输入设备: 主页键 + 触摸屏
static void scan_inputs(void) {
    int touch_fd = -1, touch_score = -1;
    char touch_name[64] = "";
    for (int i = 0; i < 32; i++) {
        char path[32];
        snprintf(path, sizeof(path), "/dev/input/event%d", i);
        int fd = open(path, O_RDONLY | O_NONBLOCK);
        if (fd < 0) continue;
        char name[64];
        name[0] = 0;
        ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name);
        unsigned long absbits[16], keybits[128];
        memset(absbits, 0, sizeof(absbits));
        memset(keybits, 0, sizeof(keybits));
        ioctl(fd, EVIOCGBIT(EV_ABS, sizeof(absbits)), absbits);
        ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(keybits)), keybits);

        int has_mt = TBIT(ABS_MT_POSITION_X, absbits) && TBIT(ABS_MT_POSITION_Y, absbits);
        int has_st = TBIT(BTN_TOUCH, keybits) && TBIT(ABS_X, absbits);
        if (has_mt || has_st) {
            int score = (has_mt ? 4 : 2) + ((strstr(name, "hyn") || strstr(name, "ts")) ? 4 : 0);
            if (score > touch_score) {
                if (touch_fd >= 0) close(touch_fd);
                touch_fd = fd;
                touch_score = score;
                snprintf(touch_name, sizeof(touch_name), "%s", name);
            } else {
                close(fd);
            }
            continue;
        }
        if (TBIT(KEY_HOME, keybits)) {
            add_fd(fd, "home", 0);
            printf("listen %s (home %s)\n", path, name);
            continue;
        }
        close(fd);
    }
    if (touch_fd >= 0) {
        struct input_absinfo ai;
        int hx = 0, hy = 0;
        if (ioctl(touch_fd, EVIOCGABS(ABS_MT_POSITION_X), &ai) == 0) {
            t_xmin = ai.minimum; t_xmax = ai.maximum; hx = 1;
        }
        if (ioctl(touch_fd, EVIOCGABS(ABS_MT_POSITION_Y), &ai) == 0) {
            t_ymin = ai.minimum; t_ymax = ai.maximum; hy = 1;
        }
        if (!hx && ioctl(touch_fd, EVIOCGABS(ABS_X), &ai) == 0) {
            t_xmin = ai.minimum; t_xmax = ai.maximum; hx = 1;
        }
        if (!hy && ioctl(touch_fd, EVIOCGABS(ABS_Y), &ai) == 0) {
            t_ymin = ai.minimum; t_ymax = ai.maximum; hy = 1;
        }
        int xr = t_xmax - t_xmin, yr = t_ymax - t_ymin;
        t_swap = (xr > 0 && yr > 0 && xr > yr * 2) ? 1 : 0;
        add_fd(touch_fd, "touch", 1);
        printf("listen touch %s x=%d..%d y=%d..%d swap=%d\n",
               touch_name, t_xmin, t_xmax, t_ymin, t_ymax, t_swap);
    }
}

static void close_all(void) {
    for (int i = 0; i < ndev; i++) {
        if (devs[i].fd >= 0) close(devs[i].fd);
        devs[i].fd = -1;
    }
    ndev = 0;
}

int main(int argc, char **argv) {
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--box") && i + 4 < argc) {
            box_x0 = atoi(argv[++i]); box_y0 = atoi(argv[++i]);
            box_x1 = atoi(argv[++i]); box_y1 = atoi(argv[++i]);
        } else if (!strcmp(argv[i], "--hold") && i + 1 < argc) {
            hold_ms = atoi(argv[++i]);
        } else if (!strcmp(argv[i], "--cmd") && i + 1 < argc) {
            cmd = argv[++i];
        } else if (!strcmp(argv[i], "--log") && i + 1 < argc) {
            logpath = argv[++i];
        }
    }

    scan_inputs();
    if (ndev == 0) { fprintf(stderr, "no input devices\n"); return 1; }
    fflush(stdout);
    logmsg("camwatch start devs=%d touchbox=%d,%d-%d,%d hold=%d",
           ndev, box_x0, box_y0, box_x1, box_y1, hold_ms);

    int tx = -1, ty = -1;
    int down = 0, fired = 0;
    double touch_t0 = 0;
    int home_cnt = 0;
    double last_press_home = -10000;

    for (;;) {
        struct pollfd pfds[8];
        if (ndev == 0) {
            // 没有可用设备时退避后重新扫描, 避免空转
            usleep(500 * 1000);
            scan_inputs();
            if (ndev == 0) continue;
        }
        for (int i = 0; i < ndev; i++) {
            pfds[i].fd = devs[i].fd;
            pfds[i].events = POLLIN;
            pfds[i].revents = 0;
        }
        int r = poll(pfds, ndev, 50);
        if (r < 0) {
            if (errno == EINTR) continue;
            break;
        }
        if (r > 0) {
            int dead = 0;
            for (int i = 0; i < ndev; i++) {
                if (pfds[i].revents & (POLLHUP | POLLERR | POLLNVAL)) {
                    dead = 1;
                    continue;
                }
                if (!(pfds[i].revents & POLLIN)) continue;
                struct input_event ev;
                while (read(devs[i].fd, &ev, sizeof(ev)) == sizeof(ev)) {
                    if (!devs[i].is_touch) {
                        if (ev.type == EV_KEY && ev.value == 1 && ev.code == KEY_HOME) {
                            double t = now_ms();
                            if (t - last_press_home < click_ms) home_cnt++;
                            else home_cnt = 1;
                            last_press_home = t;
                            logmsg("home press n=%d", home_cnt);
                            if (home_cnt >= 3) {
                                home_cnt = 0;
                                last_press_home = -10000;
                                fire("home x3");
                            }
                        }
                        continue;
                    }
                    if (ev.type == EV_ABS) {
                        if (ev.code == ABS_MT_POSITION_X || ev.code == ABS_X) tx = ev.value;
                        else if (ev.code == ABS_MT_POSITION_Y || ev.code == ABS_Y) ty = ev.value;
                    } else if (ev.type == EV_KEY && ev.code == BTN_TOUCH) {
                        if (ev.value) { down = 1; fired = 0; touch_t0 = now_ms(); }
                        else down = 0;
                    }
                }
            }
            if (dead) {
                // 设备被移除: 关闭并退避后重新打开, 防止 poll 立即返回导致忙等
                logmsg("input device removed, reopening");
                close_all();
                usleep(500 * 1000);
                scan_inputs();
                if (ndev == 0) usleep(1000 * 1000);
                continue;
            }
        }
        if (down && !fired) {
            int px, py;
            if (t_swap) {
                px = scale_axis(ty, t_ymin, t_ymax, 479);
                py = scale_axis(tx, t_xmin, t_xmax, 959);
            } else {
                px = scale_axis(tx, t_xmin, t_xmax, 479);
                py = scale_axis(ty, t_ymin, t_ymax, 959);
            }
            int inbox = px >= box_x0 && px <= box_x1 && py >= box_y0 && py <= box_y1;
            if (!inbox) {
                fired = 1;
            } else if (now_ms() - touch_t0 >= hold_ms) {
                fired = 1;
                fire("touch corner");
            }
        }
    }
    return 0;
}
