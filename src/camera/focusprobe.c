// focusprobe.c - 对焦扫描探针: 设置 VCM 焦距, 抓 NV12 帧, 计算清晰度
// 用法: focusprobe [video] [subdev]
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/poll.h>
#include <linux/videodev2.h>

#define W 640
#define H 480
#define NBUF 4

static int xioctl(int fd, unsigned long req, void *arg) {
    int r;
    do { r = ioctl(fd, req, arg); } while (r < 0 && errno == EINTR);
    return r;
}

int main(int argc, char **argv) {
    const char *dev = argc > 1 ? argv[1] : "/dev/video29";
    const char *sub = argc > 2 ? argv[2] : "/dev/v4l-subdev8";
    int fd = open(dev, O_RDWR | O_NONBLOCK);
    if (fd < 0) { perror("open video"); return 1; }
    int sfd = open(sub, O_RDWR);
    if (sfd < 0) { perror("open subdev"); return 1; }

    struct v4l2_format fmt;
    memset(&fmt, 0, sizeof(fmt));
    fmt.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    fmt.fmt.pix_mp.width = W;
    fmt.fmt.pix_mp.height = H;
    fmt.fmt.pix_mp.pixelformat = V4L2_PIX_FMT_NV12;
    fmt.fmt.pix_mp.field = V4L2_FIELD_NONE;
    if (xioctl(fd, VIDIOC_S_FMT, &fmt) < 0) { perror("s_fmt"); return 1; }
    // 使用协商后的实际宽高, 而非编译期 640x480
    int w = (int)fmt.fmt.pix_mp.width;
    int h = (int)fmt.fmt.pix_mp.height;
    if (w <= 0 || h <= 0) { fprintf(stderr, "bad fmt %dx%d\n", w, h); return 1; }
    int stride = fmt.fmt.pix_mp.plane_fmt[0].bytesperline;
    if (stride <= 0) stride = w;
    printf("fmt %ux%u stride=%d size=%u\n", fmt.fmt.pix_mp.width,
           fmt.fmt.pix_mp.height, stride, fmt.fmt.pix_mp.plane_fmt[0].sizeimage);

    struct v4l2_requestbuffers rb;
    memset(&rb, 0, sizeof(rb));
    rb.count = NBUF;
    rb.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    rb.memory = V4L2_MEMORY_MMAP;
    if (xioctl(fd, VIDIOC_REQBUFS, &rb) < 0) { perror("reqbufs"); return 1; }

    void *buf[NBUF];
    for (int i = 0; i < NBUF; i++) {
        struct v4l2_buffer b;
        struct v4l2_plane pl;
        memset(&b, 0, sizeof(b));
        memset(&pl, 0, sizeof(pl));
        b.type = rb.type;
        b.memory = V4L2_MEMORY_MMAP;
        b.index = i;
        b.m.planes = &pl;
        b.length = 1;
        if (xioctl(fd, VIDIOC_QUERYBUF, &b) < 0) { perror("querybuf"); return 1; }
        buf[i] = mmap(NULL, pl.length, PROT_READ | PROT_WRITE, MAP_SHARED, fd, pl.m.mem_offset);
        if (buf[i] == MAP_FAILED) { perror("mmap"); return 1; }
        if (xioctl(fd, VIDIOC_QBUF, &b) < 0) { perror("qbuf"); return 1; }
    }

    enum v4l2_buf_type type = rb.type;
    if (xioctl(fd, VIDIOC_STREAMON, &type) < 0) { perror("streamon"); return 1; }

    // 扫描范围取自 V4L2_CID_FOCUS_ABSOLUTE 的 min/max; 查询失败时回退 0..64
    int fmin = 0, fmax = 64;
    struct v4l2_queryctrl qc;
    memset(&qc, 0, sizeof(qc));
    qc.id = V4L2_CID_FOCUS_ABSOLUTE;
    if (xioctl(sfd, VIDIOC_QUERYCTRL, &qc) == 0 &&
        !(qc.flags & V4L2_CTRL_FLAG_DISABLED) && qc.maximum > qc.minimum) {
        fmin = qc.minimum;
        fmax = qc.maximum;
    } else {
        fprintf(stderr, "query focus ctrl failed, fallback %d..%d\n", fmin, fmax);
    }
    printf("focus range %d..%d\n", fmin, fmax);

    for (int i = 0; i <= 8; i++) {
        int f = fmin + (int)(((long long)(fmax - fmin) * i) / 8);
        if (f < fmin) f = fmin;  // clamp 越界值
        if (f > fmax) f = fmax;
        struct v4l2_control c;
        c.id = V4L2_CID_FOCUS_ABSOLUTE;
        c.value = f;
        if (xioctl(sfd, VIDIOC_S_CTRL, &c) < 0) perror("s_ctrl");

        double sharp = -1;
        for (int k = 0; k < 6; k++) {
            struct pollfd pfd;
            pfd.fd = fd;
            pfd.events = POLLIN;
            pfd.revents = 0;
            int pr = poll(&pfd, 1, 2000);
            if (pr <= 0) { printf("focus=%2d poll timeout\n", f); break; }
            struct v4l2_buffer b;
            struct v4l2_plane pl;
            memset(&b, 0, sizeof(b));
            memset(&pl, 0, sizeof(pl));
            b.type = type;
            b.memory = V4L2_MEMORY_MMAP;
            b.m.planes = &pl;
            b.length = 1;
            if (xioctl(fd, VIDIOC_DQBUF, &b) < 0) { perror("dqbuf"); break; }
            if (k == 5) {
                uint8_t *y = (uint8_t *)buf[b.index];
                double sum = 0, sum2 = 0;
                int n = 0;
                for (int yy = h / 4; yy < 3 * h / 4; yy++) {
                    for (int xx = w / 4; xx < 3 * w / 4; xx++) {
                        int p = y[yy * stride + xx];
                        int l = 4 * p - y[(yy - 1) * stride + xx] - y[(yy + 1) * stride + xx]
                              - y[yy * stride + xx - 1] - y[yy * stride + xx + 1];
                        sum += l;
                        sum2 += (double)l * l;
                        n++;
                    }
                }
                double mean = sum / n;
                sharp = sum2 / n - mean * mean;
            }
            xioctl(fd, VIDIOC_QBUF, &b);
        }
        printf("focus=%2d sharp=%.1f\n", f, sharp);
        fflush(stdout);
    }

    xioctl(fd, VIDIOC_STREAMOFF, &type);
    close(sfd);
    close(fd);
    return 0;
}
