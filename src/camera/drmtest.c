// drmtest.c - take over the DSI display with a dumb buffer (minimal, no libdrm)
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <drm/drm.h>
#include <drm/drm_mode.h>

int main(int argc, char **argv) {
    int seconds = argc > 1 ? atoi(argv[1]) : 5;
    uint32_t color = argc > 2 ? (uint32_t)strtoul(argv[2], NULL, 16) : 0x203040;
    int fd = open("/dev/dri/card0", O_RDWR);
    if (fd < 0) { perror("open"); return 1; }
    if (ioctl(fd, DRM_IOCTL_SET_MASTER, 0) < 0) perror("setmaster");

    struct drm_mode_card_res res;
    memset(&res, 0, sizeof(res));
    if (ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &res) < 0) { perror("getres"); return 2; }
    if (res.count_connectors == 0 || res.count_crtcs == 0) {
        fprintf(stderr, "no connectors (%u) or crtcs (%u)\n", res.count_connectors, res.count_crtcs);
        return 2;
    }
    uint32_t *conns = calloc(res.count_connectors, 4);
    uint32_t *crtcs = calloc(res.count_crtcs, 4);
    uint32_t *encs = calloc(res.count_encoders, 4);
    if (!conns || !crtcs) { fprintf(stderr, "calloc failed\n"); return 2; }
    struct drm_mode_card_res r2 = res;
    r2.connector_id_ptr = (uint64_t)(uintptr_t)conns;
    r2.crtc_id_ptr = (uint64_t)(uintptr_t)crtcs;
    r2.encoder_id_ptr = (uint64_t)(uintptr_t)encs;
    if (ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &r2) < 0) { perror("getres2"); return 2; }
    printf("conns=%u/%u crtcs=%u/%u encs=%u/%u\n", r2.count_connectors, res.count_connectors,
           r2.count_crtcs, res.count_crtcs, r2.count_encoders, res.count_encoders);
    for (uint32_t i = 0; i < r2.count_connectors; i++) printf("conn[%u]=%u\n", i, conns[i]);
    for (uint32_t i = 0; i < r2.count_crtcs; i++) printf("crtc[%u]=%u\n", i, crtcs[i]);

    uint32_t conn_id = conns[0], crtc_id = crtcs[0];
    for (uint32_t i = 0; i < r2.count_connectors; i++) {
        struct drm_mode_get_connector c;
        memset(&c, 0, sizeof(c));
        c.connector_id = conns[i];
        if (ioctl(fd, DRM_IOCTL_MODE_GETCONNECTOR, &c) == 0) {
            printf("conn %u type=%u status=%u enc=%u modes=%u\n", c.connector_id, c.connector_type, c.connection, c.encoder_id, c.count_modes);
            if (c.connection == 1) {
                conn_id = c.connector_id;
                if (c.encoder_id) {
                    struct drm_mode_get_encoder e;
                    memset(&e, 0, sizeof(e));
                    e.encoder_id = c.encoder_id;
                    if (ioctl(fd, DRM_IOCTL_MODE_GETENCODER, &e) == 0 && e.crtc_id) crtc_id = e.crtc_id;
                }
                break;
            }
        } else perror("getconn");
    }

    struct drm_mode_crtc cur;
    memset(&cur, 0, sizeof(cur));
    cur.crtc_id = crtc_id;
    if (ioctl(fd, DRM_IOCTL_MODE_GETCRTC, &cur) < 0) { perror("getcrtc"); return 3; }
    printf("crtc %u mode_valid=%u %s %ux%u fb=%u\n", crtc_id, cur.mode_valid, cur.mode.name, cur.mode.hdisplay, cur.mode.vdisplay, cur.fb_id);
    if (!cur.mode_valid || !cur.mode.hdisplay) { fprintf(stderr, "no active mode\n"); return 3; }
    struct drm_mode_modeinfo mode = cur.mode;

    struct drm_mode_create_dumb dumb;
    memset(&dumb, 0, sizeof(dumb));
    dumb.width = mode.hdisplay; dumb.height = mode.vdisplay; dumb.bpp = 32;
    if (ioctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &dumb) < 0) { perror("dumb"); return 4; }

    struct drm_mode_fb_cmd fbc;
    memset(&fbc, 0, sizeof(fbc));
    fbc.width = dumb.width; fbc.height = dumb.height; fbc.pitch = dumb.pitch;
    fbc.bpp = 32; fbc.depth = 24; fbc.handle = dumb.handle;
    if (ioctl(fd, DRM_IOCTL_MODE_ADDFB, &fbc) < 0) { perror("addfb"); return 5; }

    struct drm_mode_map_dumb md;
    memset(&md, 0, sizeof(md)); md.handle = dumb.handle;
    if (ioctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &md) < 0) { perror("mapdumb"); return 6; }
    uint8_t *map = mmap(NULL, dumb.size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, md.offset);
    if (map == MAP_FAILED) { perror("mmap"); return 6; }

    struct drm_mode_crtc set;
    memset(&set, 0, sizeof(set));
    set.crtc_id = crtc_id; set.fb_id = fbc.fb_id;
    set.set_connectors_ptr = (uint64_t)(uintptr_t)&conn_id;
    set.count_connectors = 1;
    set.mode = mode; set.mode_valid = 1;
    if (ioctl(fd, DRM_IOCTL_MODE_SETCRTC, &set) < 0) { perror("setcrtc"); return 7; }
    printf("setcrtc ok %ux%u pitch=%u handle=%u fb=%u\n", dumb.width, dumb.height, dumb.pitch, dumb.handle, fbc.fb_id);

    uint32_t *px = (uint32_t *)map;
    for (uint32_t y = 0; y < dumb.height; y++)
        for (uint32_t x = 0; x < dumb.width; x++)
            px[y * (dumb.pitch / 4) + x] = color;
    for (uint32_t y = 100; y < 300; y++)
        for (uint32_t x = 100; x < 300; x++)
            px[y * (dumb.pitch / 4) + x] = 0xFFFFFF;
    sleep(seconds);
    printf("done\n");
    return 0;
}
