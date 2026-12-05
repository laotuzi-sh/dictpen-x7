// 触摸点击注入: tapinject <x> <y> [event_dev]
// 向 evdev 写入单点按下/抬起事件, 供设备端联调使用
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <linux/input.h>

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: %s x y [dev]\n", argv[0]);
        return 2;
    }
    int x = atoi(argv[1]);
    int y = atoi(argv[2]);
    const char *dev = argc > 3 ? argv[3] : "/dev/input/event10";
    int fd = open(dev, O_WRONLY | O_NONBLOCK);
    if (fd < 0) { perror("open"); return 1; }

    struct input_event ev[6];
    memset(ev, 0, sizeof(ev));
    ev[0].type = EV_ABS; ev[0].code = ABS_MT_POSITION_X; ev[0].value = x;
    ev[1].type = EV_ABS; ev[1].code = ABS_MT_POSITION_Y; ev[1].value = y;
    ev[2].type = EV_KEY; ev[2].code = BTN_TOUCH; ev[2].value = 1;
    ev[3].type = EV_SYN; ev[3].code = SYN_REPORT; ev[3].value = 0;
    ev[4].type = EV_KEY; ev[4].code = BTN_TOUCH; ev[4].value = 0;
    ev[5].type = EV_SYN; ev[5].code = SYN_REPORT; ev[5].value = 0;

    ssize_t w = write(fd, ev, sizeof(ev));
    if (w != (ssize_t)sizeof(ev)) fprintf(stderr, "write %zd/%zu\n", w, sizeof(ev));
    close(fd);
    return w == (ssize_t)sizeof(ev) ? 0 : 1;
}
