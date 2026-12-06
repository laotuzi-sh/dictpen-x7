// rawstress - 复现 ISP(video29) 与 RAW(video11) 交替切换后的预览帧率
// 用法: rawstress [cycles]
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>
#include <linux/videodev2.h>

#ifndef V4L2_PIX_FMT_BA10
#define V4L2_PIX_FMT_BA10 v4l2_fourcc('B', 'A', '1', '0')
#endif

#define ISP_DEV "/dev/video29"
#define RAW_DEV "/dev/video11"
#define RAW_W 2592
#define RAW_H 1944

static int xioctl(int fd, unsigned long req, void *arg) {
    int r;
    do { r = ioctl(fd, req, arg); } while (r < 0 && errno == EINTR);
    return r;
}

static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000.0 + ts.tv_nsec / 1000000.0;
}

static int measure_isp(int w, int h, int ms, const char *tag) {
    int fd = open(ISP_DEV, O_RDWR | O_NONBLOCK);
    if (fd < 0) { perror("isp open"); return -1; }
    struct v4l2_format f;
    memset(&f, 0, sizeof(f));
    f.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    f.fmt.pix_mp.width = w;
    f.fmt.pix_mp.height = h;
    f.fmt.pix_mp.pixelformat = V4L2_PIX_FMT_NV12;
    f.fmt.pix_mp.field = V4L2_FIELD_NONE;
    f.fmt.pix_mp.num_planes = 1;
    if (xioctl(fd, VIDIOC_S_FMT, &f) < 0) { perror("isp S_FMT"); close(fd); return -1; }
    w = f.fmt.pix_mp.width;
    h = f.fmt.pix_mp.height;
    struct v4l2_requestbuffers rb;
    memset(&rb, 0, sizeof(rb));
    rb.count = 4;
    rb.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    rb.memory = V4L2_MEMORY_MMAP;
    if (xioctl(fd, VIDIOC_REQBUFS, &rb) < 0) { perror("isp REQBUFS"); close(fd); return -1; }
    void *bufs[4] = {0};
    size_t lens[4] = {0};
    int n = rb.count > 4 ? 4 : (int)rb.count;
    for (int i = 0; i < n; i++) {
        struct v4l2_plane planes[1];
        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        memset(planes, 0, sizeof(planes));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        b.memory = V4L2_MEMORY_MMAP;
        b.index = i;
        b.length = 1;
        b.m.planes = planes;
        if (xioctl(fd, VIDIOC_QUERYBUF, &b) < 0) { perror("isp QUERYBUF"); close(fd); return -1; }
        lens[i] = planes[0].length;
        bufs[i] = mmap(NULL, planes[0].length, PROT_READ | PROT_WRITE, MAP_SHARED, fd, planes[0].m.mem_offset);
        if (bufs[i] == MAP_FAILED) { perror("isp mmap"); close(fd); return -1; }
        xioctl(fd, VIDIOC_QBUF, &b);
    }
    enum v4l2_buf_type bt = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    if (xioctl(fd, VIDIOC_STREAMON, &bt) < 0) { perror("isp STREAMON"); close(fd); return -1; }
    int frames = 0;
    double end = now_ms() + ms;
    while (now_ms() < end) {
        struct pollfd p = { fd, POLLIN, 0 };
        if (poll(&p, 1, 500) <= 0) continue;
        struct v4l2_plane planes[1];
        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        memset(planes, 0, sizeof(planes));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        b.memory = V4L2_MEMORY_MMAP;
        b.length = 1;
        b.m.planes = planes;
        if (xioctl(fd, VIDIOC_DQBUF, &b) < 0) continue;
        frames++;
        xioctl(fd, VIDIOC_QBUF, &b);
    }
    xioctl(fd, VIDIOC_STREAMOFF, &bt);
    for (int i = 0; i < n; i++) if (bufs[i]) munmap(bufs[i], lens[i]);
    xioctl(fd, VIDIOC_REQBUFS, &rb);
    close(fd);
    printf("ISP %s %dx%d frames=%d fps=%.1f\n", tag, w, h, frames, frames * 1000.0 / ms);
    fflush(stdout);
    return frames;
}

static int capture_raw(void) {
    int fd = open(RAW_DEV, O_RDWR | O_NONBLOCK);
    if (fd < 0) { perror("raw open"); return -1; }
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
        if (errno != EBUSY) { perror("raw S_FMT"); break; }
        printf("raw S_FMT busy, retry %d\n", attempt + 1);
        fflush(stdout);
        usleep(250000);
    }
    if (!fmt_ok) { close(fd); return -1; }
    printf("RAW fmt %dx%d stride=%d size=%d\n", f.fmt.pix_mp.width, f.fmt.pix_mp.height,
           f.fmt.pix_mp.plane_fmt[0].bytesperline, f.fmt.pix_mp.plane_fmt[0].sizeimage);
    struct v4l2_requestbuffers rb;
    memset(&rb, 0, sizeof(rb));
    rb.count = 2;
    rb.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    rb.memory = V4L2_MEMORY_MMAP;
    if (xioctl(fd, VIDIOC_REQBUFS, &rb) < 0) { perror("raw REQBUFS"); close(fd); return -1; }
    void *bufs[2] = {0};
    size_t lens[2] = {0};
    int n = rb.count > 2 ? 2 : (int)rb.count;
    for (int i = 0; i < n; i++) {
        struct v4l2_plane planes[1];
        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        memset(planes, 0, sizeof(planes));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        b.memory = V4L2_MEMORY_MMAP;
        b.index = i;
        b.length = 1;
        b.m.planes = planes;
        if (xioctl(fd, VIDIOC_QUERYBUF, &b) < 0) { perror("raw QUERYBUF"); close(fd); return -1; }
        lens[i] = planes[0].length;
        bufs[i] = mmap(NULL, planes[0].length, PROT_READ | PROT_WRITE, MAP_SHARED, fd, planes[0].m.mem_offset);
        if (bufs[i] == MAP_FAILED) { perror("raw mmap"); close(fd); return -1; }
        xioctl(fd, VIDIOC_QBUF, &b);
    }
    enum v4l2_buf_type bt = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    if (xioctl(fd, VIDIOC_STREAMON, &bt) < 0) { perror("raw STREAMON"); close(fd); return -1; }
    int frames = 0;
    double end = now_ms() + 3000;
    while (now_ms() < end && frames < 5) {
        struct pollfd p = { fd, POLLIN, 0 };
        if (poll(&p, 1, 1000) <= 0) continue;
        struct v4l2_plane planes[1];
        struct v4l2_buffer b;
        memset(&b, 0, sizeof(b));
        memset(planes, 0, sizeof(planes));
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        b.memory = V4L2_MEMORY_MMAP;
        b.length = 1;
        b.m.planes = planes;
        if (xioctl(fd, VIDIOC_DQBUF, &b) < 0) continue;
        frames++;
        if (frames < 5) xioctl(fd, VIDIOC_QBUF, &b);
    }
    xioctl(fd, VIDIOC_STREAMOFF, &bt);
    for (int i = 0; i < n; i++) if (bufs[i]) munmap(bufs[i], lens[i]);
    xioctl(fd, VIDIOC_REQBUFS, &rb);
    close(fd);
    printf("RAW frames=%d\n", frames);
    fflush(stdout);
    return frames;
}

int main(int argc, char **argv) {
    int cycles = argc > 1 ? atoi(argv[1]) : 5;
    if (cycles < 1) cycles = 1;
    printf("rawstress cycles=%d\n", cycles);
    for (int i = 0; i < cycles; i++) {
        printf("--- cycle %d ---\n", i + 1);
        measure_isp(640, 480, 1200, "vga-before");
        measure_isp(2592, 1944, 1000, "5mp       ");
        capture_raw();
        measure_isp(640, 480, 1500, "vga-after ");
        sleep(1);
    }
    return 0;
}
