// camera.cpp - 有道词典笔 X7 相机页 / 相册
// 预览: /dev/video29 (gc05a2 5MP, ISP1) NV12 640x480 -> 逻辑画布 960x480 -> 旋转 90/270 到 480x960 屏
// 拍照: 2592x1944 抓帧 -> NV12->RGB(180) -> JPEG
// 录像: 640x480 -> I420(180) -> openh264 -> .h264 -> ffmpeg 封装 mp4
// 相册: 照片 ffmpeg 解一帧 640x480; 视频 ffmpeg -re 管道逐帧播放; 左右切换
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <signal.h>
#include <time.h>
#include <dirent.h>
#include <sys/types.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/poll.h>
#include <sys/wait.h>
#include <linux/videodev2.h>
#include <linux/input.h>
#include <drm/drm.h>
#include <drm/drm_mode.h>
#include "codec_api.h"
#ifdef HAVE_MPP
#include "rk_mpi.h"
#include "mpp_frame.h"
#include "mpp_buffer.h"
#include "mpp_packet.h"
#include "rk_venc_cfg.h"
#include "rk_venc_rc.h"
#endif

#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"
#include "cn_font.h"

#define CW 960                 // 逻辑画布宽 (横屏)
#define CH 480                 // 逻辑画布高
#define MEDIA_W 640
#define MEDIA_H 480
#define PANEL_X 640
#define PANEL_W 320

#define PHOTO_W 2592
#define PHOTO_H 1944

#define RAW_DEV "/dev/video11"  // rkcif stream_cif_mipi_id0, 与 ISP(video29) 互斥
#define RAW_W PHOTO_W
#define RAW_H PHOTO_H

#ifndef V4L2_PIX_FMT_BA10
#define V4L2_PIX_FMT_BA10 v4l2_fourcc('B', 'A', '1', '0')
#endif
#ifndef V4L2_CID_DIGITAL_GAIN
#define V4L2_CID_DIGITAL_GAIN (V4L2_CID_CAMERA_CLASS_BASE + 29)
#endif

#define REC_FPS 30
#define REC_BITRATE 2500000
#define REC_MAX_FPS 60          // 封装时允许的最大实测帧率，避免误截断导致时长翻倍
#define CAM_MAX_BUF 8           // 与 cam.buf/blen 固定数组容量一致

// ---------------- time ----------------
static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000.0 + ts.tv_nsec / 1e6;
}

// 生成带毫秒与冲突序号的文件名，避免同一秒内连拍互相覆盖
static void media_path(char *out, size_t n, const char *dir, const char *prefix, const char *ext) {
    struct timespec ts;
    clock_gettime(CLOCK_REALTIME, &ts);
    struct tm tmv;
    time_t sec = ts.tv_sec;
    localtime_r(&sec, &tmv);
    int ms = (int)(ts.tv_nsec / 1000000);
    for (int seq = 0; seq < 100; seq++) {
        if (seq == 0)
            snprintf(out, n, "%s/%s_%04d%02d%02d_%02d%02d%02d_%03d.%s",
                     dir, prefix, tmv.tm_year + 1900, tmv.tm_mon + 1, tmv.tm_mday,
                     tmv.tm_hour, tmv.tm_min, tmv.tm_sec, ms, ext);
        else
            snprintf(out, n, "%s/%s_%04d%02d%02d_%02d%02d%02d_%03d_%d.%s",
                     dir, prefix, tmv.tm_year + 1900, tmv.tm_mon + 1, tmv.tm_mday,
                     tmv.tm_hour, tmv.tm_min, tmv.tm_sec, ms, seq, ext);
        if (access(out, F_OK) != 0) return;
    }
}

// ---------------- DRM ----------------
static int drm_fd = -1;
static uint8_t *fb_map = NULL;
static uint32_t fb_pitch_px = 0, fb_w = 0, fb_h = 0;

static int drm_init(void) {
    drm_fd = open("/dev/dri/card0", O_RDWR);
    if (drm_fd < 0) { perror("open card0"); return -1; }
    if (ioctl(drm_fd, DRM_IOCTL_SET_MASTER, 0) < 0) perror("setmaster");

    struct drm_mode_card_res res;
    memset(&res, 0, sizeof(res));
    if (ioctl(drm_fd, DRM_IOCTL_MODE_GETRESOURCES, &res) < 0) { perror("getres"); return -1; }
    uint32_t *conns = (uint32_t *)calloc(res.count_connectors + 1, 4);
    uint32_t *crtcs = (uint32_t *)calloc(res.count_crtcs + 1, 4);
    uint32_t *encs = (uint32_t *)calloc(res.count_encoders + 1, 4);
    struct drm_mode_card_res r2 = res;
    r2.connector_id_ptr = (uint64_t)(uintptr_t)conns;
    r2.crtc_id_ptr = (uint64_t)(uintptr_t)crtcs;
    r2.encoder_id_ptr = (uint64_t)(uintptr_t)encs;
    if (ioctl(drm_fd, DRM_IOCTL_MODE_GETRESOURCES, &r2) < 0) { perror("getres2"); return -1; }

    uint32_t conn_id = conns[0], crtc_id = crtcs[0];
    for (uint32_t i = 0; i < r2.count_connectors; i++) {
        struct drm_mode_get_connector c;
        memset(&c, 0, sizeof(c));
        c.connector_id = conns[i];
        if (ioctl(drm_fd, DRM_IOCTL_MODE_GETCONNECTOR, &c) == 0 && c.connection == 1) {
            conn_id = c.connector_id;
            if (c.encoder_id) {
                struct drm_mode_get_encoder e;
                memset(&e, 0, sizeof(e));
                e.encoder_id = c.encoder_id;
                if (ioctl(drm_fd, DRM_IOCTL_MODE_GETENCODER, &e) == 0 && e.crtc_id) crtc_id = e.crtc_id;
            }
            break;
        }
    }

    struct drm_mode_crtc cur;
    memset(&cur, 0, sizeof(cur));
    cur.crtc_id = crtc_id;
    if (ioctl(drm_fd, DRM_IOCTL_MODE_GETCRTC, &cur) < 0) { perror("getcrtc"); return -1; }
    if (!cur.mode_valid || !cur.mode.hdisplay) { fprintf(stderr, "no active mode\n"); return -1; }
    struct drm_mode_modeinfo mode = cur.mode;
    if (mode.hdisplay != CH || mode.vdisplay != CW) {
        fprintf(stderr, "unsupported panel mode %ux%u (expect %dx%d), refuse to avoid overflow\n",
                mode.hdisplay, mode.vdisplay, CH, CW);
        return -1;
    }

    struct drm_mode_create_dumb dumb;
    memset(&dumb, 0, sizeof(dumb));
    dumb.width = mode.hdisplay;
    dumb.height = mode.vdisplay;
    dumb.bpp = 32;
    if (ioctl(drm_fd, DRM_IOCTL_MODE_CREATE_DUMB, &dumb) < 0) { perror("dumb"); return -1; }

    struct drm_mode_fb_cmd fbc;
    memset(&fbc, 0, sizeof(fbc));
    fbc.width = dumb.width; fbc.height = dumb.height; fbc.pitch = dumb.pitch;
    fbc.bpp = 32; fbc.depth = 24; fbc.handle = dumb.handle;
    if (ioctl(drm_fd, DRM_IOCTL_MODE_ADDFB, &fbc) < 0) { perror("addfb"); return -1; }

    struct drm_mode_map_dumb md;
    memset(&md, 0, sizeof(md));
    md.handle = dumb.handle;
    if (ioctl(drm_fd, DRM_IOCTL_MODE_MAP_DUMB, &md) < 0) { perror("mapdumb"); return -1; }
    fb_map = (uint8_t *)mmap(NULL, dumb.size, PROT_READ | PROT_WRITE, MAP_SHARED, drm_fd, md.offset);
    if (fb_map == MAP_FAILED) { perror("mmap fb"); fb_map = NULL; return -1; }
    memset(fb_map, 0, dumb.size);

    struct drm_mode_crtc set;
    memset(&set, 0, sizeof(set));
    set.crtc_id = crtc_id;
    set.fb_id = fbc.fb_id;
    set.set_connectors_ptr = (uint64_t)(uintptr_t)&conn_id;
    set.count_connectors = 1;
    set.mode = mode;
    set.mode_valid = 1;
    if (ioctl(drm_fd, DRM_IOCTL_MODE_SETCRTC, &set) < 0) { perror("setcrtc"); return -1; }

    fb_pitch_px = dumb.pitch / 4;
    fb_w = dumb.width;
    fb_h = dumb.height;
    printf("DRM ok %ux%u mode=%ux%u pitch=%u\n", fb_w, fb_h, mode.hdisplay, mode.vdisplay, dumb.pitch);
    return 0;
}

// ---------------- 逻辑画布 ----------------
static uint32_t canvas[CW * CH];

static int g_rot = 90;        // 90 / 270: 逻辑画布 -> 480x960 panel 的旋转方向
static int g_img_rot = 0;     // 0/90/180/270: 画面独立旋转 (sensor 0x0101=0x03 与厂商一致时取 0)
static int g_rec_fps = REC_FPS;   // 当前编码帧率: 720p60 录像模式为 60, 其余为 30
static int g_pipe720 = 0;         // 当前 sensor/ISP 是否已切到自建 720p60 模式
static int g_keep_display = 0; // 退出后保持显示的秒数 (交给主界面接管)
static int g_mode = 0;        // 0=相机 1=相册
static volatile sig_atomic_t g_run = 1;

static inline void cpx(int x, int y, uint32_t c) {
    if ((unsigned)x < CW && (unsigned)y < CH) canvas[(size_t)y * CW + x] = c;
}

static void cfill(int x0, int y0, int w, int h, uint32_t c) {
    if (w <= 0 || h <= 0) return;
    if (x0 < 0) { w += x0; x0 = 0; }
    if (y0 < 0) { h += y0; y0 = 0; }
    if (x0 + w > CW) w = CW - x0;
    if (y0 + h > CH) h = CH - y0;
    for (int y = 0; y < h; y++) {
        uint32_t *row = canvas + (size_t)(y0 + y) * CW + x0;
        for (int x = 0; x < w; x++) row[x] = c;
    }
}

static void cstroke_rect(int x0, int y0, int w, int h, int t, uint32_t c) {
    cfill(x0, y0, w, t, c);
    cfill(x0, y0 + h - t, w, t, c);
    cfill(x0, y0, t, h, c);
    cfill(x0 + w - t, y0, t, h, c);
}

static void cfill_circle(int cx, int cy, int r, uint32_t c) {
    int r2 = r * r;
    for (int y = -r; y <= r; y++) {
        int x = 0;
        while ((x + 1) * (x + 1) + y * y <= r2) x++;
        for (int xx = -x; xx <= x; xx++) cpx(cx + xx, cy + y, c);
    }
}

static void cfill_round(int x0, int y0, int w, int h, int r, uint32_t c) {
    cfill(x0 + r, y0, w - 2 * r, h, c);
    cfill(x0, y0 + r, r, h - 2 * r, c);
    cfill(x0 + w - r, y0 + r, r, h - 2 * r, c);
    int rr = r * r;
    for (int y = 0; y < r; y++) {
        for (int x = 0; x < r; x++) {
            int d = (r - 1 - x) * (r - 1 - x) + (r - 1 - y) * (r - 1 - y);
            if (d <= rr) {
                cpx(x0 + x, y0 + y, c);
                cpx(x0 + w - 1 - x, y0 + y, c);
                cpx(x0 + x, y0 + h - 1 - y, c);
                cpx(x0 + w - 1 - x, y0 + h - 1 - y, c);
            }
        }
    }
}

static void cline(int x0, int y0, int x1, int y1, int t, uint32_t c) {
    int dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
    int dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
    int err = dx + dy;
    int half = t / 2;
    for (;;) {
        cfill(x0 - half, y0 - half, t, t, c);
        if (x0 == x1 && y0 == y1) break;
        int e2 = 2 * err;
        if (e2 >= dy) { err += dy; x0 += sx; }
        if (e2 <= dx) { err += dx; y0 += sy; }
    }
}

// ---------------- 5x7 ASCII ----------------
static const char *font_glyph(char ch) {
    switch (ch) {
    case '0': return "01110""10001""10011""10101""11001""10001""01110";
    case '1': return "00100""01100""00100""00100""00100""00100""01110";
    case '2': return "01110""10001""00001""00010""00100""01000""11111";
    case '3': return "11111""00010""00100""00010""00001""10001""01110";
    case '4': return "00010""00110""01010""10010""11111""00010""00010";
    case '5': return "11111""10000""11110""00001""00001""10001""01110";
    case '6': return "00110""01000""10000""11110""10001""10001""01110";
    case '7': return "11111""00001""00010""00100""01000""01000""01000";
    case '8': return "01110""10001""10001""01110""10001""10001""01110";
    case '9': return "01110""10001""10001""01111""00001""00010""01100";
    case ':': return "00000""00100""00100""00000""00100""00100""00000";
    case '/': return "00001""00010""00010""00100""01000""01000""10000";
    case ' ': return "00000""00000""00000""00000""00000""00000""00000";
    default: return NULL;
    }
}

static int text_width(const char *s, int scale) {
    int n = (int)strlen(s);
    return n > 0 ? n * 6 * scale - scale : 0;
}

static void draw_text(int x, int y, int scale, uint32_t c, const char *s) {
    for (; *s; s++) {
        const char *g = font_glyph(*s);
        if (g) {
            for (int row = 0; row < 7; row++)
                for (int col = 0; col < 5; col++)
                    if (g[row * 5 + col] == '1')
                        cfill(x + col * scale, y + row * scale, scale, scale, c);
        }
        x += 6 * scale;
    }
}

// ---------------- 中文位图 ----------------
static unsigned int utf8_next(const char **pp) {
    const unsigned char *p = (const unsigned char *)*pp;
    unsigned int c = *p++;
    if (c >= 0xF0) {
        c = ((c & 0x07) << 18) | ((p[0] & 0x3F) << 12) | ((p[1] & 0x3F) << 6) | (p[2] & 0x3F);
        p += 3;
    } else if (c >= 0xE0) {
        c = ((c & 0x0F) << 12) | ((p[0] & 0x3F) << 6) | (p[1] & 0x3F);
        p += 2;
    } else if (c >= 0xC0) {
        c = ((c & 0x1F) << 6) | (p[0] & 0x3F);
        p += 1;
    }
    *pp = (const char *)p;
    return c;
}

static const struct CnGlyph *cn_find(unsigned int cp) {
    for (int i = 0; i < CN_GLYPH_N; i++)
        if (cn_glyphs[i].cp == cp) return &cn_glyphs[i];
    return NULL;
}

static int cn_text_width(const char *s) {
    int w = 0;
    while (*s) {
        unsigned int cp = utf8_next(&s);
        const struct CnGlyph *g = cn_find(cp);
        if (g) w += g->adv;
    }
    return w;
}

static void cn_draw_text(int x, int y, uint32_t color, const char *s) {
    int fr = (color >> 16) & 255, fg = (color >> 8) & 255, fb = color & 255;
    while (*s) {
        unsigned int cp = utf8_next(&s);
        const struct CnGlyph *g = cn_find(cp);
        if (!g) continue;
        for (int gy = 0; gy < CN_CELL_H; gy++) {
            int cy = y + gy;
            if ((unsigned)cy >= CH) continue;
            for (int gx = 0; gx < CN_CELL_W; gx++) {
                int idx = gy * CN_CELL_W + gx;
                int a = (g->bm[idx >> 1] >> ((idx & 1) ? 0 : 4)) & 0x0F;
                if (!a) continue;
                int cx = x + gx;
                if ((unsigned)cx >= CW) continue;
                uint32_t d = canvas[(size_t)cy * CW + cx];
                int dr = (d >> 16) & 255, dg = (d >> 8) & 255, db = d & 255;
                int r = (fr * a + dr * (15 - a)) / 15;
                int g2 = (fg * a + dg * (15 - a)) / 15;
                int b = (fb * a + db * (15 - a)) / 15;
                canvas[(size_t)cy * CW + cx] = ((uint32_t)r << 16) | ((uint32_t)g2 << 8) | (uint32_t)b;
            }
        }
        x += g->adv;
    }
}

// ---------------- V4L2 ----------------
struct Cam {
    int fd;
    int w, h, stride;
    int nbuf;
    uint8_t *buf[CAM_MAX_BUF];
    size_t blen[CAM_MAX_BUF];
};
static Cam cam = { -1, 0, 0, 0, 0, {0}, {0} };

static int xioctl(int fd, unsigned long req, void *arg) {
    int r;
    do { r = ioctl(fd, req, arg); } while (r < 0 && errno == EINTR);
    return r;
}

static int cam_open(void) {
    cam.fd = open("/dev/video29", O_RDWR | O_NONBLOCK);
    if (cam.fd < 0) { perror("open video29"); return -1; }
    struct v4l2_capability cap;
    memset(&cap, 0, sizeof(cap));
    if (xioctl(cam.fd, VIDIOC_QUERYCAP, &cap) == 0)
        printf("video29 driver=%s card=%s\n", cap.driver, cap.card);
    return 0;
}

static int cam_setfmt(int w, int h) {
    struct v4l2_format f;
    memset(&f, 0, sizeof(f));
    f.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    f.fmt.pix_mp.width = w;
    f.fmt.pix_mp.height = h;
    f.fmt.pix_mp.pixelformat = V4L2_PIX_FMT_NV12;
    f.fmt.pix_mp.field = V4L2_FIELD_NONE;
    f.fmt.pix_mp.num_planes = 1;
    if (xioctl(cam.fd, VIDIOC_S_FMT, &f) < 0) { perror("S_FMT"); return -1; }
    cam.w = f.fmt.pix_mp.width;
    cam.h = f.fmt.pix_mp.height;
    cam.stride = f.fmt.pix_mp.plane_fmt[0].bytesperline;
    printf("S_FMT %dx%d stride=%d size=%d planes=%d\n", cam.w, cam.h, cam.stride,
           f.fmt.pix_mp.plane_fmt[0].sizeimage, f.fmt.pix_mp.num_planes);
    return 0;
}

static void cam_unmap(void) {
    for (int i = 0; i < cam.nbuf; i++) {
        if (cam.buf[i] && cam.buf[i] != MAP_FAILED) munmap(cam.buf[i], cam.blen[i]);
        cam.buf[i] = NULL;
    }
    cam.nbuf = 0;
}

static int cam_reqbufs(int n) {
    struct v4l2_requestbuffers rb;
    memset(&rb, 0, sizeof(rb));
    rb.count = n;
    rb.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    rb.memory = V4L2_MEMORY_MMAP;
    if (xioctl(cam.fd, VIDIOC_REQBUFS, &rb) < 0) { perror("REQBUFS"); return -1; }
    if (n == 0) return 0;
    if (rb.count < 1) { fprintf(stderr, "no buffers\n"); return -1; }
    if (rb.count > CAM_MAX_BUF) {
        fprintf(stderr, "REQBUFS returned %u buffers, max supported %d\n", rb.count, CAM_MAX_BUF);
        return -1;
    }
    cam.nbuf = rb.count;
    for (int i = 0; i < cam.nbuf; i++) {
        struct v4l2_plane planes[1];
        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        memset(planes, 0, sizeof(planes));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        b.memory = V4L2_MEMORY_MMAP;
        b.index = i;
        b.length = 1;
        b.m.planes = planes;
        if (xioctl(cam.fd, VIDIOC_QUERYBUF, &b) < 0) { perror("QUERYBUF"); return -1; }
        cam.blen[i] = planes[0].length;
        cam.buf[i] = (uint8_t *)mmap(NULL, planes[0].length, PROT_READ | PROT_WRITE,
                                     MAP_SHARED, cam.fd, planes[0].m.mem_offset);
        if (cam.buf[i] == MAP_FAILED) { perror("mmap cam"); return -1; }
        if (xioctl(cam.fd, VIDIOC_QBUF, &b) < 0) { perror("QBUF"); return -1; }
    }
    return 0;
}

static int cam_stream(int on) {
    enum v4l2_buf_type t = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    return xioctl(cam.fd, on ? VIDIOC_STREAMON : VIDIOC_STREAMOFF, &t);
}

static int cam_config(int w, int h, int nbuf) {
    if (cam.nbuf) {
        cam_stream(0);
        cam_unmap();
        cam_reqbufs(0);
    }
    if (cam_setfmt(w, h) < 0) return -1;
    if (cam_reqbufs(nbuf) < 0) return -1;
    if (cam_stream(1) < 0) { perror("STREAMON"); return -1; }
    return 0;
}

static void cam_close(void) {
    if (cam.fd < 0) return;
    if (cam.nbuf) {
        cam_stream(0);
        cam_unmap();
        cam_reqbufs(0);
    }
    close(cam.fd);
    cam.fd = -1;
}

static void cam_requeue(int i);

static uint64_t g_v4l_ts = 0;
static uint32_t g_v4l_seq = 0;
static int g_seq_init = 0;
static long g_seq_drops = 0;
static void ui_toast(const char *msg, double sec);

static size_t cam_frame_len(int idx) {
    if (idx >= 0 && idx < cam.nbuf && cam.blen[idx] > 0) return cam.blen[idx];
    size_t n = 0;
    for (int i = 0; i < cam.nbuf; i++) if (cam.blen[i] > n) n = cam.blen[i];
    if (!n) n = (size_t)cam.stride * cam.h * 3 / 2;
    return n;
}

static int cam_wait(int timeout_ms) {
    struct pollfd p;
    p.fd = cam.fd;
    p.events = POLLIN;
    p.revents = 0;
    int r = poll(&p, 1, timeout_ms);
    if (r == 0) return -1;
    if (r < 0) return -1;
    if (p.revents & (POLLERR | POLLHUP | POLLNVAL)) {
        static double last_log = 0;
        double t = now_ms();
        if (t - last_log > 3000) { printf("CAM poll err revents=0x%x\n", p.revents); last_log = t; }
        return -2;
    }
    struct v4l2_plane planes[1];
    struct v4l2_buffer b;
    memset(&b, 0, sizeof(b));
    memset(planes, 0, sizeof(planes));
    b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    b.memory = V4L2_MEMORY_MMAP;
    b.length = 1;
    b.m.planes = planes;
    if (xioctl(cam.fd, VIDIOC_DQBUF, &b) < 0) return -1;
    if (b.flags & V4L2_BUF_FLAG_ERROR) {
        cam_requeue(b.index);
        return -3;
    }
    if (planes[0].bytesused > 0 && planes[0].bytesused < (size_t)cam.stride * cam.h) {
        cam_requeue(b.index);
        return -4;
    }
    if (g_seq_init && b.sequence != g_v4l_seq + 1) {
        uint32_t gap = b.sequence - g_v4l_seq - 1;
        if (gap < 100000) g_seq_drops += gap;
    }
    g_v4l_seq = b.sequence;
    g_v4l_ts = b.timestamp.tv_sec * 1000000ULL + b.timestamp.tv_usec;
    g_seq_init = 1;
    return b.index;
}

static void cam_requeue(int i) {
    struct v4l2_plane planes[1];
    struct v4l2_buffer b;
    memset(&b, 0, sizeof(b));
    memset(planes, 0, sizeof(planes));
    b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    b.memory = V4L2_MEMORY_MMAP;
    b.index = i;
    b.length = 1;
    b.m.planes = planes;
    xioctl(cam.fd, VIDIOC_QBUF, &b);
}

// ---------------- YUV ----------------
static inline int clamp255(int v) { return v < 0 ? 0 : (v > 255 ? 255 : v); }
static inline uint32_t yuv_px(int Y, int U, int V) {
    int c = Y - 16;
    if (c < 0) c = 0;
    int r = (298 * c + 409 * V + 128) >> 8;
    int g = (298 * c - 100 * U - 208 * V + 128) >> 8;
    int b = (298 * c + 516 * U + 128) >> 8;
    return ((uint32_t)clamp255(r) << 16) | ((uint32_t)clamp255(g) << 8) | (uint32_t)clamp255(b);
}

static int pvx[MEDIA_W], pvy[MEDIA_H];

static void build_preview_maps(void) {
    if (g_img_rot == 90 || g_img_rot == 270) {
        // 旋转后为 480x640, 等比缩到 360x480, 左右留黑边
        int ow = 360, ox = (MEDIA_W - ow) / 2;
        for (int dx = 0; dx < MEDIA_W; dx++) {
            if (dx < ox || dx >= ox + ow) { pvx[dx] = -1; continue; }
            int rx = (dx - ox) * cam.h / ow;                       // 0..479
            pvx[dx] = (g_img_rot == 90) ? (cam.h - 1 - rx) : rx;   // 源 Y
        }
        for (int dy = 0; dy < MEDIA_H; dy++) {
            int ry = dy * cam.w / MEDIA_H;                         // 0..639
            pvy[dy] = (g_img_rot == 90) ? ry : (cam.w - 1 - ry);   // 源 X
        }
    } else {
        // 0/180: 等比缩放居中, 16:9 源(720p)上下留黑边
        int dw = MEDIA_W, dh = cam.w ? (MEDIA_W * cam.h / cam.w) : MEDIA_H;
        if (dh > MEDIA_H) {
            dh = MEDIA_H;
            dw = cam.h ? (MEDIA_H * cam.w / cam.h) : MEDIA_W;
        }
        int ox = (MEDIA_W - dw) / 2, oy = (MEDIA_H - dh) / 2;
        for (int dx = 0; dx < MEDIA_W; dx++) {
            if (dx < ox || dx >= ox + dw) { pvx[dx] = -1; continue; }
            int sx = (dx - ox) * cam.w / dw;
            pvx[dx] = (g_img_rot == 180) ? (cam.w - 1 - sx) : sx;
        }
        for (int dy = 0; dy < MEDIA_H; dy++) {
            if (dy < oy || dy >= oy + dh) { pvy[dy] = -1; continue; }
            int sy = (dy - oy) * cam.h / dh;
            pvy[dy] = (g_img_rot == 180) ? (cam.h - 1 - sy) : sy;
        }
    }
}

// NV12 -> 逻辑画布媒体区
static void blit_preview_canvas(const uint8_t *data) {
    const uint8_t *uvp = data + (size_t)cam.stride * cam.h;
    int st = cam.stride;
    if (g_img_rot == 90 || g_img_rot == 270) {
        for (int dy = 0; dy < MEDIA_H; dy++) {
            int sx = pvy[dy];
            uint32_t *orow = canvas + (size_t)dy * CW;
            for (int dx = 0; dx < MEDIA_W; dx++) {
                int sy = pvx[dx];
                if (sy < 0) { orow[dx] = 0x000000; continue; }
                const uint8_t *yrow = data + (size_t)sy * st;
                const uint8_t *uvrow = uvp + (size_t)(sy >> 1) * st;
                orow[dx] = yuv_px(yrow[sx], uvrow[sx & ~1] - 128, uvrow[(sx & ~1) + 1] - 128);
            }
        }
    } else {
        for (int dy = 0; dy < MEDIA_H; dy++) {
            int sy = pvy[dy];
            uint32_t *orow = canvas + (size_t)dy * CW;
            if (sy < 0) {
                for (int dx = 0; dx < MEDIA_W; dx++) orow[dx] = 0x000000;
                continue;
            }
            const uint8_t *yrow = data + (size_t)sy * st;
            const uint8_t *uvrow = uvp + (size_t)(sy >> 1) * st;
            for (int dx = 0; dx < MEDIA_W; dx++) {
                int sx = pvx[dx];
                if (sx < 0) { orow[dx] = 0x000000; continue; }
                orow[dx] = yuv_px(yrow[sx], uvrow[sx & ~1] - 128, uvrow[(sx & ~1) + 1] - 128);
            }
        }
    }
}

// NV12 -> RGB 旋转 (拍照存盘, 支持 0/90/180/270)
static void nv12_to_rgb_rot(const uint8_t *data, int w, int h, int st, uint8_t *out, int *ow, int *oh) {
    const uint8_t *uvp = data + (size_t)st * h;
    if (g_img_rot == 0 || g_img_rot == 180) {
        int dw = w, dh = h;
        for (int dy = 0; dy < dh; dy++) {
            int sy = (g_img_rot == 180) ? (h - 1 - dy) : dy;
            const uint8_t *yrow = data + (size_t)sy * st;
            const uint8_t *uvrow = uvp + (size_t)(sy >> 1) * st;
            for (int dx = 0; dx < dw; dx++) {
                int sx = (g_img_rot == 180) ? (w - 1 - dx) : dx;
                uint32_t c = yuv_px(yrow[sx], uvrow[sx & ~1] - 128, uvrow[(sx & ~1) + 1] - 128);
                uint8_t *o = out + ((size_t)dy * dw + dx) * 3;
                o[0] = (uint8_t)(c >> 16); o[1] = (uint8_t)(c >> 8); o[2] = (uint8_t)c;
            }
        }
        *ow = dw; *oh = dh;
    } else if (g_img_rot == 90) {
        int dw = h, dh = w;
        for (int dy = 0; dy < dh; dy++) {
            for (int dx = 0; dx < dw; dx++) {
                int sx = dy;
                int sy = h - 1 - dx;
                const uint8_t *yrow = data + (size_t)sy * st;
                const uint8_t *uvrow = uvp + (size_t)(sy >> 1) * st;
                uint32_t c = yuv_px(yrow[sx], uvrow[sx & ~1] - 128, uvrow[(sx & ~1) + 1] - 128);
                uint8_t *o = out + ((size_t)dy * dw + dx) * 3;
                o[0] = (uint8_t)(c >> 16); o[1] = (uint8_t)(c >> 8); o[2] = (uint8_t)c;
            }
        }
        *ow = dw; *oh = dh;
    } else {
        int dw = h, dh = w;
        for (int dy = 0; dy < dh; dy++) {
            for (int dx = 0; dx < dw; dx++) {
                int sx = w - 1 - dy;
                int sy = dx;
                const uint8_t *yrow = data + (size_t)sy * st;
                const uint8_t *uvrow = uvp + (size_t)(sy >> 1) * st;
                uint32_t c = yuv_px(yrow[sx], uvrow[sx & ~1] - 128, uvrow[(sx & ~1) + 1] - 128);
                uint8_t *o = out + ((size_t)dy * dw + dx) * 3;
                o[0] = (uint8_t)(c >> 16); o[1] = (uint8_t)(c >> 8); o[2] = (uint8_t)c;
            }
        }
        *ow = dw; *oh = dh;
    }
}

// NV12 -> I420 旋转 (录像, 支持 0/90/180/270)
static void nv12_to_i420_rot(const uint8_t *data, int w, int h, int st,
                             uint8_t *yp, uint8_t *up, uint8_t *vp) {
    const uint8_t *uvp = data + (size_t)st * h;
    if (g_img_rot == 0) {
        for (int dy = 0; dy < h; dy++)
            memcpy(yp + (size_t)dy * w, data + (size_t)dy * st, w);
        int cw = w / 2, ch = h / 2;
        for (int cy = 0; cy < ch; cy++) {
            const uint8_t *s = uvp + (size_t)cy * st;
            uint8_t *u = up + (size_t)cy * cw;
            uint8_t *v = vp + (size_t)cy * cw;
            for (int cx = 0; cx < cw; cx++) { u[cx] = s[cx * 2]; v[cx] = s[cx * 2 + 1]; }
        }
    } else if (g_img_rot == 180) {
        int dw = w, dh = h;
        for (int dy = 0; dy < dh; dy++) {
            const uint8_t *srow = data + (size_t)(h - 1 - dy) * st;
            uint8_t *orow = yp + (size_t)dy * dw;
            for (int dx = 0; dx < dw; dx++) orow[dx] = srow[w - 1 - dx];
        }
        int cw = dw / 2, ch = dh / 2;
        for (int cy = 0; cy < ch; cy++) {
            const uint8_t *srow = uvp + (size_t)(h / 2 - 1 - cy) * st;
            for (int cx = 0; cx < cw; cx++) {
                int ucol = (w / 2 - 1 - cx) * 2;
                up[(size_t)cy * cw + cx] = srow[ucol];
                vp[(size_t)cy * cw + cx] = srow[ucol + 1];
            }
        }
    } else if (g_img_rot == 90) {
        int dw = h, dh = w;
        for (int oy = 0; oy < dh; oy++) {
            uint8_t *orow = yp + (size_t)oy * dw;
            int sx = oy;
            for (int ox = 0; ox < dw; ox++) {
                int sy = h - 1 - ox;
                orow[ox] = data[(size_t)sy * st + sx];
            }
        }
        int cw = dw / 2, ch = dh / 2;
        for (int cy = 0; cy < ch; cy++) {
            int sx = cy * 2;
            for (int cx = 0; cx < cw; cx++) {
                int sy = h - 2 - cx * 2;
                const uint8_t *s = uvp + (size_t)(sy / 2) * st + sx;
                up[(size_t)cy * cw + cx] = s[0];
                vp[(size_t)cy * cw + cx] = s[1];
            }
        }
    } else {
        int dw = h, dh = w;
        for (int oy = 0; oy < dh; oy++) {
            uint8_t *orow = yp + (size_t)oy * dw;
            int sx = w - 1 - oy;
            for (int ox = 0; ox < dw; ox++) {
                orow[ox] = data[(size_t)ox * st + sx];
            }
        }
        int cw = dw / 2, ch = dh / 2;
        for (int cy = 0; cy < ch; cy++) {
            int sx = (w - 1 - cy * 2) & ~1;
            for (int cx = 0; cx < cw; cx++) {
                const uint8_t *s = uvp + (size_t)cx * st + sx;
                up[(size_t)cy * cw + cx] = s[0];
                vp[(size_t)cy * cw + cx] = s[1];
            }
        }
    }
}

// ---------------- encoder ----------------
static ISVCEncoder *g_enc = NULL;
static FILE *g_vf = NULL;
static bool g_rec = false;
static int g_rec_err = 0;
static double g_fts[4096];
static int g_fts_n = 0;
static double g_rec_start = 0;
static double g_rec_ui_t = 0;
static int g_rec_frames = 0;
static long g_rec_bytes = 0;
static char g_vfile[256], g_vmp4[256];
static uint8_t *i420_y = NULL, *i420_u = NULL, *i420_v = NULL;
static int i420_w = 0, i420_h = 0;

#ifdef HAVE_MPP
// ---- MPP 硬编（RKVENC）状态 ----
static MppCtx g_mpp = NULL;
static MppApi *g_mpp_mpi = NULL;
static MppEncCfg g_mpp_cfg = NULL;
static MppBufferGroup g_mpp_grp = NULL;
static MppBuffer g_mpp_buf = NULL;
static uint8_t *g_mpp_nv12 = NULL;
static int g_use_mpp = 0;
static int g_mpp_w = 0, g_mpp_h = 0;
static long g_mpp_pts = 0;

static void mpp_enc_close(void) {
    if (g_mpp_mpi && g_mpp) {
        MppFrame eos = NULL;
        mpp_frame_init(&eos);
        mpp_frame_set_eos(eos, 1);
        g_mpp_mpi->encode_put_frame(g_mpp, eos);
        mpp_frame_deinit(&eos);
        for (int i = 0; i < 400; i++) {
            MppPacket pkt = NULL;
            if (g_mpp_mpi->encode_get_packet(g_mpp, &pkt) != MPP_OK || !pkt) {
                usleep(2000);
                continue;
            }
            size_t n = mpp_packet_get_length(pkt);
            if (g_vf && n && fwrite(mpp_packet_get_pos(pkt), 1, n, g_vf) == n)
                g_rec_bytes += (long)n;
            int eosf = mpp_packet_get_eos(pkt);
            mpp_packet_deinit(&pkt);
            if (eosf) break;
        }
    }
    if (g_mpp_cfg) { mpp_enc_cfg_deinit(g_mpp_cfg); g_mpp_cfg = NULL; }
    if (g_mpp_buf) { mpp_buffer_put(g_mpp_buf); g_mpp_buf = NULL; }
    if (g_mpp_grp) { mpp_buffer_group_put(g_mpp_grp); g_mpp_grp = NULL; }
    if (g_mpp) { mpp_destroy(g_mpp); g_mpp = NULL; g_mpp_mpi = NULL; }
    free(g_mpp_nv12); g_mpp_nv12 = NULL;
    g_use_mpp = 0;
}

static int mpp_enc_open(int w, int h) {
    mpp_enc_close();
    if (mpp_create(&g_mpp, &g_mpp_mpi) || mpp_init(g_mpp, MPP_CTX_ENC, MPP_VIDEO_CodingAVC)) {
        fprintf(stderr, "MPP init fail, fallback openh264\n");
        return -1;
    }
    int hs = (w + 15) & ~15, vs = (h + 15) & ~15;
    mpp_enc_cfg_init(&g_mpp_cfg);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "prep:width", w);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "prep:height", h);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "prep:hor_stride", hs);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "prep:ver_stride", vs);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "prep:format", MPP_FMT_YUV420SP);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:mode", MPP_ENC_RC_MODE_CBR);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:bps_target", REC_BITRATE);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:bps_max", REC_BITRATE * 17 / 16);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:bps_min", REC_BITRATE * 15 / 16);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:fps_in_flex", 0);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:fps_in_num", g_rec_fps);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:fps_in_denorm", 1);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:fps_out_flex", 0);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:fps_out_num", g_rec_fps);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:fps_out_denorm", 1);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "rc:gop", g_rec_fps * 2);
    mpp_enc_cfg_set_s32(g_mpp_cfg, "codec:type", MPP_VIDEO_CodingAVC);
    if (g_mpp_mpi->control(g_mpp, MPP_ENC_SET_CFG, g_mpp_cfg)) {
        fprintf(stderr, "MPP SET_CFG fail\n");
        mpp_enc_close();
        return -1;
    }
    if (mpp_buffer_group_get_internal(&g_mpp_grp, MPP_BUFFER_TYPE_DRM) ||
        mpp_buffer_get(g_mpp_grp, &g_mpp_buf, (size_t)hs * vs * 3 / 2)) {
        fprintf(stderr, "MPP buffer fail\n");
        mpp_enc_close();
        return -1;
    }
    g_mpp_nv12 = (uint8_t *)malloc((size_t)hs * vs * 3 / 2);
    if (!g_mpp_nv12) { mpp_enc_close(); return -1; }
    g_mpp_w = w; g_mpp_h = h; g_mpp_pts = 0;
    g_use_mpp = 1;
    printf("REC encoder MPP avc %dx%d %d fps %d bps\n", w, h, g_rec_fps, REC_BITRATE);
    return 0;
}

// 把 g_mpp_nv12 中的一帧送入 MPP 编码并写出码流
static void mpp_enc_submit(void) {
    int w = g_mpp_w, h = g_mpp_h, hs = (w + 15) & ~15, vs = (h + 15) & ~15;
    memcpy(mpp_buffer_get_ptr(g_mpp_buf), g_mpp_nv12, (size_t)hs * vs * 3 / 2);

    MppFrame f = NULL;
    mpp_frame_init(&f);
    mpp_frame_set_width(f, w);
    mpp_frame_set_height(f, h);
    mpp_frame_set_hor_stride(f, hs);
    mpp_frame_set_ver_stride(f, vs);
    mpp_frame_set_fmt(f, MPP_FMT_YUV420SP);
    mpp_frame_set_buffer(f, g_mpp_buf);
    mpp_frame_set_pts(f, (RK_S64)(g_mpp_pts * 1000000 / g_rec_fps));
    g_mpp_pts++;
    int ret = g_mpp_mpi->encode_put_frame(g_mpp, f);
    mpp_frame_deinit(&f);
    if (ret) { fprintf(stderr, "MPP put_frame ret=%d\n", ret); return; }

    MppPacket pkt = NULL;
    for (int i = 0; i < 2000; i++) {
        if (g_mpp_mpi->encode_get_packet(g_mpp, &pkt) != MPP_OK) break;
        if (!pkt) { usleep(200); continue; }
        size_t n = mpp_packet_get_length(pkt);
        if (g_vf && n) {
            if (fwrite(mpp_packet_get_pos(pkt), 1, n, g_vf) != n) {
                if (!g_rec_err) printf("REC write error: %s\n", strerror(errno));
                g_rec_err = 1;
            } else {
                g_rec_bytes += (long)n;
            }
        }
        mpp_packet_deinit(&pkt);
        pkt = NULL;
        break;
    }
}

// 把旋转后的 I420 拼成 NV12（按 16 对齐 stride）送入硬编
static void mpp_enc_write(const uint8_t *y, const uint8_t *u, const uint8_t *v) {
    int w = g_mpp_w, h = g_mpp_h, hs = (w + 15) & ~15;
    for (int r = 0; r < h; r++)
        memcpy(g_mpp_nv12 + (size_t)r * hs, y + (size_t)r * w, w);
    uint8_t *uvd = g_mpp_nv12 + (size_t)hs * h;
    for (int r = 0; r < h / 2; r++) {
        const uint8_t *ur = u + (size_t)r * (w / 2);
        const uint8_t *vr = v + (size_t)r * (w / 2);
        uint8_t *d = uvd + (size_t)r * hs;
        for (int c = 0; c < w / 2; c++) { d[c * 2] = ur[c]; d[c * 2 + 1] = vr[c]; }
    }
    mpp_enc_submit();
}

// g_img_rot==0 时直接把 V4L2 的 NV12 拷入编码缓冲，省掉一次 YUV 转换
static void mpp_enc_write_nv12(const uint8_t *nv12, int w, int h, int stride) {
    int hs = (w + 15) & ~15;
    const uint8_t *uv = nv12 + (size_t)stride * h;
    for (int r = 0; r < h; r++)
        memcpy(g_mpp_nv12 + (size_t)r * hs, nv12 + (size_t)r * stride, (size_t)w);
    for (int r = 0; r < h / 2; r++)
        memcpy(g_mpp_nv12 + (size_t)hs * h + (size_t)r * hs, uv + (size_t)r * stride, (size_t)w);
    mpp_enc_submit();
}
#endif

static int enc_init(int w, int h) {
    if (g_enc) {
        g_enc->Uninitialize();
        WelsDestroySVCEncoder(g_enc);
        g_enc = NULL;
    }
#ifdef HAVE_MPP
    mpp_enc_close();
#endif
    /* 旋转/转换所需的 I420 中间缓冲 */
    if (i420_w != w || i420_h != h) {
        free(i420_y); free(i420_u); free(i420_v);
        i420_y = (uint8_t *)malloc((size_t)w * h);
        i420_u = (uint8_t *)malloc((size_t)w * h / 4);
        i420_v = (uint8_t *)malloc((size_t)w * h / 4);
        i420_w = w;
        i420_h = h;
    }
    if (!(i420_y && i420_u && i420_v)) return -1;

#ifdef HAVE_MPP
    /* 优先硬编（RKVENC），失败回退 OpenH264 */
    if (mpp_enc_open(w, h) == 0) return 0;
#endif

    if (WelsCreateSVCEncoder(&g_enc) != 0 || !g_enc) { fprintf(stderr, "WelsCreate fail\n"); return -1; }
    SEncParamExt p;
    memset(&p, 0, sizeof(p));
    g_enc->GetDefaultParams(&p);
    p.iUsageType = CAMERA_VIDEO_REAL_TIME;
    p.iPicWidth = w;
    p.iPicHeight = h;
    p.iTargetBitrate = REC_BITRATE;
    p.iRCMode = RC_BITRATE_MODE;
    p.fMaxFrameRate = g_rec_fps;
    p.uiIntraPeriod = g_rec_fps * 2;
    p.iTemporalLayerNum = 1;
    p.iSpatialLayerNum = 1;
    p.iMultipleThreadIdc = 2;
    p.bEnableFrameSkip = true;
    p.iComplexityMode = LOW_COMPLEXITY;
    p.bEnableDenoise = false;
    p.bEnableSceneChangeDetect = false;
    p.sSpatialLayers[0].iVideoWidth = w;
    p.sSpatialLayers[0].iVideoHeight = h;
    p.sSpatialLayers[0].fFrameRate = g_rec_fps;
    p.sSpatialLayers[0].iSpatialBitrate = REC_BITRATE;
    p.sSpatialLayers[0].uiProfileIdc = PRO_BASELINE;
    p.sSpatialLayers[0].sSliceArgument.uiSliceMode = SM_SINGLE_SLICE;
    if (g_enc->InitializeExt(&p) != 0) { fprintf(stderr, "enc init fail\n"); return -1; }
    int fmt = videoFormatI420;
    g_enc->SetOption(ENCODER_OPTION_DATAFORMAT, &fmt);
    return 0;
}

static void enc_frame(const uint8_t *data) {
#ifdef HAVE_MPP
    if (g_use_mpp && g_img_rot == 0) {
        mpp_enc_write_nv12(data, cam.w, cam.h, cam.stride);
        g_rec_frames++;
        if (g_fts_n < (int)(sizeof(g_fts) / sizeof(g_fts[0])))
            g_fts[g_fts_n++] = g_v4l_ts ? (double)g_v4l_ts / 1000.0 : now_ms();
        return;
    }
#endif
    nv12_to_i420_rot(data, cam.w, cam.h, cam.stride, i420_y, i420_u, i420_v);
#ifdef HAVE_MPP
    if (g_use_mpp) {
        mpp_enc_write(i420_y, i420_u, i420_v);
        g_rec_frames++;
        if (g_fts_n < (int)(sizeof(g_fts) / sizeof(g_fts[0])))
            g_fts[g_fts_n++] = g_v4l_ts ? (double)g_v4l_ts / 1000.0 : now_ms();
        return;
    }
#endif
    SSourcePicture pic;
    memset(&pic, 0, sizeof(pic));
    pic.iPicWidth = i420_w;
    pic.iPicHeight = i420_h;
    pic.iColorFormat = videoFormatI420;
    pic.iStride[0] = i420_w;
    pic.iStride[1] = pic.iStride[2] = i420_w / 2;
    pic.pData[0] = i420_y;
    pic.pData[1] = i420_u;
    pic.pData[2] = i420_v;
    SFrameBSInfo info;
    memset(&info, 0, sizeof(info));
    if (g_enc->EncodeFrame(&pic, &info) != 0) return;
    if (info.eFrameType == videoFrameTypeSkip) return;
    for (int l = 0; l < info.iLayerNum; l++) {
        SLayerBSInfo *li = &info.sLayerInfo[l];
        int off = 0;
        for (int s = 0; s < li->iNalCount; s++) {
            size_t n = (size_t)li->pNalLengthInByte[s];
            if (g_vf && n) {
                if (fwrite(li->pBsBuf + off, 1, n, g_vf) != n) {
                    if (!g_rec_err) printf("REC write error: %s\n", strerror(errno));
                    g_rec_err = 1;
                } else {
                    g_rec_bytes += (long)n;
                }
            }
            off += (int)n;
        }
    }
    g_rec_frames++;
    if (g_fts_n < (int)(sizeof(g_fts) / sizeof(g_fts[0])))
        g_fts[g_fts_n++] = g_v4l_ts ? (double)g_v4l_ts / 1000.0 : now_ms();
}

static int cmp_double(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return x < y ? -1 : (x > y ? 1 : 0);
}

static int wait_with_timeout(pid_t pid, int ms, int *st) {
    int waited = 0;
    while (waited < ms) {
        pid_t r = waitpid(pid, st, WNOHANG);
        if (r == pid) return 1;
        if (r < 0 && errno != EINTR) return -1;
        usleep(50000);
        waited += 50;
    }
    kill(pid, SIGKILL);
    waitpid(pid, st, 0);
    return 0;
}

// ---------------- 720p60 录像管线切换 ----------------
// 录像时把 sensor/ISP 切到 1280x720@60，结束后恢复 2592->480 预览。
// AIQ 必须重启，并在其进入 wait stream start 事件后再开流（实测等待 2s 足够）。
static void hb_touch(void);   // 前置声明: 切换耗时长, 需维持 camera.sh 看门狗心跳

static int media_ctl_fmt(const char *dev, const char *ent, const char *fmt) {
    char cmd[512];
    snprintf(cmd, sizeof(cmd), "media-ctl -d %s --set-v4l2 '\"%s\":0[fmt:%s]' 2>/dev/null",
             dev, ent, fmt);
    return system(cmd);
}

static int pipe_apply(int is720) {
    const char *fmt = is720 ? "SGRBG10_1X10/1280x720" : "SGRBG10_1X10/2592x1944";
    int w = is720 ? 1280 : 640, h = is720 ? 720 : 480;
    printf("PIPE apply %s\n", is720 ? "720p60" : "2592->480p");
    hb_touch();
    cam_close();
    system("start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null");
    system("killall -9 rkaiq_3A_server 2>/dev/null");
    usleep(300000);
    system("rm -f /tmp/.rkaiq_3A");
    system("media-ctl -d /dev/media1 --link '\"m01_b_gc05a2 2-0037\":0 -> \"rockchip-csi2-dphy3\":0[1]' 2>/dev/null");
    media_ctl_fmt("/dev/media1", "m01_b_gc05a2 2-0037", fmt);
    media_ctl_fmt("/dev/media1", "rockchip-csi2-dphy3", fmt);
    media_ctl_fmt("/dev/media1", "rockchip-mipi-csi2", fmt);
    media_ctl_fmt("/dev/media3", "rkcif-mipi-lvds2", fmt);
    media_ctl_fmt("/dev/media3", "rkisp-isp-subdev", fmt);
    system("setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &");
    usleep(2000000);
    hb_touch();
    if (cam_open() < 0) { printf("PIPE cam_open fail\n"); return -1; }
    if (cam_config(w, h, 4) < 0) { printf("PIPE cam_config fail\n"); cam_close(); return -1; }
    int got = 0;
    for (int i = 0; i < 20; i++) {
        hb_touch();
        int idx = cam_wait(200);
        if (idx >= 0) { cam_requeue(idx); got = 1; break; }
    }
    hb_touch();
    g_seq_init = 0;
    build_preview_maps();
    if (!got) { printf("PIPE no frame\n"); cam_close(); return -1; }
    printf("PIPE apply ok %dx%d\n", cam.w, cam.h);
    return 0;
}

static int pipe_switch(int to720) {
    if (g_pipe720 == to720) return 0;
    ui_toast(to720 ? "切换720P60..." : "恢复预览...", 2);
    if (pipe_apply(to720) == 0) { g_pipe720 = to720; return 0; }
    printf("PIPE switch %d fail, restore %d\n", to720, g_pipe720);
    pipe_apply(g_pipe720);
    return -1;
}

static void rec_restore_pipe(void) {
    if (!g_pipe720) return;
    printf("REC restore preview mode\n");
    g_rec_fps = REC_FPS;
    if (pipe_switch(0) != 0) printf("REC restore 480p fail\n");
}

static void rec_start(void) {
    if (g_rec) return;
    mkdir("/userdisk/videos", 0755);
    struct statvfs vfs;
    if (statvfs("/userdisk", &vfs) == 0) {
        double free_mb = (double)vfs.f_bavail * vfs.f_frsize / 1048576.0;
        if (free_mb < 200.0) {
            printf("REC no space free=%.0fMB\n", free_mb);
            ui_toast("空间不足", 2);
            return;
        }
    }
    if (!g_pipe720) {
        if (pipe_switch(1) != 0) {
            printf("REC 720p60 unavailable, fallback 480p30\n");
            ui_toast("720P不可用,用480P", 2);
        }
    }
    if (cam.fd < 0) { printf("REC no camera\n"); ui_toast("相机不可用", 2); return; }
    g_rec_fps = g_pipe720 ? 60 : REC_FPS;
    media_path(g_vfile, sizeof(g_vfile), "/userdisk/videos", "VID", "h264");
    snprintf(g_vmp4, sizeof(g_vmp4), "%s", g_vfile);
    char *dot = strrchr(g_vmp4, '.');
    if (dot) strcpy(dot, ".mp4");
    if (g_img_rot == 90 || g_img_rot == 270) {
        if (enc_init(cam.h, cam.w) < 0) { rec_restore_pipe(); return; }
    } else {
        if (enc_init(cam.w, cam.h) < 0) { rec_restore_pipe(); return; }
    }
    g_vf = fopen(g_vfile, "wb");
    if (!g_vf) { perror("open video"); rec_restore_pipe(); return; }
    g_rec = true;
    g_rec_start = now_ms();
    g_rec_frames = 0;
    g_rec_bytes = 0;
    g_rec_err = 0;
    g_fts_n = 0;
    g_seq_init = 0;
    g_seq_drops = 0;
    printf("REC start %s %dx%d\n", g_vfile, i420_w, i420_h);
}

static void rec_stop(void) {
    if (!g_rec) return;
    g_rec = false;
#ifdef HAVE_MPP
    if (g_use_mpp) mpp_enc_close();   /* 先 EOS 排空并写盘，再关文件 */
#endif
    if (g_vf) { fflush(g_vf); fclose(g_vf); g_vf = NULL; }
    double dur = (now_ms() - g_rec_start) / 1000.0;
    int mfps = 0;
    if (g_fts_n >= 12) {
        double d[4095];
        int dn = 0;
        for (int i = 3; i < g_fts_n; i++) {
            double v = g_fts[i] - g_fts[i - 1];
            if (v > 1.0 && v < 1000.0) d[dn++] = v;
        }
        if (dn >= 8) {
            qsort(d, dn, sizeof(double), cmp_double);
            double med = d[dn / 2];
            if (med > 0.0) mfps = (int)(1000.0 / med + 0.5);
            printf("REC cadence median=%.1fms n=%d\n", med, dn);
        }
    }
    printf("REC frames=%d drops=%ld werr=%d\n", g_rec_frames, g_seq_drops, g_rec_err);
    if (mfps <= 0) mfps = (int)(g_rec_frames / (dur > 0.1 ? dur : 0.1) + 0.5);
    if (mfps < 5) mfps = 5;
    if (mfps > REC_MAX_FPS) mfps = REC_MAX_FPS;
    char fpsf[300];
    snprintf(fpsf, sizeof(fpsf), "%s.fps", g_vfile);
    FILE *ffp = fopen(fpsf, "w");
    if (ffp) { fprintf(ffp, "%d\n", mfps); fclose(ffp); }
    printf("REC stop %.1fs frames=%d fps=%d bytes=%ld -> %s\n", dur, g_rec_frames, mfps, g_rec_bytes, g_vfile);
    if (g_enc) {
        g_enc->Uninitialize();
        WelsDestroySVCEncoder(g_enc);
        g_enc = NULL;
    }
    if (g_rec_frames <= 0) { unlink(g_vfile); unlink(fpsf); rec_restore_pipe(); return; }
    const char *ff = access("/usr/bin/ffmpeg", X_OK) == 0 ? "/usr/bin/ffmpeg" : "ffmpeg";
    char fr[32];
    snprintf(fr, sizeof(fr), "%d", mfps);
    pid_t pid = fork();
    if (pid < 0) {
        printf("ffmpeg fork failed: %s, keep %s\n", strerror(errno), g_vfile);
        return;
    }
    if (pid == 0) {
        execl(ff, ff, "-y", "-loglevel", "error", "-framerate", fr, "-f", "h264",
              "-i", g_vfile, "-c", "copy", "-movflags", "+faststart", g_vmp4, (char *)NULL);
        _exit(127);
    }
    int st = 0;
    int wr = wait_with_timeout(pid, 60000, &st);
    if (wr == 0) printf("MP4 timeout, ffmpeg killed\n");
    int ff_ok = wr == 1 && WIFEXITED(st) && WEXITSTATUS(st) == 0;
    struct stat sb;
    if (ff_ok && stat(g_vmp4, &sb) == 0 && sb.st_size > 1024) {
        printf("MP4 ok %s %ld bytes\n", g_vmp4, (long)sb.st_size);
        unlink(g_vfile);
        unlink(fpsf);
    } else {
        printf("MP4 failed rc=%d, keep %s\n",
               WIFEXITED(st) ? WEXITSTATUS(st) : -1, g_vfile);
    }
    rec_restore_pipe();
}

// ---------------- 旋转输出 ----------------
// 16x16 分块: 把跨行随机读限制在 1KB 块内, 显著降低 cache miss
static void rotate_to(uint32_t *dst, int pitch_px) {
    enum { B = 16 };
    if (g_rot == 90) {
        // panel(px,py) = canvas(lx=py, ly=479-px)
        for (int py0 = 0; py0 < 960; py0 += B)
            for (int px0 = 0; px0 < 480; px0 += B)
                for (int py = py0; py < py0 + B && py < 960; py++) {
                    uint32_t *d = dst + (size_t)py * pitch_px;
                    const uint32_t *col = canvas + py;
                    for (int px = px0; px < px0 + B && px < 480; px++)
                        d[px] = col[(size_t)(479 - px) * CW];
                }
    } else {
        // panel(px,py) = canvas(lx=959-py, ly=px)
        for (int py0 = 0; py0 < 960; py0 += B)
            for (int px0 = 0; px0 < 480; px0 += B)
                for (int py = py0; py < py0 + B && py < 960; py++) {
                    uint32_t *d = dst + (size_t)py * pitch_px;
                    int lx = 959 - py;
                    for (int px = px0; px < px0 + B && px < 480; px++)
                        d[px] = canvas[(size_t)px * CW + lx];
                }
    }
}

static void present(void) {
    if (!fb_map) return;
    rotate_to((uint32_t *)fb_map, (int)fb_pitch_px);
}

// ---------------- 相册状态 ----------------
#define MAX_MEDIA 300
#define MAX_SCAN 1024
enum { MT_PHOTO = 1, MT_VIDEO = 2 };
struct MediaItem {
    char path[260];
    int type;
    time_t mt;
};
static struct MediaItem g_media[MAX_SCAN];
static int g_media_n = 0;
static int g_media_i = 0;

static uint8_t *g_rgb = NULL;     // 640*480*3
static uint8_t *g_vbuf = NULL;    // 640*480*3 视频拼帧
static size_t g_vfill = 0;
static int g_vfd = -1;
static pid_t g_vpid = -1;
static int g_vplaying = 0;
static int g_vframes = 0;
static double g_vstart_ms = 0;

// ---------------- UI ----------------
static char g_toast[64] = "";
static double g_toast_until = 0;

static const uint32_t COL_BAR = 0x14181C;
static const uint32_t COL_WHITE = 0xFFFFFF;
static const uint32_t COL_GRAY = 0x9AA4AE;
static const uint32_t COL_DIM = 0x5A646E;
static const uint32_t COL_RED = 0xFF3B30;
static const uint32_t COL_BTN = 0x232A33;
static const uint32_t COL_BTN_RED = 0x3A1E1E;
static const uint32_t COL_BTN_EXIT = 0x2A1C1E;

#define PB_X 660
#define PB_W 280
#define PB_H 56
#define PB_Y0 52
#define PB_DY 64

static void ui_status_parts(char *cn, size_t cnn, char *asc, size_t ascn) {
    cn[0] = 0;
    asc[0] = 0;
    if (g_toast[0] && (g_toast_until == 0 || now_ms() < g_toast_until)) {
        snprintf(cn, cnn, "%s", g_toast);
        return;
    }
    if (g_mode == 0) {
        if (g_rec) {
            int sec = (int)((now_ms() - g_rec_start) / 1000.0);
            snprintf(cn, cnn, "录制中");
            snprintf(asc, ascn, "%d:%02d", sec / 60, sec % 60);
        } else {
            snprintf(cn, cnn, "相机");
        }
    } else {
        if (g_media_n == 0) {
            snprintf(cn, cnn, "没有照片或视频");
        } else {
            snprintf(cn, cnn, "%s", g_media[g_media_i].type == MT_VIDEO ? "视频" : "照片");
            snprintf(asc, ascn, "%d/%d", g_media_i + 1, g_media_n);
        }
    }
}

static void ui_button(int i, const char *label, uint32_t fg, uint32_t bg) {
    int x = PB_X, y = PB_Y0 + i * PB_DY;
    cfill_round(x, y, PB_W, PB_H, 10, bg);
    cstroke_rect(x, y, PB_W, PB_H, 2, 0x39434F);
    int tw = cn_text_width(label);
    cn_draw_text(x + (PB_W - tw) / 2, y + (PB_H - CN_CELL_H) / 2, fg, label);
}

static void ui_panel_draw(void) {
    cfill(PANEL_X, 0, PANEL_W, CH, COL_BAR);
    cfill(PANEL_X, 0, 2, CH, 0x2A3038);

    char cn[64], asc[32];
    ui_status_parts(cn, sizeof(cn), asc, sizeof(asc));
    int wcn = cn_text_width(cn);
    int wa = asc[0] ? text_width(asc, 3) + 10 : 0;
    int x = PANEL_X + (PANEL_W - wcn - wa) / 2;
    cn_draw_text(x, 2, COL_GRAY, cn);
    if (wa) draw_text(x + wcn + 10, 2 + (CN_CELL_H - 21) / 2, 3, COL_GRAY, asc);

    if (g_mode == 0) {
        ui_button(0, "拍照", g_rec ? COL_DIM : COL_WHITE, COL_BTN);
        ui_button(1, g_rec ? "停止" : "录像", g_rec ? 0xFF8078 : COL_WHITE,
                  g_rec ? COL_BTN_RED : COL_BTN);
        ui_button(2, "相册", g_rec ? COL_DIM : COL_WHITE, COL_BTN);
        ui_button(3, "画面", COL_WHITE, COL_BTN);
        ui_button(4, "旋转", COL_WHITE, COL_BTN);
        ui_button(5, "退出", 0xFFB0AA, COL_BTN_EXIT);
    } else {
        ui_button(0, "返回", COL_WHITE, COL_BTN);
        ui_button(1, "上一张", g_media_n ? COL_WHITE : COL_DIM, COL_BTN);
        ui_button(2, "下一张", g_media_n ? COL_WHITE : COL_DIM, COL_BTN);
        int isv = g_media_n && g_media[g_media_i].type == MT_VIDEO;
        ui_button(3, isv && g_vplaying ? "暂停" : "播放", isv ? COL_WHITE : COL_DIM, COL_BTN);
        ui_button(4, "删除", g_media_n ? 0xFFB0AA : COL_DIM, COL_BTN);
    }
}

static void ui_toast(const char *s, double secs) {
    snprintf(g_toast, sizeof(g_toast), "%s", s);
    g_toast_until = secs > 0 ? now_ms() + secs * 1000.0 : 0;
    ui_panel_draw();
    present();
}

static void ui_rec_overlay(void) {
    if (!g_rec) return;
    int sec = (int)((now_ms() - g_rec_start) / 1000.0);
    char buf[32];
    snprintf(buf, sizeof(buf), "REC %d:%02d", sec / 60, sec % 60);
    int tw = text_width(buf, 3);
    cfill(10, 10, tw + 46, 38, 0x000000);
    cfill_circle(30, 29, 7, COL_RED);
    draw_text(48, 18, 3, COL_WHITE, buf);
    cstroke_rect(0, 0, MEDIA_W, MEDIA_H, 4, COL_RED);
}

static void ui_flash(void) {
    cfill(0, 0, MEDIA_W, MEDIA_H, COL_WHITE);
    present();
    usleep(60000);
}

// ---------------- 自动对焦 (dw9714 VCM) ----------------
static int g_vcm_fd = -1;
static int g_focus_last = -1;

static int vcm_open(void) {
    if (g_vcm_fd >= 0) return 0;
    for (int i = 0; i < 16; i++) {
        char sp[64], nm[64];
        snprintf(sp, sizeof(sp), "/sys/class/video4linux/v4l-subdev%d/name", i);
        FILE *f = fopen(sp, "r");
        if (!f) continue;
        if (!fgets(nm, sizeof(nm), f)) { fclose(f); continue; }
        fclose(f);
        if (!strstr(nm, "dw9714")) continue;
        char dp[64];
        snprintf(dp, sizeof(dp), "/dev/v4l-subdev%d", i);
        int fd = open(dp, O_RDWR);
        if (fd < 0) continue;
        g_vcm_fd = fd;
        printf("VCM %s (%s)", dp, nm);
        return 0;
    }
    return -1;
}

static void vcm_set(int v) {
    if (g_vcm_fd < 0) return;
    struct v4l2_control c;
    memset(&c, 0, sizeof(c));
    c.id = V4L2_CID_FOCUS_ABSOLUTE;
    c.value = v;
    if (ioctl(g_vcm_fd, VIDIOC_S_CTRL, &c) < 0) perror("VCM set");
}

// ---------------- 传感器状态 (gc05a2 subdev) ----------------
struct SensorState {
    int exposure;
    int again;
    int dgain;
    int focus;
};

static int g_sensor_fd = -1;

static int sensor_open(void) {
    if (g_sensor_fd >= 0) return 0;
    for (int i = 0; i < 16; i++) {
        char sp[64], nm[64];
        snprintf(sp, sizeof(sp), "/sys/class/video4linux/v4l-subdev%d/name", i);
        FILE *f = fopen(sp, "r");
        if (!f) continue;
        if (!fgets(nm, sizeof(nm), f)) { fclose(f); continue; }
        fclose(f);
        if (!strstr(nm, "gc05a2")) continue;
        char dp[64];
        snprintf(dp, sizeof(dp), "/dev/v4l-subdev%d", i);
        int fd = open(dp, O_RDWR);
        if (fd < 0) continue;
        g_sensor_fd = fd;
        printf("SENSOR %s (%s)", dp, nm);
        return 0;
    }
    return -1;
}

static int sensor_get_ctrl(unsigned int id) {
    struct v4l2_control c;
    memset(&c, 0, sizeof(c));
    c.id = id;
    if (ioctl(g_sensor_fd, VIDIOC_G_CTRL, &c) < 0) return -1;
    return c.value;
}

// ISP 关闭前读取, 作为本次 RAW 帧的拍摄参数
static void sensor_read_state(struct SensorState *s) {
    s->exposure = -1;
    s->again = -1;
    s->dgain = -1;
    s->focus = g_focus_last;
    if (sensor_open() != 0) return;
    s->exposure = sensor_get_ctrl(V4L2_CID_EXPOSURE);
    s->again = sensor_get_ctrl(V4L2_CID_ANALOGUE_GAIN);
    s->dgain = sensor_get_ctrl(V4L2_CID_DIGITAL_GAIN);
}


static double frame_sharp(const uint8_t *y, int w, int h, int stride) {
    long long sum = 0;
    double sum2 = 0;
    int n = 0;
    if (w < 16 || h < 16) return 0;
    int x0 = w / 4, x1 = 3 * w / 4;
    int y0 = h / 4, y1 = 3 * h / 4;
    for (int yy = y0; yy < y1; yy++) {
        const uint8_t *row = y + (size_t)yy * stride;
        const uint8_t *up = row - stride;
        const uint8_t *dn = row + stride;
        for (int xx = x0; xx < x1; xx++) {
            int l = 4 * row[xx] - up[xx] - dn[xx] - row[xx - 1] - row[xx + 1];
            sum += l;
            sum2 += (double)l * l;
            n++;
        }
    }
    double mean = n ? (double)sum / n : 0;
    return n ? sum2 / n - mean * mean : 0;
}

static double af_measure(int f) {
    vcm_set(f);
    double s = -1;
    int idx = -1;
    for (int k = 0; k < 5; k++) {
        idx = cam_wait(800);
        if (idx < 0) return -1;
        if (k < 4) { cam_requeue(idx); idx = -1; }
    }
    if (idx >= 0) {
        s = frame_sharp(cam.buf[idx], cam.w, cam.h, cam.stride);
        cam_requeue(idx);
    }
    return s;
}

static int autofocus(void) {
    if (vcm_open() != 0) { printf("AF: no vcm\n"); return -1; }
    if (cam.w < 64 || cam.h < 64) return -1;
    printf("AF begin %dx%d\n", cam.w, cam.h);
    int best_f = 32;
    double best_s = -1;
    static const int coarse[] = { 0, 16, 32, 48, 64 };
    for (unsigned i = 0; i < sizeof(coarse) / sizeof(coarse[0]); i++) {
        double s = af_measure(coarse[i]);
        printf("AF coarse f=%d s=%.1f\n", coarse[i], s);
        if (s > best_s) { best_s = s; best_f = coarse[i]; }
    }
    int fine[5] = { best_f - 8, best_f - 4, best_f, best_f + 4, best_f + 8 };
    for (int i = 0; i < 5; i++) {
        int f = fine[i];
        if (f < 0 || f > 64) continue;
        double s = af_measure(f);
        printf("AF fine f=%d s=%.1f\n", f, s);
        if (s > best_s) { best_s = s; best_f = f; }
    }
    vcm_set(best_f);
    g_focus_last = best_f;
    printf("AF best=%d sharp=%.1f\n", best_f, best_s);
    return best_f;
}

// ---------------- RAW 抓帧 (rkcif /dev/video11, BA10) ----------------
// 与 JPEG 顺序采集, 非同一帧; 先关闭 ISP(video29) 再打开, 否则 EBUSY
static void ext_path(const char *src, const char *ext, char *out, size_t n) {
    snprintf(out, n, "%s", src);
    char *dot = strrchr(out, '.');
    char *slash = strrchr(out, '/');
    if (dot && (!slash || dot > slash)) *dot = '\0';
    size_t len = strlen(out);
    if (len + strlen(ext) + 1 <= n) snprintf(out + len, n - len, "%s", ext);
}

static int write_raw_json(const char *json_path, const char *jpg_path, const char *dng_name,
                          int w, int h, int stride, size_t data_bytes, size_t bytesused,
                          const struct SensorState *st, const struct timespec *ts,
                          int pack_roundtrip, double lag1, double lag2, int pack_ok) {
    char tmp[336];
    snprintf(tmp, sizeof(tmp), "%s.tmp", json_path);
    FILE *fp = fopen(tmp, "w");
    if (!fp) { perror("RAW json fopen"); return -1; }

    const char *base = strrchr(jpg_path, '/');
    base = base ? base + 1 : jpg_path;
    char tbuf[32];
    struct tm tmv;
    time_t sec = ts->tv_sec;
    localtime_r(&sec, &tmv);
    strftime(tbuf, sizeof(tbuf), "%Y-%m-%d %H:%M:%S", &tmv);
    long ms = ts->tv_nsec / 1000000;
    long long epoch_ms = (long long)ts->tv_sec * 1000 + ms;
    int active = w * 5 / 4;   // 4 像素/5 字节

    fprintf(fp, "{\n");
    fprintf(fp, "  \"schema\": \"dictpen-raw/1\",\n");
    fprintf(fp, "  \"device\": \"DictPen X7\",\n");
    fprintf(fp, "  \"sensor\": \"gc05a2\",\n");
    fprintf(fp, "  \"video_node\": \"%s\",\n", RAW_DEV);
    fprintf(fp, "  \"capture_time\": \"%s.%03ld\",\n", tbuf, ms);
    fprintf(fp, "  \"timestamp_ms\": %lld,\n", epoch_ms);
    fprintf(fp, "  \"width\": %d,\n", w);
    fprintf(fp, "  \"height\": %d,\n", h);
    fprintf(fp, "  \"stride\": %d,\n", stride);
    fprintf(fp, "  \"active_bytes_per_line\": %d,\n", active);
    fprintf(fp, "  \"padding_bytes_per_line\": %d,\n", stride - active);
    fprintf(fp, "  \"data_bytes\": %zu,\n", data_bytes);
    fprintf(fp, "  \"bytesused\": %zu,\n", bytesused);
    fprintf(fp, "  \"pixel_format\": \"BA10\",\n");
    fprintf(fp, "  \"packing\": \"rockchip compact RAW10 (40-bit LE, 4px/5B)\",\n");
    fprintf(fp, "  \"packing_verified\": %s,\n", (pack_roundtrip && pack_ok) ? "true" : "false");
    fprintf(fp, "  \"packing_check\": {\"roundtrip\": %s, \"lag1\": %.3f, \"lag2\": %.3f},\n",
            pack_roundtrip ? "true" : "false", lag1, lag2);
    fprintf(fp, "  \"bayer\": \"GRBG\",\n");
    fprintf(fp, "  \"bayer_source\": \"driver mbus SGRBG10 + decoded image check\",\n");
    fprintf(fp, "  \"bit_depth\": 10,\n");
    fprintf(fp, "  \"black_level\": 64,\n");
    fprintf(fp, "  \"black_level_calibrated\": false,\n");
    fprintf(fp, "  \"black_level_note\": \"rough estimate, pending dark-frame calibration\",\n");
    fprintf(fp, "  \"white_level\": 1023,\n");
    fprintf(fp, "  \"exposure\": %d,\n", st->exposure);
    fprintf(fp, "  \"exposure_unit\": \"driver units (unverified)\",\n");
    fprintf(fp, "  \"analogue_gain\": %d,\n", st->again);
    fprintf(fp, "  \"analogue_gain_unit\": \"Q10 (1024=1x)\",\n");
    fprintf(fp, "  \"digital_gain\": %d,\n", st->dgain);
    fprintf(fp, "  \"focus\": %d,\n", st->focus);
    fprintf(fp, "  \"same_frame_as_jpeg\": false,\n");
    fprintf(fp, "  \"jpeg\": \"%s\",\n", base);
    fprintf(fp, "  \"dng\": \"%s\",\n", dng_name ? dng_name : "");
    fprintf(fp, "  \"dng_note\": \"设备端封装, ColorMatrix1 为未标定的 XYZ->sRGB 临时矩阵\",\n");
    fprintf(fp, "  \"note\": \"RAW 与 JPEG 顺序采集, 非同一帧, 也不是同一曝光时刻\",\n");
    fprintf(fp, "  \"raw_valid_area\": \"%dx%d active, row padding bytes are nonzero\"\n", w, h);
    fprintf(fp, "}\n");

    int ok = (fflush(fp) == 0);
    if (fclose(fp) != 0) ok = 0;
    if (!ok || rename(tmp, json_path) != 0) {
        perror("RAW json write");
        unlink(tmp);
        return -1;
    }
    return 0;
}

// ---------------- DNG 封装 (设备端, 未标定临时矩阵) ----------------
// 与 PC 端 dngpack.py 等价: IFD0 + 单 strip + 16-bit CFA, Rockchip compact RAW10 解包
#define DNG_BLACK 64
#define DNG_WHITE 1023

struct DngEnt {
    uint16_t tag, type;
    uint32_t count;
    uint8_t inl[4];          // count*typesize <= 4 时直接内联
    const uint8_t *payload;  // > 4 字节时的数据
    uint32_t plen;
    uint32_t off;
};

static void le16(uint8_t *p, unsigned v) { p[0] = v & 0xFF; p[1] = (v >> 8) & 0xFF; }
static void le32(uint8_t *p, unsigned v) {
    p[0] = v & 0xFF; p[1] = (v >> 8) & 0xFF; p[2] = (v >> 16) & 0xFF; p[3] = (v >> 24) & 0xFF;
}
static void le32s(uint8_t *p, int v) { le32(p, (unsigned)v); }

static void dng_unpack_row(const uint8_t *src, int w, uint16_t *dst) {
    const uint8_t *b = src;
    for (int x = 0; x < w; x += 4, b += 5) {
        dst[x + 0] = (uint16_t)(((b[1] & 0x03) << 8) | b[0]);
        dst[x + 1] = (uint16_t)(((b[2] & 0x0F) << 6) | (b[1] >> 2));
        dst[x + 2] = (uint16_t)(((b[3] & 0x3F) << 4) | (b[2] >> 4));
        dst[x + 3] = (uint16_t)((b[4] << 2) | (b[3] >> 6));
    }
}

// 打包器只用于自检: 验证 4px/5B 与解包公式互逆
static int dng_pack4(const uint16_t v[4], uint8_t b[5]) {
    for (int i = 0; i < 4; i++) if (v[i] > 1023) return -1;
    b[0] = (uint8_t)(v[0] & 0xFF);
    b[1] = (uint8_t)(((v[0] >> 8) & 0x03) | ((v[1] & 0x3F) << 2));
    b[2] = (uint8_t)(((v[1] >> 6) & 0x0F) | ((v[2] & 0x0F) << 4));
    b[3] = (uint8_t)(((v[2] >> 4) & 0x3F) | ((v[3] & 0x03) << 6));
    b[4] = (uint8_t)((v[3] >> 2) & 0xFF);
    return 0;
}

static int packing_roundtrip(void) {
    uint16_t v[4] = { 0, 1, 1023, 512 };
    uint8_t b[5];
    uint16_t o[4];
    if (dng_pack4(v, b) != 0) return 0;
    dng_unpack_row(b, 4, o);
    for (int i = 0; i < 4; i++) if (o[i] != v[i]) return 0;
    return 1;
}

// 运行时校验: 正确解码时同色 lag2 相关性应显著高于相邻 lag1
static void packing_stats(const uint8_t *raw, int w, int h, int stride, size_t len,
                          double *lag1, double *lag2, int *ok) {
    enum { N = 192 };
    uint16_t *row = (uint16_t *)malloc((size_t)w * 2);
    *lag1 = *lag2 = 0.0;
    *ok = 0;
    if (!row) return;
    if (stride <= 0) { free(row); return; }
    if (len) {
        int avail = (int)(len / (size_t)stride);
        if (avail < h) { h = avail; if (h < 8) { free(row); return; } }
    }
    int y0 = h / 2 - N / 2, x0 = (w / 2 - N / 2) & ~3;
    if (y0 < 0) y0 = 0;
    if (x0 < 0) x0 = 0;
    int x1 = x0 + N; if (x1 > w - 2) x1 = w - 2;
    int y1 = y0 + N; if (y1 > h) y1 = h;
    double sa = 0, sb = 0, saa = 0, sbb = 0, sab = 0;
    double sc = 0, scc = 0, sac = 0;
    long n = 0;
    for (int y = y0; y < y1; y++) {
        dng_unpack_row(raw + (size_t)y * stride, w, row);
        for (int x = x0; x < x1; x++) {
            double a = row[x], b = row[x + 1], c = row[x + 2];
            sa += a; sb += b; sc += c;
            saa += a * a; sbb += b * b; scc += c * c;
            sab += a * b; sac += a * c;
            n++;
        }
    }
    free(row);
    if (n < 1000) return;
    double ma = sa / n, mb = sb / n, mc = sc / n;
    double va = saa / n - ma * ma;
    double vb = sbb / n - mb * mb;
    double vc = scc / n - mc * mc;
    if (va <= 1e-6 || vb <= 1e-6 || vc <= 1e-6) return;
    *lag1 = (sab / n - ma * mb) / sqrt(va * vb);
    *lag2 = (sac / n - ma * mc) / sqrt(va * vc);
    if (*lag2 > 0.80 && *lag1 < *lag2 - 0.15) *ok = 1;
}

// GRBG 通道均值 -> AsShotNeutral (灰世界估计), 排除黑电平与饱和像素
static void dng_gray_neutral(const uint8_t *raw, int w, int h, int stride,
                             int black, int white, uint16_t *row, double out[3]) {
    unsigned long long sr = 0, sg = 0, sb = 0;
    unsigned long long nr = 0, ng = 0, nb = 0;
    for (int y = 0; y < h; y++) {
        dng_unpack_row(raw + (size_t)y * stride, w, row);
        int even = (y & 1) == 0;
        for (int x = 0; x < w; x++) {
            int v = row[x];
            if (v <= black || v >= white - 4) continue;
            int odd = x & 1;
            if (even) { if (odd) { sr += v; nr++; } else { sg += v; ng++; } }
            else      { if (odd) { sg += v; ng++; } else { sb += v; nb++; } }
        }
    }
    double r = nr ? (double)sr / nr : 1.0;
    double g = ng ? (double)sg / ng : 1.0;
    double b = nb ? (double)sb / nb : 1.0;
    if (g <= 0.0) g = 1.0;
    out[0] = r / g; out[1] = 1.0; out[2] = b / g;
    for (int i = 0; i < 3; i++) if (out[i] < 1e-4) out[i] = 1e-4;
    printf("DNG gray R/G/B=%.1f/%.1f/%.1f neutral=%.4f,1,%.4f\n", r, g, b, out[0], out[2]);
}

static struct DngEnt *ent_add(struct DngEnt *arr, int *n, uint16_t tag, uint16_t type,
                              uint32_t count, const void *data, uint32_t len) {
    struct DngEnt *e = &arr[(*n)++];
    memset(e, 0, sizeof(*e));
    e->tag = tag; e->type = type; e->count = count;
    e->payload = (const uint8_t *)data; e->plen = len;
    if (len <= 4 && data) memcpy(e->inl, data, len);
    return e;
}
#define ADD16(tg, v) do { uint8_t t_[2]; le16(t_, (unsigned)(v)); ent_add(e, &n, (tg), 3, 1, t_, 2); } while (0)
#define ADD32(tg, v) do { uint8_t t_[4]; le32(t_, (unsigned)(v)); ent_add(e, &n, (tg), 4, 1, t_, 4); } while (0)

static uint8_t *file_read_all(const char *path, size_t *len_out) {
    FILE *f = fopen(path, "rb");
    uint8_t *b = NULL;
    long n;
    *len_out = 0;
    if (!f) return NULL;
    if (fseek(f, 0, SEEK_END) == 0 && (n = ftell(f)) > 0 && n <= 8 * 1024 * 1024) {
        rewind(f);
        b = (uint8_t *)malloc((size_t)n);
        if (b && fread(b, 1, (size_t)n, f) == (size_t)n) *len_out = (size_t)n;
        else { free(b); b = NULL; }
    }
    fclose(f);
    return b;
}

static int jpeg_size(const uint8_t *b, size_t n, int *w, int *h) {
    size_t i;
    if (n < 4 || b[0] != 0xFF || b[1] != 0xD8) return -1;
    for (i = 2; i + 9 < n;) {
        unsigned len;
        if (b[i] != 0xFF) { i++; continue; }
        if (b[i + 1] == 0xD8 || b[i + 1] == 0x01 || (b[i + 1] >= 0xD0 && b[i + 1] <= 0xD7)) { i += 2; continue; }
        if (b[i + 1] == 0xD9 || b[i + 1] == 0xDA) break;
        len = ((unsigned)b[i + 2] << 8) | b[i + 3];
        if (len < 2) break;
        if (b[i + 1] >= 0xC0 && b[i + 1] <= 0xCF && b[i + 1] != 0xC4 && b[i + 1] != 0xC8 && b[i + 1] != 0xCC) {
            *h = ((int)b[i + 5] << 8) | b[i + 6];
            *w = ((int)b[i + 7] << 8) | b[i + 8];
            return (*w > 0 && *h > 0) ? 0 : -1;
        }
        i += 2 + len;
    }
    return -1;
}

// 由 RAW 生成 1/4 缩略图 JPEG, 避免把整张 1MB 原图塞进 DNG
static uint8_t *dng_make_thumb(const uint8_t *raw, int w, int h, int stride,
                               int black, int white, size_t *len_out) {
    int tw = w / 4, th = h / 4;
    uint8_t *rgb = (uint8_t *)malloc((size_t)tw * th * 3);
    uint16_t *r0 = (uint16_t *)malloc((size_t)w * 2);
    uint16_t *r1 = (uint16_t *)malloc((size_t)w * 2);
    uint8_t *out = NULL;
    *len_out = 0;
    if (!rgb || !r0 || !r1) { free(rgb); free(r0); free(r1); return NULL; }
    double sc = 255.0 / (white > black ? (white - black) : 1);
    for (int y = 0; y < th; y++) {
        dng_unpack_row(raw + (size_t)(y * 4) * stride, w, r0);
        dng_unpack_row(raw + (size_t)(y * 4 + 1) * stride, w, r1);
        for (int x = 0; x < tw; x++) {
            int sx = x * 4;
            double g = (r0[sx] + r1[sx + 1]) * 0.5;
            double ch[3] = { (double)r0[sx + 1], g, (double)r1[sx] };   // GRBG: R,G,B
            for (int c = 0; c < 3; c++) {
                double v = (ch[c] - black) * sc;
                if (v < 0) v = 0;
                if (v > 255) v = 255;
                v = pow(v / 255.0, 1.0 / 2.2) * 255.0;
                rgb[((size_t)y * tw + x) * 3 + c] = (uint8_t)(v + 0.5);
            }
        }
    }
    if (stbi_write_jpg("/tmp/dng_thumb.jpg", tw, th, 3, rgb, 85) != 0)
        out = file_read_all("/tmp/dng_thumb.jpg", len_out);
    unlink("/tmp/dng_thumb.jpg");
    free(rgb); free(r0); free(r1);
    return out;
}

static int dng_write(const char *path, const uint8_t *raw, size_t raw_len,
                     int w, int h, int stride, int black, int white,
                     const struct SensorState *st, const struct timespec *ts,
                     const char *preview_jpg, double neutral_out[3]) {
    if (w <= 0 || h <= 0 || (w & 3) || stride < (w * 5 + 3) / 4 || raw_len < (size_t)stride * h) {
        printf("DNG bad input %dx%d stride=%d len=%zu\n", w, h, stride, raw_len);
        return -1;
    }
    uint16_t *row = (uint16_t *)malloc((size_t)w * 2);
    if (!row) { printf("DNG oom row\n"); return -1; }
    double neutral[3];
    dng_gray_neutral(raw, w, h, stride, black, white, row, neutral);
    if (neutral_out) memcpy(neutral_out, neutral, sizeof(neutral));

    char desc[420];
    snprintf(desc, sizeof(desc),
             "DictPen X7 gc05a2 RAW, uncalibrated. BlackLevel=%d (estimate), WhiteLevel=%d. "
             "AsShotNeutral=gray-world estimate. ColorMatrix1=XYZ->sRGB (provisional, uncalibrated). "
             "Exposure=%d AnalogueGain=%d (driver units, uncalibrated). "
             "RAW and JPEG captured sequentially, not the same frame.",
             black, white, st ? st->exposure : 0, st ? st->again : 0);

    char datetime[20] = "1970:01:01 00:00:00";
    if (ts) {
        struct tm tmv;
        time_t sec = ts->tv_sec;
        localtime_r(&sec, &tmv);
        strftime(datetime, sizeof(datetime), "%Y:%m:%d %H:%M:%S", &tmv);
    }

    static const char make_s[] = "DictPen";
    static const char model_s[] = "DictPen X7";
    static const char soft_s[] = "DictPen raw2dng 1.0";
    static const char uniq_s[] = "DictPen X7 gc05a2";
    uint8_t cfa[4] = { 1, 0, 2, 1 };       // GRBG
    uint8_t dngver[4] = { 1, 1, 0, 0 };
    uint8_t dngback[4] = { 1, 0, 0, 0 };
    uint8_t bayer3[3] = { 0, 1, 2 };
    uint8_t dims[8], active[16], neutral_buf[24], cm_buf[72];
    le32(dims, (unsigned)w); le32(dims + 4, (unsigned)h);
    le32(active, 0); le32(active + 4, 0); le32(active + 8, (unsigned)h); le32(active + 12, (unsigned)w);
    static const int cm_vals[9] = {
        3133856, -1616867, -490615,
        -978769, 1916142, 33454,
        71945, -228991, 1405243
    };
    for (int i = 0; i < 9; i++) { le32s(cm_buf + i * 8, cm_vals[i]); le32(cm_buf + i * 8 + 4, 1000000); }
    for (int i = 0; i < 3; i++) {
        int nv = (int)(neutral[i] * 10000.0 + 0.5);
        if (nv < 0) nv = 0;
        le32(neutral_buf + i * 8, (unsigned)nv); le32(neutral_buf + i * 8 + 4, 10000);
    }

    struct DngEnt e[40];
    int n = 0;
    uint8_t *pv = NULL;
    size_t pv_len = 0;
    int pv_w = 0, pv_h = 0;
    pv = dng_make_thumb(raw, w, h, stride, black, white, &pv_len);
    if (!pv && preview_jpg && preview_jpg[0]) {
        pv = file_read_all(preview_jpg, &pv_len);
    }
    if (pv && jpeg_size(pv, pv_len, &pv_w, &pv_h) != 0) { free(pv); pv = NULL; }
    if (!pv) printf("DNG preview skipped\n");
    uint8_t sub_val[4] = { 0, 0, 0, 0 };
    struct DngEnt *sub_e = NULL;
    ADD32(254, 0);
    ADD32(256, w);
    ADD32(257, h);
    ADD16(258, 16);
    ADD16(259, 1);
    ADD16(262, 32803);
    ent_add(e, &n, 270, 2, (uint32_t)strlen(desc) + 1, desc, (uint32_t)strlen(desc) + 1);
    ent_add(e, &n, 271, 2, (uint32_t)sizeof(make_s), make_s, (uint32_t)sizeof(make_s));
    ent_add(e, &n, 272, 2, (uint32_t)sizeof(model_s), model_s, (uint32_t)sizeof(model_s));
    uint8_t strip[4] = { 0, 0, 0, 0 };
    struct DngEnt *strip_e = ent_add(e, &n, 273, 4, 1, strip, 4);
    ADD16(274, 1);
    ADD16(277, 1);
    ADD32(278, h);
    ADD32(279, (unsigned)w * (unsigned)h * 2u);
    uint8_t res[8];
    le32(res, 72); le32(res + 4, 1);
    ent_add(e, &n, 282, 5, 1, res, 8);
    ent_add(e, &n, 283, 5, 1, res, 8);
    ADD16(284, 1);
    ADD16(296, 2);
    ent_add(e, &n, 305, 2, (uint32_t)sizeof(soft_s), soft_s, (uint32_t)sizeof(soft_s));
    ent_add(e, &n, 306, 2, (uint32_t)strlen(datetime) + 1, datetime, (uint32_t)strlen(datetime) + 1);
    uint8_t cfa_dim[4];
    le16(cfa_dim, 2); le16(cfa_dim + 2, 2);
    ent_add(e, &n, 33421, 3, 2, cfa_dim, 4);
    ent_add(e, &n, 33422, 1, 4, cfa, 4);
    ent_add(e, &n, 50706, 1, 4, dngver, 4);
    ent_add(e, &n, 50707, 1, 4, dngback, 4);
    ent_add(e, &n, 50708, 2, (uint32_t)sizeof(uniq_s), uniq_s, (uint32_t)sizeof(uniq_s));
    ent_add(e, &n, 50710, 1, 3, bayer3, 3);
    ADD16(50711, 1);
    uint8_t aspect[4];
    le16(aspect, 1); le16(aspect + 2, 1);
    ent_add(e, &n, 50713, 3, 2, aspect, 4);
    ADD16(50714, black);
    ADD16(50717, white);
    uint8_t origin[4] = { 0, 0, 0, 0 };
    ent_add(e, &n, 50719, 3, 2, origin, 4);
    ent_add(e, &n, 50720, 4, 2, dims, 8);
    ent_add(e, &n, 50721, 10, 9, cm_buf, 72);
    ent_add(e, &n, 50728, 5, 3, neutral_buf, 24);
    ADD16(50778, 21);   // D65, 临时
    ent_add(e, &n, 50829, 4, 4, active, 16);
    if (pv) sub_e = ent_add(e, &n, 330, 4, 1, sub_val, 4);
    {
        static const int32_t bexp[2] = { 0, 1 };           // BaselineExposure = 0 EV
        static const double noise_p[2] = { 0.0, 2.4e-5 };  // 暗帧实测 σ≈4.7DN/959, 仅读出噪声项
        ent_add(e, &n, 50730, 10, 1, bexp, 8);
        ent_add(e, &n, 51041, 12, 2, noise_p, 16);
    }

    uint32_t ifd_size = 2 + 12 * (uint32_t)n + 4;
    uint32_t data_off = 8 + ifd_size;
    uint32_t extra_len = 0;
    for (int i = 0; i < n; i++) {
        if (e[i].plen > 4) {
            if (extra_len & 1) extra_len++;
            e[i].off = data_off + extra_len;
            extra_len += e[i].plen;
        }
    }
    if (extra_len & 1) extra_len++;
    uint32_t pixel_off = data_off + extra_len;
    if (pixel_off & 3) pixel_off = (pixel_off + 3) & ~3u;
    le32(strip_e->inl, pixel_off);   // 回填 StripOffsets
    uint32_t ifd1_off = (pixel_off + (uint32_t)w * (uint32_t)h * 2u + 3u) & ~3u;
    if (sub_e) le32(sub_e->inl, ifd1_off);

    char tmp[340];
    snprintf(tmp, sizeof(tmp), "%s.tmp", path);
    FILE *fp = fopen(tmp, "wb");
    if (!fp) { perror("DNG fopen"); free(row); return -1; }

    uint8_t hdr[8];
    hdr[0] = 'I'; hdr[1] = 'I'; le16(hdr + 2, 42); le32(hdr + 4, 8);
    fwrite(hdr, 1, 8, fp);
    uint8_t cnt[2];
    le16(cnt, (unsigned)n);
    fwrite(cnt, 1, 2, fp);
    int ord[40];
    for (int i = 0; i < n; i++) ord[i] = i;
    for (int i = 1; i < n; i++) {
        int k = ord[i], j = i - 1;
        while (j >= 0 && e[ord[j]].tag > e[k].tag) { ord[j + 1] = ord[j]; j--; }
        ord[j + 1] = k;
    }
    for (int i = 0; i < n; i++) {
        struct DngEnt *en = &e[ord[i]];
        uint8_t ent[12];
        le16(ent, en->tag); le16(ent + 2, en->type); le32(ent + 4, en->count);
        if (en->plen > 4) le32(ent + 8, en->off);
        else memcpy(ent + 8, en->inl, 4);
        fwrite(ent, 1, 12, fp);
    }
    uint8_t zero4[4] = { 0, 0, 0, 0 };
    fwrite(zero4, 1, 4, fp);

    uint8_t *extra = (uint8_t *)calloc(1, extra_len ? extra_len : 1);
    if (!extra) { fclose(fp); unlink(tmp); free(row); printf("DNG oom extra\n"); return -1; }
    for (int i = 0; i < n; i++)
        if (e[i].plen > 4) memcpy(extra + (e[i].off - data_off), e[i].payload, e[i].plen);
    fwrite(extra, 1, extra_len, fp);
    uint32_t written = data_off + extra_len;
    while (written < pixel_off) { fputc(0, fp); written++; }

    for (int y = 0; y < h; y++) {
        dng_unpack_row(raw + (size_t)y * stride, w, row);
        fwrite(row, 2, (size_t)w, fp);   // aarch64 小端, 与 TIFF II 一致
    }

    // SubIFD: 直接嵌入相机 JPEG 作为预览图, 提升 ACR/相册兼容性
    if (pv) {
        const int m = 10;
        uint32_t bits_off = ifd1_off + 2 + 12 * (uint32_t)m + 4;
        uint32_t jpeg_off = bits_off + 6;
        written += (uint32_t)w * (uint32_t)h * 2u;
        uint16_t tags[10] = { 254, 256, 257, 258, 259, 262, 277, 284, 513, 514 };
        uint16_t types[10] = { 4, 4, 4, 3, 3, 3, 3, 3, 4, 4 };
        uint32_t counts[10] = { 1, 1, 1, 3, 1, 1, 1, 1, 1, 1 };
        uint32_t vals[10] = { 1, (uint32_t)pv_w, (uint32_t)pv_h, bits_off, 7, 6, 3, 1, jpeg_off, (uint32_t)pv_len };
        while (written < ifd1_off) { fputc(0, fp); written++; }
        uint8_t c2[2], b12[12], z4[4] = { 0, 0, 0, 0 }, bits[6] = { 8, 0, 8, 0, 8, 0 };
        le16(c2, (unsigned)m);
        fwrite(c2, 1, 2, fp);
        for (int i = 0; i < m; i++) {
            le16(b12, tags[i]); le16(b12 + 2, types[i]);
            le32(b12 + 4, counts[i]); le32(b12 + 8, vals[i]);
            fwrite(b12, 1, 12, fp);
        }
        fwrite(z4, 1, 4, fp);
        fwrite(bits, 1, 6, fp);
        fwrite(pv, 1, pv_len, fp);
    }

    int ok = (fflush(fp) == 0);
    if (fsync(fileno(fp)) != 0) ok = 0;
    if (fclose(fp) != 0) ok = 0;
    free(extra);
    free(row);
    if (!ok) {
        perror("DNG write");
        unlink(tmp);
        free(pv);
        return -1;
    }
    if (rename(tmp, path) != 0) {
        perror("DNG rename");
        unlink(tmp);
        free(pv);
        return -1;
    }
    uint32_t total = pixel_off + (uint32_t)w * (uint32_t)h * 2u;
    if (pv) total = ifd1_off + 2 + 12 * 10 + 4 + 6 + (uint32_t)pv_len;
    printf("DNG ok %s %dx%d bytes=%u preview=%d\n", path, w, h, total, pv ? 1 : 0);
    free(pv);
    return 0;
}

// 离线自检: camera.new --rawdng in.raw [out.dng], 不需要屏幕/相机
static int rawdng_cli(const char *in_path, const char *out_path, const char *preview_path) {
    FILE *f = fopen(in_path, "rb");
    if (!f) { perror("rawdng open"); return 1; }
    if (fseek(f, 0, SEEK_END) != 0) { fclose(f); return 1; }
    long n = ftell(f);
    if (n <= 0) { fclose(f); printf("rawdng: empty\n"); return 1; }
    rewind(f);
    uint8_t *buf = (uint8_t *)malloc((size_t)n);
    if (!buf) { fclose(f); printf("rawdng: oom\n"); return 1; }
    size_t rd = fread(buf, 1, (size_t)n, f);
    fclose(f);
    if (rd != (size_t)n || n % RAW_H != 0) {
        free(buf);
        printf("rawdng: bad size %zu/%ld (h=%d)\n", rd, n, RAW_H);
        return 1;
    }
    int stride = (int)(n / RAW_H);
    {
        int prt = packing_roundtrip();
        double l1 = 0.0, l2 = 0.0;
        int pok = 0;
        packing_stats(buf, RAW_W, RAW_H, stride, (size_t)n, &l1, &l2, &pok);
        printf("rawdng pack rt=%d lag1=%.3f lag2=%.3f ok=%d\n", prt, l1, l2, pok);
    }
    char out[320];
    if (out_path && out_path[0]) snprintf(out, sizeof(out), "%s", out_path);
    else ext_path(in_path, ".dng", out, sizeof(out));
    struct timespec ts;
    clock_gettime(CLOCK_REALTIME, &ts);
    struct SensorState st = { 0, 0, 0, 0 };
    int r = dng_write(out, buf, (size_t)n, RAW_W, RAW_H, stride,
                      DNG_BLACK, DNG_WHITE, &st, &ts, preview_path, NULL);
    free(buf);
    return r == 0 ? 0 : 1;
}

static int raw_capture_one(const char *jpg_path, const struct SensorState *st) {
    int fd = -1;
    int nbuf = 0;
    int streaming = 0;
    void *bufs[2] = { NULL, NULL };
    size_t lens[2] = { 0, 0 };
    uint8_t *copy = NULL;
    size_t copy_len = 0;
    size_t bytesused = 0;
    int w = 0, h = 0, stride = 0;
    size_t sizeimage = 0;
    enum v4l2_buf_type bt = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    int frames = 0;
    double deadline = 0;
    char raw_path[320], json_path[320], tmp_path[336];
    struct timespec cap_ts;
    memset(&cap_ts, 0, sizeof(cap_ts));

    ext_path(jpg_path, ".raw", raw_path, sizeof(raw_path));
    ext_path(jpg_path, ".json", json_path, sizeof(json_path));

    fd = open(RAW_DEV, O_RDWR | O_NONBLOCK);
    if (fd < 0) { perror("RAW open " RAW_DEV); return -1; }

    struct v4l2_format f;
    int fmt_ok = 0;
    for (int attempt = 0; attempt < 4; attempt++) {
        memset(&f, 0, sizeof(f));
        f.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        f.fmt.pix_mp.width = RAW_W;
        f.fmt.pix_mp.height = RAW_H;
        f.fmt.pix_mp.pixelformat = V4L2_PIX_FMT_BA10;
        f.fmt.pix_mp.field = V4L2_FIELD_NONE;
        f.fmt.pix_mp.num_planes = 1;
        if (xioctl(fd, VIDIOC_S_FMT, &f) == 0) { fmt_ok = 1; break; }
        if (errno != EBUSY) { perror("RAW S_FMT"); break; }
        printf("RAW S_FMT busy, retry %d\n", attempt + 1);
        usleep(250000);
    }
    if (!fmt_ok) goto out;

    w = f.fmt.pix_mp.width;
    h = f.fmt.pix_mp.height;
    stride = f.fmt.pix_mp.plane_fmt[0].bytesperline;
    sizeimage = f.fmt.pix_mp.plane_fmt[0].sizeimage;
    printf("RAW fmt %dx%d stride=%d size=%zu fourcc=%c%c%c%c\n", w, h, stride, sizeimage,
           f.fmt.pix_mp.pixelformat & 0xff, (f.fmt.pix_mp.pixelformat >> 8) & 0xff,
           (f.fmt.pix_mp.pixelformat >> 16) & 0xff, (f.fmt.pix_mp.pixelformat >> 24) & 0xff);
    if (w != RAW_W || h != RAW_H || stride <= 0 || f.fmt.pix_mp.pixelformat != V4L2_PIX_FMT_BA10) {
        printf("RAW unexpected format, abort\n");
        goto out;
    }
    if (sizeimage < (size_t)stride * h) sizeimage = (size_t)stride * h;

    struct statvfs vfs;
    if (statvfs("/userdisk", &vfs) == 0) {
        double free_mb = (double)vfs.f_bavail * vfs.f_frsize / 1048576.0;
        double need_mb = ((double)sizeimage + (double)w * h * 2) / 1048576.0 + 8.0;
        const char *envmb = getenv("RAW_MIN_FREE_MB");
        if (envmb) need_mb = atof(envmb);
        printf("RAW free=%.1fMB need=%.1fMB\n", free_mb, need_mb);
        if (free_mb < need_mb) { printf("RAW skipped: low space\n"); goto out; }
    }

    struct v4l2_requestbuffers rb;
    memset(&rb, 0, sizeof(rb));
    rb.count = 2;
    rb.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    rb.memory = V4L2_MEMORY_MMAP;
    if (xioctl(fd, VIDIOC_REQBUFS, &rb) < 0) { perror("RAW REQBUFS"); goto out; }
    if (rb.count < 1 || rb.count > 2) { printf("RAW REQBUFS count=%u\n", rb.count); goto out; }
    nbuf = (int)rb.count;
    for (int i = 0; i < nbuf; i++) {
        struct v4l2_plane planes[1];
        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        memset(planes, 0, sizeof(planes));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        b.memory = V4L2_MEMORY_MMAP;
        b.index = i;
        b.length = 1;
        b.m.planes = planes;
        if (xioctl(fd, VIDIOC_QUERYBUF, &b) < 0) { perror("RAW QUERYBUF"); goto out; }
        lens[i] = planes[0].length;
        bufs[i] = mmap(NULL, planes[0].length, PROT_READ | PROT_WRITE,
                       MAP_SHARED, fd, planes[0].m.mem_offset);
        if (bufs[i] == MAP_FAILED) { bufs[i] = NULL; perror("RAW mmap"); goto out; }
        if (xioctl(fd, VIDIOC_QBUF, &b) < 0) { perror("RAW QBUF"); goto out; }
    }

    bt = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    if (xioctl(fd, VIDIOC_STREAMON, &bt) < 0) { perror("RAW STREAMON"); goto out; }
    streaming = 1;

    // 丢弃前 4 帧(模式切换尚未稳定), 取第 5 帧
    frames = 0;
    deadline = now_ms() + 8000.0;
    while (now_ms() < deadline && frames < 5) {
        struct pollfd p;
        p.fd = fd;
        p.events = POLLIN;
        p.revents = 0;
        if (poll(&p, 1, 2000) <= 0) { printf("RAW poll timeout frames=%d\n", frames); continue; }
        struct v4l2_plane planes[1];
        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        memset(planes, 0, sizeof(planes));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        b.memory = V4L2_MEMORY_MMAP;
        b.length = 1;
        b.m.planes = planes;
        if (xioctl(fd, VIDIOC_DQBUF, &b) < 0) {
            if (errno == EAGAIN) continue;
            perror("RAW DQBUF");
            break;
        }
        if (b.index >= (unsigned)nbuf) continue;
        frames++;
        printf("RAW frame %d idx=%u len=%u used=%u\n", frames, b.index,
               planes[0].length, planes[0].bytesused);
        if (frames < 5) {
            if (xioctl(fd, VIDIOC_QBUF, &b) < 0) { perror("RAW requeue"); break; }
            continue;
        }
        bytesused = planes[0].bytesused;
        if (bytesused == 0 || bytesused > lens[b.index]) bytesused = lens[b.index];
        copy_len = bytesused;
        copy = (uint8_t *)malloc(copy_len);
        if (!copy) { printf("RAW oom\n"); break; }
        memcpy(copy, bufs[b.index], copy_len);
        clock_gettime(CLOCK_REALTIME, &cap_ts);
    }

out:
    if (streaming) {
        enum v4l2_buf_type t = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        xioctl(fd, VIDIOC_STREAMOFF, &t);
    }
    for (int i = 0; i < nbuf; i++)
        if (bufs[i]) munmap(bufs[i], lens[i]);
    if (nbuf) {
        struct v4l2_requestbuffers rb0;
        memset(&rb0, 0, sizeof(rb0));
        rb0.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        rb0.memory = V4L2_MEMORY_MMAP;
        rb0.count = 0;
        xioctl(fd, VIDIOC_REQBUFS, &rb0);
    }
    if (fd >= 0) close(fd);

    if (!copy) {
        printf("RAW no frame\n");
        return -1;
    }

    int pack_rt = packing_roundtrip();
    double lag1 = 0.0, lag2 = 0.0;
    int pack_ok = 0;
    packing_stats(copy, w, h, stride, copy_len, &lag1, &lag2, &pack_ok);
    printf("RAW pack rt=%d lag1=%.3f lag2=%.3f ok=%d\n", pack_rt, lag1, lag2, pack_ok);

    snprintf(tmp_path, sizeof(tmp_path), "%s.tmp", raw_path);
    FILE *fp = fopen(tmp_path, "wb");
    if (!fp) { perror("RAW fopen"); free(copy); return -1; }
    size_t wr = fwrite(copy, 1, copy_len, fp);
    int flush_ok = (fflush(fp) == 0 && fsync(fileno(fp)) == 0);
    if (fclose(fp) != 0) flush_ok = 0;
    if (wr != copy_len || !flush_ok) {
        printf("RAW write failed %zu/%zu\n", wr, copy_len);
        unlink(tmp_path);
        free(copy);
        return -1;
    }
    if (rename(tmp_path, raw_path) != 0) {
        perror("RAW rename");
        unlink(tmp_path);
        free(copy);
        return -1;
    }
    printf("RAW saved %s %zu bytes\n", raw_path, copy_len);

    // 设备端自动封装 DNG (未标定临时矩阵), 失败不影响已落盘的 RAW
    char dng_path[320], dng_base[64] = "";
    ext_path(jpg_path, ".dng", dng_path, sizeof(dng_path));
    double td = now_ms();
    int dng_ok = dng_write(dng_path, copy, copy_len, w, h, stride,
                           DNG_BLACK, DNG_WHITE, st, &cap_ts, jpg_path, NULL);
    const char *db = strrchr(dng_path, '/');
    if (dng_ok == 0 && db) snprintf(dng_base, sizeof(dng_base), "%s", db + 1);
    printf("RAW dng=%d %.0fms\n", dng_ok, now_ms() - td);
    free(copy);

    if (write_raw_json(json_path, jpg_path, dng_base, w, h, stride, copy_len, bytesused,
                       st, &cap_ts, pack_rt, lag1, lag2, pack_ok) != 0)
        return -1;
    printf("RAW json %s\n", json_path);
    return 0;
}

// ---------------- 预览健康检查 / 恢复 ----------------
// 采样 ms 毫秒内的出帧数, 返回 fps
static double measure_preview_fps(int ms) {
    double t0 = now_ms();
    int n = 0;
    while (now_ms() - t0 < ms) {
        int idx = cam_wait(120);
        if (idx >= 0) { cam_requeue(idx); n++; }
    }
    double dt = now_ms() - t0;
    return dt > 1.0 ? n * 1000.0 / dt : 0.0;
}

// 低帧率时落盘现场: 内存/CMA/调频 + dmesg 尾部
static void preview_diag_dump(const char *tag, double fps) {
    FILE *f = fopen("/userdisk/cam/preview_slow.log", "a");
    if (!f) return;
    time_t sec = time(NULL);
    struct tm tmv;
    localtime_r(&sec, &tmv);
    char tb[32];
    strftime(tb, sizeof(tb), "%F %T", &tmv);
    fprintf(f, "--- %s %s fps=%.1f ---\n", tb, tag, fps);
    FILE *m = fopen("/proc/meminfo", "r");
    if (m) {
        char l[256];
        while (fgets(l, sizeof(l), m)) {
            if (!strncmp(l, "MemAvailable", 12) || !strncmp(l, "Cma", 3))
                fputs(l, f);
        }
        fclose(m);
    }
    const char *paths[] = {
        "/sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq",
        "/sys/devices/system/cpu/cpufreq/policy0/scaling_governor",
    };
    const char *names[] = { "cur_freq", "governor" };
    for (int i = 0; i < 2; i++) {
        FILE *p = fopen(paths[i], "r");
        if (!p) continue;
        char l[128] = {0};
        if (fgets(l, sizeof(l), p)) fprintf(f, "%s=%s", names[i], l);
        fclose(p);
    }
    FILE *d = popen("dmesg | tail -15", "r");
    if (d) {
        char l[512];
        while (fgets(l, sizeof(l), d)) fputs(l, f);
        pclose(d);
    }
    fclose(f);
}

// 先重开 ISP; 仍低于 10fps 则返回 -1, 由上层提示重启
static int preview_recover(const char *tag, double fps_before) {
    preview_diag_dump(tag, fps_before);
    printf("PREVIEW recover begin tag=%s fps=%.1f\n", tag, fps_before);
    cam_close();
    usleep(200000);
    if (cam_open() < 0 || cam_config(640, 480, 4) < 0) {
        printf("PREVIEW recover reopen failed\n");
        preview_diag_dump("reopen_failed", 0.0);
        return -1;
    }
    build_preview_maps();
    usleep(300000);
    double fps = measure_preview_fps(800);
    printf("PREVIEW recover end fps=%.1f\n", fps);
    preview_diag_dump("recover", fps);
    return fps >= 10.0 ? 0 : -1;
}

static int restore_preview(void) {
    if (cam_config(640, 480, 4) < 0) {
        printf("PHOTO rollback failed\n");
        g_run = 0;
        return -1;
    }
    build_preview_maps();
    return 0;
}

// ---------------- 拍照 ----------------
// 拍照后测量 1.2 秒预览帧率, 用于发现低频/卡死状态
static double preview_health(int ms) {
    double t0 = now_ms();
    int n = 0;
    if (cam.fd < 0) { printf("HEALTH skip cam closed\n"); return -1.0; }
    while (now_ms() - t0 < ms) {
        int idx = cam_wait(300);
        if (idx >= 0) { n++; cam_requeue(idx); }
    }
    double sec = (now_ms() - t0) / 1000.0;
    double fps = sec > 0.0 ? (double)n / sec : 0.0;
    printf("HEALTH fps=%.1f frames=%d\n", fps, n);
    return fps;
}
static int capture_photo(void) {
    printf("PHOTO begin\n");
    ui_toast("加载中", 0);
    autofocus();
    ui_toast("保存中", 0);

    uint8_t *frame = NULL;
    int cw = 0, ch = 0, cst = 0;
    int got = 0;

    if (cam_config(PHOTO_W, PHOTO_H, 2) == 0) {
        if (g_focus_last >= 0) vcm_set(g_focus_last);
        cw = cam.w; ch = cam.h; cst = cam.stride;
        size_t need = cam_frame_len(-1);
        frame = (uint8_t *)malloc(need);
        if (frame) {
            for (int i = 0; i < 6; i++) {
                int idx = cam_wait(2500);
                if (idx < 0) { printf("PHOTO wait timeout i=%d\n", i); break; }
                if (i >= 3) { size_t fl = cam_frame_len(idx); memcpy(frame, cam.buf[idx], fl); got = 1; cam_requeue(idx); break; }
                cam_requeue(idx);
            }
        }
    }
    printf("PHOTO 5MP got=%d %dx%d\n", got, cw, ch);

    if (!got) {
        if (frame) { free(frame); frame = NULL; }
        if (cam_config(960, 720, 2) == 0) {
            if (g_focus_last >= 0) vcm_set(g_focus_last);
            cw = cam.w; ch = cam.h; cst = cam.stride;
            size_t need = cam_frame_len(-1);
            frame = (uint8_t *)malloc(need);
            if (frame) {
                for (int i = 0; i < 6; i++) {
                    int idx = cam_wait(2000);
                    if (idx < 0) break;
                    if (i >= 2) { size_t fl = cam_frame_len(idx); memcpy(frame, cam.buf[idx], fl); got = 1; cam_requeue(idx); break; }
                    cam_requeue(idx);
                }
            }
        }
    }

    if (!got || !frame) {
        free(frame);
        restore_preview();
        printf("PHOTO no frame\n");
        ui_toast("保存失败", 2);
        return -1;
    }

    uint8_t *rgb = (uint8_t *)malloc((size_t)cw * ch * 3);
    if (!rgb) {
        free(frame);
        restore_preview();
        printf("PHOTO oom\n");
        ui_toast("保存失败", 2);
        return -1;
    }
    int ow = 0, oh = 0;
    nv12_to_rgb_rot(frame, cw, ch, cst, rgb, &ow, &oh);
    free(frame);

    mkdir("/userdisk/photos", 0755);
    char path[256];
    media_path(path, sizeof(path), "/userdisk/photos", "IMG", "jpg");
    double t0 = now_ms();
    int ok = stbi_write_jpg(path, ow, oh, 3, rgb, 92);
    printf("PHOTO %s %dx%d write=%d %.0fms\n", path, ow, oh, ok, now_ms() - t0);
    free(rgb);

    if (!ok) {
        restore_preview();
        ui_toast("保存失败", 2);
        return -1;
    }

    // JPEG 已落盘: 记录拍摄参数, 关闭 ISP 后顺序抓 RAW(与 JPEG 不同帧), 再恢复预览
    struct SensorState st;
    sensor_read_state(&st);
    printf("PHOTO sensor exp=%d again=%d dgain=%d focus=%d\n",
           st.exposure, st.again, st.dgain, st.focus);
    cam_close();
    double t1 = now_ms();
    int raw_ok = raw_capture_one(path, &st);
    printf("PHOTO raw=%d %.0fms\n", raw_ok, now_ms() - t1);
    if (cam_open() < 0 || cam_config(640, 480, 4) < 0) {
        fprintf(stderr, "PHOTO preview restore failed\n");
        g_run = 0;
    } else {
        build_preview_maps();
        double fps = measure_preview_fps(600);
        if (fps < 10.0) {
            printf("PHOTO preview slow %.1f fps\n", fps);
            if (preview_recover("photo", fps) != 0)
                printf("PHOTO preview unrecovered, restart needed\n");
        }
    }

    ui_flash();
    ui_toast("已保存", 2);
    return 0;
}

// ---------------- 相册 ----------------
static void blit_media_rgb(const uint8_t *rgb) {
    for (int y = 0; y < MEDIA_H; y++) {
        uint32_t *orow = canvas + (size_t)y * CW;
        const uint8_t *s = rgb + (size_t)y * MEDIA_W * 3;
        for (int x = 0; x < MEDIA_W; x++) {
            orow[x] = ((uint32_t)s[0] << 16) | ((uint32_t)s[1] << 8) | s[2];
            s += 3;
        }
    }
}

static int media_cmp(const void *a, const void *b) {
    const struct MediaItem *x = (const struct MediaItem *)a;
    const struct MediaItem *y = (const struct MediaItem *)b;
    // 时间正序(旧->新): 使"上一张"=更早/"下一张"=更新, 与用户直觉一致
    if (x->mt != y->mt) return x->mt < y->mt ? -1 : 1;
    return strcmp(x->path, y->path);
}

static void scan_dir(const char *dir, int type) {
    DIR *d = opendir(dir);
    if (!d) return;
    struct dirent *e;
    while ((e = readdir(d)) != NULL && g_media_n < MAX_SCAN) {
        if (e->d_name[0] == '.') continue;
        const char *dot = strrchr(e->d_name, '.');
        if (!dot) continue;
        if (type == MT_PHOTO && strcmp(dot, ".jpg") != 0) continue;
        if (type == MT_VIDEO && strcmp(dot, ".mp4") != 0) continue;
        struct MediaItem *it = &g_media[g_media_n];
        snprintf(it->path, sizeof(it->path), "%s/%s", dir, e->d_name);
        it->type = type;
        struct stat sb;
        if (stat(it->path, &sb) != 0 || sb.st_size <= 0) continue;
        it->mt = sb.st_mtime;
        g_media_n++;
    }
    closedir(d);
}

static void scan_media(void) {
    g_media_n = 0;
    scan_dir("/userdisk/photos", MT_PHOTO);
    scan_dir("/userdisk/videos", MT_VIDEO);
    if (g_media_n > 1)
        qsort(g_media, g_media_n, sizeof(g_media[0]), media_cmp);
    if (g_media_n > MAX_MEDIA) g_media_n = MAX_MEDIA;
}

// 相册删照片: 连同同名 dng/raw/json 一起删, 避免留下孤儿文件
static int delete_photo_group(const char *jpg_path) {
    int n = 0;
    if (unlink(jpg_path) == 0) { n++; printf("delete %s\n", jpg_path); }
    static const char *exts[] = { ".dng", ".raw", ".json" };
    char p[320];
    for (size_t i = 0; i < sizeof(exts) / sizeof(exts[0]); i++) {
        ext_path(jpg_path, exts[i], p, sizeof(p));
        if (unlink(p) == 0) { n++; printf("delete %s\n", p); }
    }
    return n;
}

// 心跳: 相册模式(g_mode==1)原先不写心跳, camera.sh 看门狗 8 秒判卡死并 kill -9
// 导致连续翻页/删除时被踢出. 这里统一节流写心跳, 供主循环与耗时路径调用.
static double g_hb_last = -1e9;
static void hb_touch(void) {
    double t = now_ms();
    if (t - g_hb_last < 900.0) return;
    g_hb_last = t;
    int hbf = open("/userdisk/cam/camera.hb", O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (hbf < 0) return;
    char hb[24];
    int hn = snprintf(hb, sizeof(hb), "%ld\n", (long)time(NULL));
    if (hn > 0) { ssize_t _w = write(hbf, hb, (size_t)hn); (void)_w; }
    close(hbf);
}

static int decode_photo(const char *path) {
    int p[2];
    if (pipe(p) < 0) return -1;
    pid_t pid = fork();
    if (pid < 0) { close(p[0]); close(p[1]); return -1; }
    if (pid == 0) {
        close(p[0]);
        dup2(p[1], 1);
        close(p[1]);
        execl("/usr/bin/ffmpeg", "ffmpeg", "-v", "error", "-i", path,
              "-vf", "scale=640:480:force_original_aspect_ratio=decrease,pad=640:480:(ow-iw)/2:(oh-ih)/2",
              "-frames:v", "1", "-pix_fmt", "rgb24", "-f", "rawvideo", "-", (char *)NULL);
        _exit(127);
    }
    close(p[1]);
    fcntl(p[0], F_SETFL, O_NONBLOCK);
    size_t need = (size_t)MEDIA_W * MEDIA_H * 3, got = 0;
    memset(g_rgb, 0, need);
    double deadline = now_ms() + 5000.0;
    while (got < need && now_ms() < deadline) {
        hb_touch();
        ssize_t n = read(p[0], g_rgb + got, need - got);
        if (n > 0) { got += (size_t)n; continue; }
        if (n < 0 && (errno == EINTR || errno == EAGAIN)) { usleep(10000); continue; }
        break;
    }
    close(p[0]);
    if (got < need) kill(pid, SIGKILL);
    int st = 0;
    wait_with_timeout(pid, 2000, &st);
    printf("photo decode %s got=%zu/%zu\n", path, got, need);
    return got == need ? 0 : -1;
}

static void video_kill(void) {
    if (g_vpid > 0) {
        kill(g_vpid, SIGKILL);
        waitpid(g_vpid, NULL, 0);
        g_vpid = -1;
    }
    if (g_vfd >= 0) {
        close(g_vfd);
        g_vfd = -1;
    }
    g_vfill = 0;
    g_vplaying = 0;
}

static void video_start(const char *path) {
    video_kill();
    int p[2];
    if (pipe(p) < 0) return;
    pid_t pid = fork();
    if (pid < 0) { close(p[0]); close(p[1]); return; }
    if (pid == 0) {
        dup2(p[1], 1);
        close(p[0]);
        close(p[1]);
        execl("/usr/bin/ffmpeg", "ffmpeg", "-v", "error", "-re", "-i", path, "-an",
              "-vf", "scale=640:480:force_original_aspect_ratio=decrease,pad=640:480:(ow-iw)/2:(oh-ih)/2",
              "-pix_fmt", "rgb24", "-f", "rawvideo", "-", (char *)NULL);
        _exit(127);
    }
    close(p[1]);
    fcntl(p[0], F_SETFL, O_NONBLOCK);
    g_vfd = p[0];
    g_vpid = pid;
    g_vfill = 0;
    g_vframes = 0;
    g_vplaying = 1;
    g_vstart_ms = now_ms();
    printf("video play %s\n", path);
}

static void video_tick(void) {
    if (g_vfd < 0 || !g_vplaying) return;
    size_t need = (size_t)MEDIA_W * MEDIA_H * 3;
    for (;;) {
        ssize_t n = read(g_vfd, g_vbuf + g_vfill, need - g_vfill);
        if (n > 0) {
            g_vfill += (size_t)n;
            if (g_vfill == need) {
                blit_media_rgb(g_vbuf);
                g_vfill = 0;
                g_vframes++;
                present();
                return;
            }
            continue;
        }
        if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) return;
        // EOF -> 循环播放; 一帧都没解出来则报错
        if (g_vframes == 0) {
            video_kill();
            snprintf(g_toast, sizeof(g_toast), "读取失败");
            g_toast_until = now_ms() + 2000;
            ui_panel_draw();
            present();
        } else if (g_vframes < 2 || now_ms() - g_vstart_ms < 500.0) {
            // 单帧或启动过快: 不再重启 ffmpeg, 避免高频 fork/exec
            video_kill();
            snprintf(g_toast, sizeof(g_toast), "视频帧不足");
            g_toast_until = now_ms() + 2000;
            ui_panel_draw();
            present();
        } else {
            video_start(g_media[g_media_i].path);
        }
        return;
    }
}

static void gal_load(int i) {
    if (g_media_n == 0) {
        cfill(0, 0, MEDIA_W, MEDIA_H, 0x000000);
        ui_panel_draw();
        present();
        return;
    }
    if (i < 0) i = g_media_n - 1;
    if (i >= g_media_n) i = 0;
    g_media_i = i;
    video_kill();
    struct MediaItem *it = &g_media[i];
    if (it->type == MT_PHOTO) {
        ui_toast("加载中", 0);
        if (decode_photo(it->path) < 0) {
            // 解码失败时清空媒体区，避免残留上一张图或半截画面
            memset(g_rgb, 0, (size_t)MEDIA_W * MEDIA_H * 3);
            cfill(0, 0, MEDIA_W, MEDIA_H, 0x000000);
            snprintf(g_toast, sizeof(g_toast), "读取失败");
            g_toast_until = now_ms() + 2000;
        } else {
            g_toast[0] = 0;
            g_toast_until = 0;
        }
        blit_media_rgb(g_rgb);
    } else {
        g_toast[0] = 0;
        g_toast_until = 0;
        cfill(0, 0, MEDIA_W, MEDIA_H, 0x000000);
        video_start(it->path);
    }
    ui_panel_draw();
    present();
}

static void gal_enter(void) {
    if (g_rec) return;
    if (g_mode == 1) return;
    if (cam.fd >= 0) cam_close();
    g_mode = 1;
    scan_media();
    g_media_i = g_media_n > 0 ? g_media_n - 1 : 0;   // 从最新一张开始
    video_kill();
    memset(g_rgb, 0, (size_t)MEDIA_W * MEDIA_H * 3);
    gal_load(g_media_i);
}

static int cam_reopen(void) {
    if (cam.fd < 0) {
        if (cam_open() < 0) return -1;
    }
    if (cam_config(640, 480, 4) < 0) return -1;
    build_preview_maps();
    for (int i = 0; i < 4; i++) {
        int idx = cam_wait(300);
        if (idx >= 0) cam_requeue(idx);
    }
    return 0;
}

static void gal_leave(void) {
    video_kill();
    g_mode = 0;
    g_toast[0] = 0;
    g_toast_until = 0;
    ui_toast("加载中", 0);
    if (cam_reopen() < 0) printf("cam reopen failed\n");
    g_toast[0] = 0;
    g_toast_until = 0;
    ui_panel_draw();
    present();
}

// ---------------- touch / keys ----------------
static int tfd = -1;
static int pwrfd = -1;
static int homefd = -1;
static int t_x = 0, t_y = 0;
static bool t_down = false;
static int t_xmin = 0, t_xmax = 479, t_ymin = 0, t_ymax = 959;
static int t_swap = 0;
static char t_name[64] = "";

#define TBIT(bit, arr) ((((const unsigned char *)(arr))[(bit) / 8] >> ((bit) % 8)) & 1)

static int touch_open(void) {
    unsigned long absbits[16], keybits[128];
    int best = -1, best_score = 0, pwr = -1, home = -1;
    for (int i = 0; i < 32; i++) {
        char path[32];
        snprintf(path, sizeof(path), "/dev/input/event%d", i);
        int fd = open(path, O_RDONLY | O_NONBLOCK);
        if (fd < 0) continue;
        char name[64];
        name[0] = 0;
        ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name);
        memset(absbits, 0, sizeof(absbits));
        memset(keybits, 0, sizeof(keybits));
        ioctl(fd, EVIOCGBIT(EV_ABS, sizeof(absbits)), absbits);
        ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(keybits)), keybits);
        int has_mt = TBIT(ABS_MT_POSITION_X, absbits) && TBIT(ABS_MT_POSITION_Y, absbits);
        int has_st = TBIT(BTN_TOUCH, keybits) && TBIT(ABS_X, absbits);
        if (has_mt || has_st) {
            int score = (has_mt ? 4 : 2) + ((strstr(name, "hyn") || strstr(name, "ts")) ? 4 : 0);
            if (score > best_score) {
                if (best >= 0) close(best);
                best = fd;
                best_score = score;
                snprintf(t_name, sizeof(t_name), "%s", name);
            } else {
                close(fd);
            }
            continue;
        }
        if (TBIT(KEY_POWER, keybits) && pwr < 0) { pwr = fd; continue; }
        if (TBIT(KEY_HOME, keybits) && home < 0) { home = fd; continue; }
        close(fd);
    }
    tfd = best;
    pwrfd = pwr;
    homefd = home;

    t_xmin = 0; t_xmax = 479; t_ymin = 0; t_ymax = 959;
    if (tfd >= 0) {
        struct input_absinfo ai;
        int hx = 0, hy = 0;
        if (ioctl(tfd, EVIOCGABS(ABS_MT_POSITION_X), &ai) == 0) { t_xmin = ai.minimum; t_xmax = ai.maximum; hx = 1; }
        if (ioctl(tfd, EVIOCGABS(ABS_MT_POSITION_Y), &ai) == 0) { t_ymin = ai.minimum; t_ymax = ai.maximum; hy = 1; }
        if (!hx && ioctl(tfd, EVIOCGABS(ABS_X), &ai) == 0) { t_xmin = ai.minimum; t_xmax = ai.maximum; hx = 1; }
        if (!hy && ioctl(tfd, EVIOCGABS(ABS_Y), &ai) == 0) { t_ymin = ai.minimum; t_ymax = ai.maximum; hy = 1; }
    }
    int xr = t_xmax - t_xmin, yr = t_ymax - t_ymin;
    t_swap = (xr > 0 && yr > 0 && xr > yr * 2) ? 1 : 0;
    printf("input touch=%d(%s) pwr=%d home=%d x=%d..%d y=%d..%d swap=%d\n",
           tfd, t_name, pwrfd, homefd, t_xmin, t_xmax, t_ymin, t_ymax, t_swap);
    return 0;
}

static int scale_axis(int v, int vmin, int vmax, int outmax) {
    if (vmax <= vmin) return v;
    int r = (v - vmin) * outmax / (vmax - vmin);
    if (r < 0) r = 0;
    if (r > outmax) r = outmax;
    return r;
}

static int key_power_exit(int fd) {
    if (fd < 0) return 0;
    struct input_event ev;
    bool hit = false;
    while (read(fd, &ev, sizeof(ev)) == sizeof(ev)) {
        if (ev.type == EV_KEY && ev.value == 1 && ev.code == KEY_POWER) {
            printf("KEY exit code=%d\n", ev.code);
            hit = true;
        }
    }
    return hit;
}

// 主页键: 单击拍照(相册内返回), 双击录像开始/停止
static double g_home_last = -1e9;
static double g_home_pending = -1e9;

static void home_single_action(void) {
    if (g_mode == 0) {
        if (!g_rec) capture_photo();
    } else {
        gal_leave();
    }
}

static void home_double_action(void) {
    if (g_mode == 0) {
        if (g_rec) rec_stop(); else rec_start();
        ui_panel_draw();
        present();
    }
}

static void home_key_event(void) {
    if (homefd < 0) return;
    struct input_event ev;
    while (read(homefd, &ev, sizeof(ev)) == sizeof(ev)) {
        if (ev.type == EV_KEY && ev.code == KEY_HOME && ev.value == 1) {
            double t = now_ms();
            if (t - g_home_last < 450) {
                g_home_pending = -1e9;
                g_home_last = -1e9;
                printf("HOME double\n");
                home_double_action();
            } else {
                g_home_last = t;
                g_home_pending = t;
            }
        }
    }
}

static int ui_hit(int lx, int ly) {
    if (lx < PB_X || lx >= PB_X + PB_W) return -1;
    if (ly < PB_Y0) return -1;
    int i = (ly - PB_Y0) / PB_DY;
    int oy = (ly - PB_Y0) % PB_DY;
    if (i > 5 || oy >= PB_H) return -1;
    return i;
}

static void save_conf(void) {
    FILE *f = fopen("/userdisk/cam/ui.conf", "w");
    if (f) { fprintf(f, "%d %d\n", g_rot, g_img_rot); fclose(f); }
    printf("conf rot=%d imgrot=%d\n", g_rot, g_img_rot);
}

static double g_del_until = 0;
static int g_del_idx = -1;

static void handle_tap(int px, int py) {
    int lx, ly;
    if (g_rot == 90) { lx = py; ly = 479 - px; }
    else { lx = 959 - py; ly = px; }
    if (lx < 0) lx = 0;
    if (lx > CW - 1) lx = CW - 1;

    int b = ui_hit(lx, ly);
    printf("TAP panel=%d,%d logical=%d,%d btn=%d mode=%d\n", px, py, lx, ly, b, g_mode);
    if (b < 0) return;

    if (g_mode == 0) {
        if (b == 0 && !g_rec) {
            capture_photo();
        } else if (b == 1) {
            if (g_rec) rec_stop(); else rec_start();
            ui_panel_draw();
            present();
        } else if (b == 2 && !g_rec) {
            gal_enter();
        } else if (b == 3 && !g_rec) {
            g_img_rot = (g_img_rot + 90) % 360;
            save_conf();
            build_preview_maps();
            printf("imgrot -> %d\n", g_img_rot);
            ui_toast("画面", 1.2);
        } else if (b == 4 && !g_rec) {
            // 只翻转界面方向, 画面同步反向补偿, 保持画面朝向不变
            g_rot = (g_rot == 90) ? 270 : 90;
            g_img_rot = (g_img_rot + 180) % 360;
            save_conf();
            build_preview_maps();
            printf("rotate -> %d imgrot -> %d\n", g_rot, g_img_rot);
            present();
        } else if (b == 5) {
            g_run = 0;
        }
    } else {
        if (b == 0) {
            gal_leave();
        } else if (b == 1) {
            gal_load(g_media_i - 1);
        } else if (b == 2) {
            gal_load(g_media_i + 1);
        } else if (b == 3) {
            if (g_media_n && g_media[g_media_i].type == MT_VIDEO) {
                g_vplaying = !g_vplaying;
                if (g_vplaying && g_vfd < 0) video_start(g_media[g_media_i].path);
                ui_panel_draw();
                present();
            }
        } else if (b == 4) {
            if (!g_media_n) return;
            double t = now_ms();
            if (g_del_idx == g_media_i && t < g_del_until) {
                video_kill();
                int dn;
                if (g_media[g_media_i].type == MT_PHOTO) {
                    dn = delete_photo_group(g_media[g_media_i].path);
                } else {
                    printf("delete %s\n", g_media[g_media_i].path);
                    dn = unlink(g_media[g_media_i].path) == 0 ? 1 : 0;
                }
                if (dn > 0) {
                    ui_toast("已删除整组", 1.2);
                    scan_media();
                    if (g_media_n == 0) {
                        g_media_i = 0;
                        memset(g_rgb, 0, (size_t)MEDIA_W * MEDIA_H * 3);
                        ui_panel_draw();
                        present();
                    } else {
                        if (g_media_i >= g_media_n) g_media_i = g_media_n - 1;
                        gal_load(g_media_i);
                    }
                } else {
                    ui_toast("删除失败", 1.5);
                }
                g_del_idx = -1;
            } else {
                g_del_idx = g_media_i;
                g_del_until = t + 2000;
                ui_toast("再点一次删除", 2.0);
            }
        }
    }
}

static void process_touch(void) {
    struct input_event ev;
    while (read(tfd, &ev, sizeof(ev)) == sizeof(ev)) {
        if (ev.type == EV_ABS) {
            if (ev.code == ABS_MT_POSITION_X || ev.code == ABS_X) t_x = ev.value;
            else if (ev.code == ABS_MT_POSITION_Y || ev.code == ABS_Y) t_y = ev.value;
        } else if (ev.type == EV_KEY && ev.code == BTN_TOUCH) {
            if (ev.value) t_down = true;
            else if (t_down) {
                t_down = false;
                int px, py;
                if (t_swap) {
                    px = scale_axis(t_y, t_ymin, t_ymax, 479);
                    py = scale_axis(t_x, t_xmin, t_xmax, 959);
                } else {
                    px = scale_axis(t_x, t_xmin, t_xmax, 479);
                    py = scale_axis(t_y, t_ymin, t_ymax, 959);
                }
                handle_tap(px, py);
            }
        }
    }
}

// ---------------- 自检 ----------------
static void save_rgb_png(const char *path, const uint32_t *buf, int w, int h, int pitch_px) {
    uint8_t *rgb = (uint8_t *)malloc((size_t)w * h * 3);
    if (!rgb) return;
    for (int y = 0; y < h; y++) {
        const uint32_t *s = buf + (size_t)y * pitch_px;
        uint8_t *o = rgb + (size_t)y * w * 3;
        for (int x = 0; x < w; x++) {
            uint32_t c = s[x];
            o[x * 3 + 0] = (uint8_t)(c >> 16);
            o[x * 3 + 1] = (uint8_t)(c >> 8);
            o[x * 3 + 2] = (uint8_t)c;
        }
    }
    stbi_write_png(path, w, h, 3, rgb, w * 3);
    free(rgb);
}

static int selftest(const char *path) {
    for (int y = 0; y < MEDIA_H; y++) {
        for (int x = 0; x < MEDIA_W; x++) {
            uint32_t c = 0x202830;
            if (x < MEDIA_W / 2 && y < MEDIA_H / 2) c = 0x804020;
            else if (x >= MEDIA_W / 2 && y >= MEDIA_H / 2) c = 0x204080;
            canvas[(size_t)y * CW + x] = c;
        }
    }
    ui_panel_draw();
    save_rgb_png(path, canvas, CW, CH, CW);
    uint32_t *rot = (uint32_t *)malloc(480 * 960 * 4);
    if (rot) {
        rotate_to(rot, 480);
        char p2[512];
        snprintf(p2, sizeof(p2), "%s.rot.png", path);
        save_rgb_png(p2, rot, 480, 960, 480);
        free(rot);
    }
    printf("selftest wrote %s rot=%d\n", path, g_rot);
    return 0;
}

// 屏幕实拍: 真实预览 + 面板画进 DRM, 再把 fb 读回存 PNG (用于验证屏上显示)
static int panel_shot(const char *path) {
    if (drm_init() < 0) return -1;
    memset(canvas, 0, sizeof(canvas));
    ui_panel_draw();
    present();
    if (cam_open() < 0) return -1;
    if (cam_config(640, 480, 4) < 0) return -1;
    build_preview_maps();
    for (int i = 0; i < 8; i++) {
        int idx = cam_wait(1000);
        if (idx < 0) continue;
        if (i >= 4) {
            blit_preview_canvas(cam.buf[idx]);
            cam_requeue(idx);
            break;
        }
        cam_requeue(idx);
    }
    ui_panel_draw();
    present();
    usleep(100000);
    save_rgb_png(path, (const uint32_t *)fb_map, (int)fb_w, (int)fb_h, (int)fb_pitch_px);
    printf("panelshot %s rot=%d imgrot=%d\n", path, g_rot, g_img_rot);
    cam_close();
    return 0;
}

static int canvas_grid_shot(void) {
    if (cam_open() < 0) return 1;
    if (cam_config(640, 480, 4) < 0) { cam_close(); return 1; }
    size_t need = cam_frame_len(-1);
    uint8_t *frame = (uint8_t *)malloc(need);
    if (!frame) { cam_close(); return 1; }
    int got = 0;
    for (int i = 0; i < 12; i++) {
        int idx = cam_wait(1000);
        if (idx < 0) continue;
        if (i >= 4) { size_t fl = cam_frame_len(idx); memcpy(frame, cam.buf[idx], fl); got = 1; cam_requeue(idx); break; }
        cam_requeue(idx);
    }
    if (!got) { free(frame); cam_close(); return 1; }
    for (int r = 0; r < 4; r++) {
        g_img_rot = r * 90;
        build_preview_maps();
        blit_preview_canvas(frame);
        ui_panel_draw();
        char p[128];
        snprintf(p, sizeof(p), "/userdisk/cam/canvas_%d.png", g_img_rot);
        save_rgb_png(p, canvas, CW, CH, CW);
        printf("canvas %s\n", p);
    }
    free(frame);
    cam_close();
    return 0;
}

// ---------------- main ----------------
static void on_sig(int s) { (void)s; g_run = 0; }

// 相册自检: 不接管屏幕, 真实解码后把画布存 PNG
static void gallery_selftest(int secs, int index, const char *path) {
    g_rgb = (uint8_t *)malloc((size_t)MEDIA_W * MEDIA_H * 3);
    g_vbuf = (uint8_t *)malloc((size_t)MEDIA_W * MEDIA_H * 3);
    if (!g_rgb || !g_vbuf) { fprintf(stderr, "oom\n"); return; }
    g_mode = 1;
    scan_media();
    printf("gallerytest n=%d\n", g_media_n);
    for (int i = 0; i < g_media_n && i < 8; i++)
        printf("  [%d] %s type=%d mt=%ld\n", i, g_media[i].path, g_media[i].type, (long)g_media[i].mt);
    if (index < 0) index = 0;
    gal_load(index);
    double t0 = now_ms();
    while (now_ms() - t0 < secs * 1000.0) {
        video_tick();
        usleep(10000);
    }
    save_rgb_png(path, canvas, CW, CH, CW);
    video_kill();
    printf("gallerytest saved %s idx=%d type=%d\n", path, g_media_i,
           g_media_n ? g_media[g_media_i].type : 0);
}

// ---------------- P0 预览分段耗时 ----------------
struct PfAcc { unsigned long n; double sum, max; };
static FILE *g_pf = NULL;
static struct PfAcc pf_poll, pf_dq, pf_blit, pf_enc, pf_pres;
static unsigned long pf_frames = 0, pf_slow = 0;

static void pf_add(struct PfAcc *a, double v) {
    a->n++;
    a->sum += v;
    if (v > a->max) a->max = v;
}
static double pf_avg(const struct PfAcc *a) { return a->n ? a->sum / a->n : 0.0; }
static void pf_reset(struct PfAcc *a) { a->n = 0; a->sum = 0; a->max = 0; }

int main(int argc, char **argv) {
    bool selftest_mode = false;
    bool panelshot_mode = false;
    bool canvasgrid_mode = false;
    const char *selftest_path = "/userdisk/cam/ui_test.png";
    const char *panelshot_path = "/userdisk/cam/panel.png";
    int shot_mode = 0;
    int rec_secs = 0;
    int max_secs = 0;
    int gtest = 0, gtest_secs = 1, gtest_idx = 0;
    const char *rawdng_in = NULL, *rawdng_out = NULL, *rawdng_pv = NULL;
    // 读取旋转配置: "画布旋转 画面旋转" (命令行参数优先覆盖)
    {
        FILE *f = fopen("/userdisk/cam/ui.conf", "r");
        if (f) {
            int a = 0, b = 0;
            int n = fscanf(f, "%d %d", &a, &b);
            if (n >= 1 && (a == 90 || a == 270)) g_rot = a;
            if (n >= 2 && (b == 0 || b == 90 || b == 180 || b == 270)) g_img_rot = b;
            fclose(f);
        }
    }

    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--selftest")) {
            selftest_mode = true;
            if (i + 1 < argc && argv[i + 1][0] != '-') selftest_path = argv[++i];
        } else if (!strcmp(argv[i], "--panelshot")) {
            panelshot_mode = true;
            if (i + 1 < argc && argv[i + 1][0] != '-') panelshot_path = argv[++i];
        } else if (!strcmp(argv[i], "--canvasgrid")) {
            canvasgrid_mode = true;
        } else if (!strcmp(argv[i], "--gallerytest") && i + 1 < argc) {
            gtest = 1;
            gtest_secs = atoi(argv[++i]);
            if (i + 1 < argc && argv[i + 1][0] != '-') gtest_idx = atoi(argv[++i]);
        } else if (!strcmp(argv[i], "--shot")) shot_mode = 1;
        else if (!strcmp(argv[i], "--rec") && i + 1 < argc) rec_secs = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--maxsec") && i + 1 < argc) max_secs = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--rot") && i + 1 < argc) {
            int v = atoi(argv[++i]);
            if (v == 90 || v == 270) g_rot = v;
        } else if (!strcmp(argv[i], "--imgrot") && i + 1 < argc) {
            int v = atoi(argv[++i]);
            if (v == 0 || v == 90 || v == 180 || v == 270) g_img_rot = v;
        } else if (!strcmp(argv[i], "--keepdisplay") && i + 1 < argc) {
            g_keep_display = atoi(argv[++i]);
        } else if (!strcmp(argv[i], "--rawdng") && i + 1 < argc) {
            rawdng_in = argv[++i];
            if (i + 1 < argc && argv[i + 1][0] != '-') rawdng_out = argv[++i];
            if (i + 1 < argc && argv[i + 1][0] != '-') rawdng_pv = argv[++i];
        }
    }

    if (rawdng_in) return rawdng_cli(rawdng_in, rawdng_out, rawdng_pv);

    signal(SIGINT, on_sig);
    signal(SIGTERM, on_sig);
    signal(SIGPIPE, SIG_IGN);
    setvbuf(stdout, NULL, _IONBF, 0);
    alarm(30);

    mkdir("/userdisk/photos", 0755);
    mkdir("/userdisk/videos", 0755);
    g_pf = fopen("/userdisk/cam/perf.log", "a");
    if (g_pf) {
        char tb[24];
        time_t sec = time(NULL);
        struct tm tmv;
        localtime_r(&sec, &tmv);
        strftime(tb, sizeof(tb), "%Y-%m-%d %H:%M:%S", &tmv);
        fprintf(g_pf, "---- camera start %s ----\n", tb);
        fflush(g_pf);
    }

    if (selftest_mode) {
        alarm(0);
        return selftest(selftest_path);
    }
    if (gtest) {
        alarm(0);
        gallery_selftest(gtest_secs, gtest_idx, "/userdisk/cam/gal_test.png");
        return 0;
    }
    if (panelshot_mode) {
        alarm(0);
        return panel_shot(panelshot_path) == 0 ? 0 : 1;
    }
    if (canvasgrid_mode) {
        alarm(0);
        return canvas_grid_shot();
    }

    g_rgb = (uint8_t *)malloc((size_t)MEDIA_W * MEDIA_H * 3);
    g_vbuf = (uint8_t *)malloc((size_t)MEDIA_W * MEDIA_H * 3);
    if (!g_rgb || !g_vbuf) { fprintf(stderr, "oom\n"); return 1; }

    if (drm_init() < 0) return 1;
    memset(canvas, 0, sizeof(canvas));
    ui_panel_draw();
    present();

    if (cam_open() < 0) return 1;
    if (cam_config(640, 480, 4) < 0) return 1;
    build_preview_maps();

    for (int i = 0; i < 5; i++) {
        int idx = cam_wait(1000);
        if (idx >= 0) cam_requeue(idx);
    }

    touch_open();
    printf("camera ready %dx%d -> canvas %dx%d rot=%d imgrot=%d\n", cam.w, cam.h, CW, CH, g_rot, g_img_rot);
    alarm(0);

    double t_start = now_ms();
    double auto_t0 = t_start;
    int auto_stage = 0;
    int fps_frames = 0;
    double fps_t0 = t_start;
    double pf_t0 = t_start;

    while (g_run) {
        double tnow = now_ms();
        hb_touch();   // 任何模式下都保持心跳, 避免相册模式被看门狗 kill

        if (shot_mode && auto_stage == 0) {
            auto_stage = 1;
            capture_photo();
            preview_health(1200);
            g_run = 0;
        }
        if (rec_secs && auto_stage == 0) {
            auto_stage = 1;
            rec_start();
            ui_panel_draw();
            present();
            auto_t0 = tnow;
        }
        if (rec_secs && auto_stage == 1 && tnow - auto_t0 > rec_secs * 1000.0) {
            rec_stop();
            g_run = 0;
        }
        if (max_secs && tnow - t_start > max_secs * 1000.0) {
            printf("maxsec reached\n");
            g_run = 0;
        }
        if (!g_run) break;

        if (g_toast_until > 0 && tnow > g_toast_until) {
            g_toast[0] = 0;
            g_toast_until = 0;
            ui_panel_draw();
        }
        if (g_rec && tnow - g_rec_ui_t >= 1000) {
            g_rec_ui_t = tnow;
            ui_panel_draw();
        }

        struct pollfd fds[4];
        int nf = 0, ci = -1, ti = -1;
        if (g_mode == 0 && cam.fd >= 0) {
            ci = nf;
            fds[nf].fd = cam.fd; fds[nf].events = POLLIN; fds[nf].revents = 0; nf++;
        }
        if (tfd >= 0) {
            ti = nf;
            fds[nf].fd = tfd; fds[nf].events = POLLIN; fds[nf].revents = 0; nf++;
        }
        int pi = -1, hi = -1;
        if (pwrfd >= 0) { pi = nf; fds[nf].fd = pwrfd; fds[nf].events = POLLIN; fds[nf].revents = 0; nf++; }
        if (homefd >= 0) { hi = nf; fds[nf].fd = homefd; fds[nf].events = POLLIN; fds[nf].revents = 0; nf++; }

        double tp0 = now_ms();
        int pr = poll(fds, nf, g_mode == 0 ? 15 : 10);
        double d_poll = now_ms() - tp0, d_dq = 0, d_blit = 0, d_enc = 0, d_pres = 0;
        int framed = 0;
        if (pr > 0) {
            if (ci >= 0 && (fds[ci].revents & (POLLERR | POLLHUP | POLLNVAL))) {
                static double last_cam_err = 0;
                if (now_ms() - last_cam_err > 3000) {
                    printf("CAM fd error revents=0x%x\n", fds[ci].revents);
                    last_cam_err = now_ms();
                }
                usleep(50000);
            }
            if (ci >= 0 && (fds[ci].revents & POLLIN)) {
                double tq0 = now_ms();
                int idx = cam_wait(0);
                d_dq = now_ms() - tq0;
                if (idx >= 0) {
                    // 720p60 录像时预览隔帧渲染(30fps)，把 CPU 留给 60fps 编码
                    int do_preview = 1;
                    if (g_rec && g_rec_fps >= 60) do_preview = ((g_rec_frames & 1) == 0);
                    if (do_preview) {
                        double tb0 = now_ms();
                        blit_preview_canvas(cam.buf[idx]);
                        d_blit = now_ms() - tb0;
                    }
                    if (g_rec) {
                        double te0 = now_ms();
                        enc_frame(cam.buf[idx]);
                        d_enc = now_ms() - te0;
                        if (g_rec_err) {
                            printf("REC abort on write error\n");
                            rec_stop();
                        }
                    }
                    if (do_preview) {
                        ui_rec_overlay();
                        double ts0 = now_ms();
                        present();
                        d_pres = now_ms() - ts0;
                    }
                    cam_requeue(idx);
                    fps_frames++;
                    framed = 1;
                }
            }
            if (ti >= 0 && (fds[ti].revents & POLLIN)) process_touch();
            if (pi >= 0 && (fds[pi].revents & POLLIN) && key_power_exit(fds[pi].fd)) g_run = 0;
            if (hi >= 0 && (fds[hi].revents & POLLIN)) home_key_event();
        }
        if (framed) {
            pf_add(&pf_poll, d_poll);
            pf_add(&pf_dq, d_dq);
            pf_add(&pf_blit, d_blit);
            pf_add(&pf_enc, d_enc);
            pf_add(&pf_pres, d_pres);
            pf_frames++;
            double total = d_poll + d_dq + d_blit + d_enc + d_pres;
            if (total > 500.0) {
                pf_slow++;
                if (g_pf) {
                    fprintf(g_pf, "SLOW %.1fms poll=%.0f dq=%.0f blit=%.0f enc=%.0f pres=%.0f\n",
                            total, d_poll, d_dq, d_blit, d_enc, d_pres);
                    fflush(g_pf);
                }
                printf("SLOW frame %.1fms poll=%.0f dq=%.0f blit=%.0f enc=%.0f pres=%.0f\n",
                       total, d_poll, d_dq, d_blit, d_enc, d_pres);
            }
        }

        if (g_home_pending > 0 && now_ms() - g_home_pending >= 450) {
            g_home_pending = -1e9;
            printf("HOME single\n");
            home_single_action();
        }

        if (g_mode == 1) video_tick();

        tnow = now_ms();
        if (tnow - fps_t0 >= 3000) {
            if (g_mode == 0) printf("preview fps=%.1f\n", fps_frames * 1000.0 / (tnow - fps_t0));
            fps_frames = 0;
            fps_t0 = tnow;
        }
        if (g_mode == 0 && tnow - pf_t0 >= 1000) {
            double win = tnow - pf_t0 > 0.0 ? tnow - pf_t0 : 1.0;
            double fps = pf_frames * 1000.0 / win;
            char tb[16];
            time_t sec = time(NULL);
            struct tm tmv;
            localtime_r(&sec, &tmv);
            strftime(tb, sizeof(tb), "%H:%M:%S", &tmv);
            if (g_pf) {
                fprintf(g_pf, "%s fps=%.1f frames=%lu poll=%.1f/%.0f dq=%.1f/%.0f "
                               "blit=%.1f/%.0f enc=%.1f/%.0f pres=%.1f/%.0f slow=%lu\n",
                        tb, fps, pf_frames,
                        pf_avg(&pf_poll), pf_poll.max, pf_avg(&pf_dq), pf_dq.max,
                        pf_avg(&pf_blit), pf_blit.max, pf_avg(&pf_enc), pf_enc.max,
                        pf_avg(&pf_pres), pf_pres.max, pf_slow);
                fflush(g_pf);
            }
            static int slow_wins = 0;
            static double last_recover_ms = -1e9;
            if (fps < 10.0) {
                slow_wins++;
                printf("perf WARN %s fps=%.1f poll=%.1f dq=%.1f blit=%.1f enc=%.1f pres=%.1f slow=%lu\n",
                       tb, fps, pf_avg(&pf_poll), pf_avg(&pf_dq), pf_avg(&pf_blit),
                       pf_avg(&pf_enc), pf_avg(&pf_pres), pf_slow);
                if (slow_wins == 2)
                    preview_diag_dump("loop", fps);
                // 连续 3 秒低帧率且不在录像: 尝试重开 ISP, 60 秒冷却
                if (slow_wins >= 3 && !g_rec && now_ms() - last_recover_ms > 60000.0) {
                    last_recover_ms = now_ms();
                    slow_wins = 0;
                    if (preview_recover("loop", fps) != 0)
                        printf("PREVIEW loop unrecovered, restart needed\n");
                }
            } else {
                slow_wins = 0;
            }
            pf_frames = 0;
            pf_slow = 0;
            pf_reset(&pf_poll); pf_reset(&pf_dq); pf_reset(&pf_blit);
            pf_reset(&pf_enc); pf_reset(&pf_pres);
            pf_t0 = tnow;
        }
    }

    // 退出时保持显示 8 秒: drop master 但保留 fb, 让主界面直接接管
    // 避免 CRTC 关闭触发 hyn 触摸驱动 suspend 卡死
    if (g_keep_display > 0 && drm_fd >= 0) {
        pid_t kp = fork();
        if (kp == 0) {
            if (cam.fd >= 0) close(cam.fd);
            if (tfd >= 0) close(tfd);
            if (pwrfd >= 0) close(pwrfd);
            if (homefd >= 0) close(homefd);
            ioctl(drm_fd, DRM_IOCTL_DROP_MASTER, 0);
            sleep(g_keep_display);
            _exit(0);
        }
        printf("keepdisplay child=%d sec=%d\n", (int)kp, g_keep_display);
    }

    video_kill();
    rec_stop();
    if (g_pf) { fclose(g_pf); g_pf = NULL; }
    if (g_enc) { g_enc->Uninitialize(); WelsDestroySVCEncoder(g_enc); g_enc = NULL; }
#ifdef HAVE_MPP
    if (g_use_mpp) mpp_enc_close();
#endif
    if (tfd >= 0) close(tfd);
    if (pwrfd >= 0) close(pwrfd);
    if (homefd >= 0) close(homefd);
    cam_close();
    if (fb_map) munmap(fb_map, (size_t)fb_w * fb_h * 4);
    printf("camera exit\n");
    return 0;
}
