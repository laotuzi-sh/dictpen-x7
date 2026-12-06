// mpp_probe: 最小 MPP H.264 硬编码吞吐探针（合成 NV12 输入，不涉及相机）
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include "rk_mpi.h"
#include "mpp_frame.h"
#include "mpp_buffer.h"
#include "mpp_packet.h"
#include "rk_venc_cfg.h"
#include "rk_venc_rc.h"

#define ALIGN16(x) (((x) + 15) & ~15)

static double now_s(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

int main(int argc, char **argv) {
    int w = argc > 1 ? atoi(argv[1]) : 1280;
    int h = argc > 2 ? atoi(argv[2]) : 960;
    int n = argc > 3 ? atoi(argv[3]) : 60;
    int bps = argc > 4 ? atoi(argv[4]) : 4000000;
    const char *out = argc > 5 ? argv[5] : "/tmp/mpp.h264";
    int hs = ALIGN16(w), vs = ALIGN16(h);
    size_t fsz = (size_t)hs * vs * 3 / 2;

    MppCtx ctx = NULL;
    MppApi *mpi = NULL;
    MppEncCfg cfg = NULL;
    MppCodingType coding = MPP_VIDEO_CodingAVC;
    MppBufferGroup grp = NULL;
    MppBuffer buf = NULL;
    MppFrame frame = NULL;

    FILE *fo = fopen(out, "wb");
    if (!fo) { perror("fopen"); return 1; }
    MPP_RET cret = mpp_create(&ctx, &mpi);
    fprintf(stderr, "mpp_create ret=%d\n", cret);
    if (cret) { fprintf(stderr, "mpp_create failed\n"); return 1; }
    fprintf(stderr, "support enc avc=%d hevc=%d\n",
            mpp_check_support_format(MPP_CTX_ENC, MPP_VIDEO_CodingAVC),
            mpp_check_support_format(MPP_CTX_ENC, MPP_VIDEO_CodingHEVC));
    MPP_RET iret = mpp_init(ctx, MPP_CTX_ENC, MPP_VIDEO_CodingAVC);
    fprintf(stderr, "mpp_init avc ret=%d\n", iret);
    {
        MppCtx dctx = NULL;
        MppApi *dmpi = NULL;
        int dret = mpp_create(&dctx, &dmpi);
        if (dret == 0) dret = mpp_init(dctx, MPP_CTX_DEC, MPP_VIDEO_CodingAVC);
        fprintf(stderr, "dec init ret=%d\n", dret);
        if (dctx) mpp_destroy(dctx);
    }
    if (iret) {
        mpp_destroy(ctx);
        ctx = NULL; mpi = NULL;
        if (mpp_create(&ctx, &mpi) == MPP_OK &&
            mpp_init(ctx, MPP_CTX_ENC, MPP_VIDEO_CodingHEVC) == MPP_OK) {
            fprintf(stderr, "fallback to HEVC ok\n");
            coding = MPP_VIDEO_CodingHEVC;
        } else {
            fprintf(stderr, "mpp_init failed for avc and hevc\n");
            return 1;
        }
    }

    mpp_enc_cfg_init(&cfg);
    mpp_enc_cfg_set_s32(cfg, "prep:width", w);
    mpp_enc_cfg_set_s32(cfg, "prep:height", h);
    mpp_enc_cfg_set_s32(cfg, "prep:hor_stride", hs);
    mpp_enc_cfg_set_s32(cfg, "prep:ver_stride", vs);
    mpp_enc_cfg_set_s32(cfg, "prep:format", MPP_FMT_YUV420SP);
    mpp_enc_cfg_set_s32(cfg, "rc:mode", MPP_ENC_RC_MODE_CBR);
    mpp_enc_cfg_set_s32(cfg, "rc:bps_target", bps);
    mpp_enc_cfg_set_s32(cfg, "rc:bps_max", bps * 17 / 16);
    mpp_enc_cfg_set_s32(cfg, "rc:bps_min", bps * 15 / 16);
    mpp_enc_cfg_set_s32(cfg, "rc:fps_in_flex", 0);
    mpp_enc_cfg_set_s32(cfg, "rc:fps_in_num", 30);
    mpp_enc_cfg_set_s32(cfg, "rc:fps_in_denorm", 1);
    mpp_enc_cfg_set_s32(cfg, "rc:fps_out_flex", 0);
    mpp_enc_cfg_set_s32(cfg, "rc:fps_out_num", 30);
    mpp_enc_cfg_set_s32(cfg, "rc:fps_out_denorm", 1);
    mpp_enc_cfg_set_s32(cfg, "rc:gop", 60);
    mpp_enc_cfg_set_s32(cfg, "codec:type", coding);
    if (mpi->control(ctx, MPP_ENC_SET_CFG, cfg)) {
        fprintf(stderr, "MPP_ENC_SET_CFG failed\n"); return 1;
    }

    if (mpp_buffer_group_get_internal(&grp, MPP_BUFFER_TYPE_DRM)) {
        fprintf(stderr, "buffer group failed\n"); return 1;
    }
    if (mpp_buffer_get(grp, &buf, fsz)) { fprintf(stderr, "buffer get failed\n"); return 1; }
    unsigned char *p = mpp_buffer_get_ptr(buf);
    memset(p, 128, fsz);
    for (int y = 0; y < h; y++) memset(p + (size_t)y * hs, (y * 255) / (h > 1 ? h - 1 : 1), w);

    mpp_frame_init(&frame);
    mpp_frame_set_width(frame, w);
    mpp_frame_set_height(frame, h);
    mpp_frame_set_hor_stride(frame, hs);
    mpp_frame_set_ver_stride(frame, vs);
    mpp_frame_set_fmt(frame, MPP_FMT_YUV420SP);
    mpp_frame_set_buffer(frame, buf);

    double t0 = now_s();
    long total = 0;
    int got = 0;
    for (int i = 0; i < n; i++) {
        mpp_frame_set_pts(frame, (RK_S64)i * 33);
        if (mpi->encode_put_frame(ctx, frame)) { fprintf(stderr, "put_frame %d failed\n", i); break; }
        MppPacket pkt = NULL;
        for (int t = 0; t < 2000 && !pkt; t++) {
            if (mpi->encode_get_packet(ctx, &pkt)) break;
            if (!pkt) usleep(500);
        }
        if (pkt) {
            size_t len = mpp_packet_get_length(pkt);
            fwrite(mpp_packet_get_pos(pkt), 1, len, fo);
            total += (long)len;
            got++;
            mpp_packet_deinit(&pkt);
        }
    }
    double dt = now_s() - t0;
    printf("mpp %dx%d stride=%dx%d n=%d got=%d bytes=%ld time=%.3fs fps=%.2f\n",
           w, h, hs, vs, n, got, total, dt, dt > 0 ? got / dt : 0);

    if (frame) mpp_frame_deinit(&frame);
    if (buf) mpp_buffer_put(buf);
    if (grp) mpp_buffer_group_put(grp);
    if (cfg) mpp_enc_cfg_deinit(cfg);
    if (ctx) mpp_destroy(ctx);
    fclose(fo);
    return 0;
}
