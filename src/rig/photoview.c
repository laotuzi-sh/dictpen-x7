// photoview: DRM/KMS 照片浏览器（配合设备自带 ffmpeg 解码）
// 用法: photoview <listfile> [start_index]
// 触摸: 左侧 1/3 上一张, 右侧 1/3 下一张, 中间 退出; 120 秒无操作自动退出
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <stdint.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <linux/input.h>
#include <drm/drm.h>
#include <drm/drm_mode.h>
#include <time.h>
#include <poll.h>
#include <sys/wait.h>

static int drmfd = -1;
static uint32_t fb_id = 0, crtc_id = 0, conn_id = 0;
static void *map = NULL;
static size_t map_size = 0;
static unsigned pitch = 0;
static int W = 480, H = 960;
static struct drm_mode_modeinfo gmode;

static int drm_init(void) {
    struct drm_mode_card_res res;
    for (int ci = 0; ci < 2 && drmfd < 0; ci++) {
        char dev[32];
        snprintf(dev, sizeof(dev), "/dev/dri/card%d", ci);
        int fd = open(dev, O_RDWR);
        if (fd < 0) { fprintf(stderr, "open %s: %s\n", dev, strerror(errno)); continue; }
        ioctl(fd, DRM_IOCTL_SET_MASTER, 0);
        memset(&res, 0, sizeof(res));
        if (ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &res)) { perror("getres"); close(fd); continue; }
        fprintf(stderr, "%s conns=%u crtcs=%u encs=%u fbs=%u\n", dev,
                res.count_connectors, res.count_crtcs, res.count_encoders, res.count_fbs);
        if (res.count_connectors == 0) { close(fd); continue; }
        drmfd = fd;
    }
    if (drmfd < 0) { fprintf(stderr, "no drm device\n"); return -1; }

    uint32_t *conns = calloc(res.count_connectors ? res.count_connectors : 1, 4);
    uint32_t *crtcs = calloc(res.count_crtcs ? res.count_crtcs : 1, 4);
    uint32_t *encs  = calloc(res.count_encoders ? res.count_encoders : 1, 4);
    uint32_t *fbs   = calloc(res.count_fbs ? res.count_fbs : 1, 4);
    res.connector_id_ptr = (uint64_t)(uintptr_t)conns;
    res.crtc_id_ptr = (uint64_t)(uintptr_t)crtcs;
    res.encoder_id_ptr = (uint64_t)(uintptr_t)encs;
    res.fb_id_ptr = (uint64_t)(uintptr_t)fbs;
    if (ioctl(drmfd, DRM_IOCTL_MODE_GETRESOURCES, &res)) { perror("getres2"); return -3; }

    for (uint32_t i = 0; i < res.count_connectors; i++) {
        struct drm_mode_get_connector c;
        memset(&c, 0, sizeof(c));
        c.connector_id = conns[i];
        if (ioctl(drmfd, DRM_IOCTL_MODE_GETCONNECTOR, &c)) { perror("getconn"); continue; }
        fprintf(stderr, "cand conn=%u type=%u conn=%u modes=%u enc=%u\n",
                c.connector_id, c.connector_type, c.connection, c.count_modes, c.encoder_id);
        if (c.connection != 1 || c.count_modes == 0) {
            fprintf(stderr, "conn %u type=%u conn=%u modes=%u skip\n", c.connector_id, c.connector_type, c.connection, c.count_modes);
            continue;
        }
        if (c.connector_type != DRM_MODE_CONNECTOR_DSI) continue;
        struct drm_mode_modeinfo *modes = calloc(c.count_modes, sizeof(*modes));
        c.modes_ptr = (uint64_t)(uintptr_t)modes;
        uint32_t *cp = calloc(c.count_props ? c.count_props : 1, 4);
        uint64_t *cv = calloc(c.count_props ? c.count_props : 1, 8);
        c.props_ptr = (uint64_t)(uintptr_t)cp;
        c.prop_values_ptr = (uint64_t)(uintptr_t)cv;
        if (ioctl(drmfd, DRM_IOCTL_MODE_GETCONNECTOR, &c)) continue;
        gmode = modes[0];
        W = gmode.hdisplay; H = gmode.vdisplay;
        conn_id = conns[i];
        struct drm_mode_get_encoder e;
        memset(&e, 0, sizeof(e));
        e.encoder_id = c.encoder_id;
        if (e.encoder_id && !ioctl(drmfd, DRM_IOCTL_MODE_GETENCODER, &e)) crtc_id = e.crtc_id;
        if (!crtc_id) {
            for (uint32_t k = 0; k < res.count_encoders; k++) {
                struct drm_mode_get_encoder e3;
                memset(&e3, 0, sizeof(e3));
                e3.encoder_id = encs[k];
                if (ioctl(drmfd, DRM_IOCTL_MODE_GETENCODER, &e3)) continue;
                if (e3.possible_crtcs & 1) { crtc_id = crtcs[0]; break; }
            }
        }
        if (!crtc_id && res.count_crtcs) crtc_id = crtcs[0];
        fprintf(stderr, "conn %u type=%u %ux%u enc=%u crtc=%u\n",
                conn_id, c.connector_type, W, H, c.encoder_id, crtc_id);
        free(modes); free(cp); free(cv);
        if (crtc_id) break;
    }
    if (!crtc_id) { fprintf(stderr, "no crtc\n"); return -4; }

    struct drm_mode_create_dumb cd;
    memset(&cd, 0, sizeof(cd));
    cd.width = W; cd.height = H; cd.bpp = 32;
    if (ioctl(drmfd, DRM_IOCTL_MODE_CREATE_DUMB, &cd)) { perror("create_dumb"); return -5; }
    struct drm_mode_map_dumb md;
    memset(&md, 0, sizeof(md));
    md.handle = cd.handle;
    if (ioctl(drmfd, DRM_IOCTL_MODE_MAP_DUMB, &md)) { perror("map_dumb"); return -6; }
    map = mmap(NULL, cd.size, PROT_READ | PROT_WRITE, MAP_SHARED, drmfd, md.offset);
    if (map == MAP_FAILED) { perror("mmap"); return -7; }
    map_size = cd.size; pitch = cd.pitch;
    struct drm_mode_fb_cmd fc;
    memset(&fc, 0, sizeof(fc));
    fc.width = W; fc.height = H; fc.pitch = cd.pitch; fc.bpp = 32; fc.depth = 24; fc.handle = cd.handle;
    if (ioctl(drmfd, DRM_IOCTL_MODE_ADDFB, &fc)) { perror("addfb"); return -8; }
    fb_id = fc.fb_id;
    fprintf(stderr, "drm ok %dx%d pitch=%u\n", W, H, pitch);
    return 0;
}

static int set_crtc(void) {
    struct drm_mode_crtc sc;
    memset(&sc, 0, sizeof(sc));
    sc.crtc_id = crtc_id; sc.fb_id = fb_id;
    sc.set_connectors_ptr = (uint64_t)(uintptr_t)&conn_id;
    sc.count_connectors = 1;
    sc.mode = gmode; sc.mode_valid = 1;
    if (ioctl(drmfd, DRM_IOCTL_MODE_SETCRTC, &sc)) { perror("setcrtc"); return -1; }
    return 0;
}

static int load_rgb(const char *raw, unsigned char *dst, size_t need) {
    int fd = open(raw, O_RDONLY);
    if (fd < 0) return -1;
    size_t got = 0;
    while (got < need) {
        ssize_t n = read(fd, dst + got, need - got);
        if (n <= 0) break;
        got += (size_t)n;
    }
    close(fd);
    return got == need ? 0 : -1;
}

static void blit(const unsigned char *src) {
    // 按实际 pitch 逐行写入, pitch 可能大于 W*4
    size_t pprow = pitch ? (size_t)(pitch / 4) : (size_t)W;
    for (int y = 0; y < H; y++) {
        uint32_t *d = (uint32_t *)map + (size_t)y * pprow;
        const unsigned char *s = src + (size_t)y * W * 3;
        for (int x = 0; x < W; x++) {
            uint32_t r = s[x * 3], g = s[x * 3 + 1], b = s[x * 3 + 2];
            d[x] = (r << 16) | (g << 8) | b;
        }
    }
}

static int open_touch(int *xmax) {
    for (int i = 0; i < 16; i++) {
        char p[32];
        snprintf(p, sizeof(p), "/dev/input/event%d", i);
        int fd = open(p, O_RDONLY | O_NONBLOCK);
        if (fd < 0) continue;
        char name[64] = {0};
        if (ioctl(fd, EVIOCGNAME(sizeof(name)), name) >= 0 && strstr(name, "hyn")) {
            struct input_absinfo ai;
            memset(&ai, 0, sizeof(ai));
            if (ioctl(fd, EVIOCGABS(ABS_MT_POSITION_X), &ai) == 0 && ai.maximum > 0) *xmax = ai.maximum;
            return fd;
        }
        close(fd);
    }
    return -1;
}

static int decode(const char *img) {
    // 用 fork+execl 传参, 避免文件路径拼进 shell 命令导致注入
    char vf[256];
    snprintf(vf, sizeof(vf),
        "transpose=1,scale=%d:%d:force_original_aspect_ratio=decrease,pad=%d:%d:(ow-iw)/2:(oh-ih)/2",
        W, H, W, H);
    pid_t pid = fork();
    if (pid < 0) return -1;
    if (pid == 0) {
        execlp("ffmpeg", "ffmpeg", "-y", "-v", "error", "-i", img,
               "-vf", vf, "-pix_fmt", "rgb24", "/tmp/pv.raw", (char *)0);
        _exit(127);
    }
    int st = 0;
    while (waitpid(pid, &st, 0) < 0) {
        if (errno != EINTR) return -1;
    }
    if (!WIFEXITED(st) || WEXITSTATUS(st) != 0) return -1;
    return 0;
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: photoview <listfile> [index]\n"); return 1; }
    FILE *f = fopen(argv[1], "r");
    if (!f) { perror("list"); return 1; }
    static char paths[512][256];
    int n = 0;
    while (n < 512 && fgets(paths[n], sizeof(paths[n]), f)) {
        size_t l = strlen(paths[n]);
        while (l && (paths[n][l-1] == '\n' || paths[n][l-1] == '\r')) paths[n][--l] = 0;
        if (l) n++;
    }
    fclose(f);
    if (!n) { fprintf(stderr, "empty list\n"); return 1; }
    int idx = argc > 2 ? atoi(argv[2]) : 0;
    if (idx < 0 || idx >= n) idx = 0;

    if (drm_init()) return 2;
    int xmax = W;
    int tfd = open_touch(&xmax);
    fprintf(stderr, "touch=%d photos=%d xmax=%d\n", tfd, n, xmax);

    unsigned char *rgb = malloc((size_t)W * H * 3);
    if (!rgb) return 3;

    const char *action = "quit";
    time_t last = time(NULL);
    for (;;) {
        if (decode(paths[idx]) == 0 && load_rgb("/tmp/pv.raw", rgb, (size_t)W * H * 3) == 0) {
            blit(rgb);
            set_crtc();
        } else {
            fprintf(stderr, "decode fail: %s\n", paths[idx]);
        }

        int dirty = 0, x = -1, y = -1, down = 0, quit = 0;
        while (!quit) {
            struct input_event ev;
            struct pollfd pf = { .fd = tfd, .events = POLLIN };
            int pr = poll(&pf, 1, 500);
            if (pr > 0 && tfd >= 0) {
                while (read(tfd, &ev, sizeof(ev)) == sizeof(ev)) {
                    if (ev.type == EV_ABS && (ev.code == ABS_MT_POSITION_X || ev.code == ABS_X)) x = ev.value;
                    if (ev.type == EV_ABS && (ev.code == ABS_MT_POSITION_Y || ev.code == ABS_Y)) y = ev.value;
                    if (ev.type == EV_KEY && ev.code == BTN_TOUCH) down = ev.value;
                    if (ev.type == EV_SYN && ev.code == SYN_REPORT && down == 0 && x >= 0) quit = 1;
                }
            }
            if (time(NULL) - last > 120) quit = 1;
        }
        if (tfd < 0) break;
        int ax = (xmax > 0) ? x * W / xmax : x;
        if (x < 0) { action = "quit"; break; }
        if (ax < W / 3) { if (idx > 0) idx--; action = "prev"; }
        else if (ax > W * 2 / 3) { if (idx < n - 1) idx++; action = "next"; }
        else break;
        last = time(NULL);
    }
    memset(map, 0, map_size);
    set_crtc();
    ioctl(drmfd, DRM_IOCTL_DROP_MASTER, 0);
    close(drmfd);
    printf("%s %d/%d\n", action, idx + 1, n);
    return 0;
}
