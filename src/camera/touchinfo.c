#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <linux/input.h>

static void show(int fd, int code, const char *name) {
    struct input_absinfo ai;
    if (ioctl(fd, EVIOCGABS(code), &ai) == 0)
        printf("%s: min=%d max=%d fuzz=%d flat=%d res=%d\n", name, ai.minimum, ai.maximum, ai.fuzz, ai.flat, ai.resolution);
    else
        perror(name);
}

int main(void) {
    int fd = open("/dev/input/event4", O_RDONLY);
    if (fd < 0) { perror("open"); return 1; }
    char nm[128] = {0};
    ioctl(fd, EVIOCGNAME(sizeof(nm)), nm);
    printf("name=%s\n", nm);
    unsigned long keys[8] = {0};
    ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(keys)), keys);
    printf("btn_touch=%d btn_left=%d\n", !!(keys[BTN_TOUCH/64] & (1UL << (BTN_TOUCH%64))), !!(keys[BTN_LEFT/64] & (1UL << (BTN_LEFT%64))));
    unsigned long abs[8] = {0};
    ioctl(fd, EVIOCGBIT(EV_ABS, sizeof(abs)), abs);
    printf("abs_x=%d abs_y=%d mt_x=%d mt_y=%d\n",
        !!(abs[ABS_X/64] & (1UL << (ABS_X%64))),
        !!(abs[ABS_Y/64] & (1UL << (ABS_Y%64))),
        !!(abs[ABS_MT_POSITION_X/64] & (1UL << (ABS_MT_POSITION_X%64))),
        !!(abs[ABS_MT_POSITION_Y/64] & (1UL << (ABS_MT_POSITION_Y%64))));
    show(fd, ABS_X, "ABS_X");
    show(fd, ABS_Y, "ABS_Y");
    show(fd, ABS_MT_POSITION_X, "MT_X");
    show(fd, ABS_MT_POSITION_Y, "MT_Y");
    show(fd, ABS_PRESSURE, "PRESSURE");
    return 0;
}
