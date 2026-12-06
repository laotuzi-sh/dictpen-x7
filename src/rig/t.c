#include <stdio.h>
#include <drm/drm.h>
#include <drm/drm_mode.h>
#include <linux/input.h>
int main(void){ printf("%d %d\n", DRM_IOCTL_MODE_GETRESOURCES, EV_ABS); return 0; }
