// snap5m: 2592x1944 RAW10(BA10, stride 3328) -> half-res JPEG
#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <math.h>

#define W 2592
#define H 1944
#define STRIDE 3328
#define ACT ((W / 4) * 5)          // 3240
#define OW (W / 2)
#define OH (H / 2)

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: %s raw out.jpg\n", argv[0]); return 1; }
    FILE *f = fopen(argv[1], "rb");
    if (!f) { perror("open"); return 1; }
    unsigned char *buf = malloc((size_t)STRIDE * H);
    if (!buf) { fprintf(stderr, "oom\n"); return 1; }
    if (fread(buf, 1, (size_t)STRIDE * H, f) != (size_t)STRIDE * H) { fprintf(stderr, "short read\n"); return 1; }
    fclose(f);

    unsigned char *rgb = malloc((size_t)OW * OH * 3);
    if (!rgb) { fprintf(stderr, "oom rgb\n"); return 1; }

    double sr = 0, sg = 0, sb = 0;
    for (int y = 0; y < H; y += 2) {
        const unsigned char *row0 = buf + (size_t)y * STRIDE;
        const unsigned char *row1 = row0 + STRIDE;
        for (int x = 0; x < W; x += 4) {
            // unpack 4 pixels from 5 bytes
            uint16_t p[4];
            for (int i = 0; i < 4; i++)
                p[i] = (uint16_t)((row0[x + i] << 2) | ((row0[x + 4] >> (6 - 2 * i)) & 3));
            // GRBG: p0=G p1=R p2=G p3=R ; next row: p0=B p1=G p2=B p3=G
            int ox = x / 2;
            for (int k = 0; k < 2; k++) {
                uint16_t g0 = p[2 * k], r = p[2 * k + 1];
                uint16_t b = (uint16_t)((row1[x + 2 * k] << 2) | ((row1[x + 4] >> (6 - 2 * k)) & 3));
                uint16_t g1 = (uint16_t)((row1[x + 2 * k + 1] << 2) | ((row1[x + 4] >> (4 - 2 * k)) & 3));
                double G = (g0 + g1) * 0.5;
                size_t o = ((size_t)(y / 2) * OW + ox + k) * 3;
                rgb[o] = (unsigned char)(r >> 2);
                rgb[o + 1] = (unsigned char)(G / 4);
                rgb[o + 2] = (unsigned char)(b >> 2);
                sr += r; sg += G; sb += b;
            }
        }
    }
    double n = (double)OW * OH;
    sr /= n; sg /= n; sb /= n;
    double gr = sg / (sr > 1 ? sr : 1), gb = sg / (sb > 1 ? sb : 1);
    if (gr > 3) gr = 3; if (gb > 3) gb = 3;

    for (size_t i = 0; i < (size_t)OW * OH; i++) {
        double r = rgb[i * 3] * gr, g = rgb[i * 3 + 1], b = rgb[i * 3 + 2] * gb;
        double Y = 0.299 * r + 0.587 * g + 0.114 * b;
        // 轻度提饱和 + 伽马
        r = Y + (r - Y) * 1.15; g = Y + (g - Y) * 1.15; b = Y + (b - Y) * 1.15;
        double rr = pow(r / 255.0, 1 / 2.2) * 255.0;
        double gg = pow(g / 255.0, 1 / 2.2) * 255.0;
        double bb = pow(b / 255.0, 1 / 2.2) * 255.0;
        rgb[i * 3] = (unsigned char)(rr < 0 ? 0 : rr > 255 ? 255 : rr);
        rgb[i * 3 + 1] = (unsigned char)(gg < 0 ? 0 : gg > 255 ? 255 : gg);
        rgb[i * 3 + 2] = (unsigned char)(bb < 0 ? 0 : bb > 255 ? 255 : bb);
    }

    if (!stbi_write_jpg(argv[2], OW, OH, 3, rgb, 90)) { fprintf(stderr, "write failed\n"); return 1; }
    printf("OK %dx%d -> %s\n", OW, OH, argv[2]);
    return 0;
}
