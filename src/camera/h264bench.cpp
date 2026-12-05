// h264bench.c - measure openh264 encode speed on the pen
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "codec_api.h"

static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000.0 + ts.tv_nsec / 1e6;
}

int main(int argc, char **argv) {
    int w = argc > 1 ? atoi(argv[1]) : 480;
    int h = argc > 2 ? atoi(argv[2]) : 960;
    int n = argc > 3 ? atoi(argv[3]) : 150;
    int bps = argc > 4 ? atoi(argv[4]) : 1500000;
    int threads = argc > 5 ? atoi(argv[5]) : 2;

    // 校验参数并用 64 位计算帧大小, 防整数溢出
    if (w <= 0 || h <= 0 || n <= 0) {
        fprintf(stderr, "bad args w=%d h=%d n=%d\n", w, h, n);
        return 1;
    }
    long long ysz64 = (long long)w * h;
    long long csz64 = ysz64 / 4;
    if (ysz64 <= 0 || ysz64 > 0x7fffffffLL || csz64 <= 0) {
        fprintf(stderr, "frame too large %dx%d\n", w, h);
        return 1;
    }

    ISVCEncoder *enc = NULL;
    if (WelsCreateSVCEncoder(&enc) != 0 || !enc) { fprintf(stderr, "create fail\n"); return 1; }

    SEncParamExt p;
    memset(&p, 0, sizeof(p));
    enc->GetDefaultParams(&p);
    p.iUsageType = CAMERA_VIDEO_REAL_TIME;
    p.iPicWidth = w;
    p.iPicHeight = h;
    p.iTargetBitrate = bps;
    p.iRCMode = RC_BITRATE_MODE;
    p.fMaxFrameRate = 15.0f;
    p.uiIntraPeriod = 30;
    p.iTemporalLayerNum = 1;
    p.iSpatialLayerNum = 1;
    p.iMultipleThreadIdc = threads;
    p.bEnableFrameSkip = true;
    p.sSpatialLayers[0].iVideoWidth = w;
    p.sSpatialLayers[0].iVideoHeight = h;
    p.sSpatialLayers[0].fFrameRate = 15.0f;
    p.sSpatialLayers[0].iSpatialBitrate = bps;
    p.sSpatialLayers[0].uiProfileIdc = PRO_BASELINE;
    p.sSpatialLayers[0].sSliceArgument.uiSliceMode = SM_SINGLE_SLICE;

    int rv = enc->InitializeExt(&p);
    if (rv != 0) { fprintf(stderr, "init fail %d\n", rv); return 2; }

    int fmt = videoFormatI420;
    enc->SetOption(ENCODER_OPTION_DATAFORMAT, &fmt);

    size_t ysz = (size_t)ysz64, csz = (size_t)csz64;
    unsigned char *y = (unsigned char *)malloc(ysz), *u = (unsigned char *)malloc(csz), *v = (unsigned char *)malloc(csz);
    if (!y || !u || !v) return 3;
    for (size_t i = 0; i < ysz; i++) y[i] = (i * 7 + (i / w)) & 0xff;
    memset(u, 100, csz);
    memset(v, 150, csz);

    FILE *fo = fopen("/tmp/bench.264", "wb");
    double t0 = now_ms();
    int enc_frames = 0;
    int ok_frames = 0;
    long total = 0;
    for (int i = 0; i < n; i++) {
        // add motion so the encoder does real work
        for (int r = 0; r < h; r++) {
            int off = ((r * 3 + i * 5) & 255);
            for (int c = 0; c < w; c += 16)
                y[r * w + c] = (unsigned char)(off + c);
        }
        SSourcePicture pic;
        memset(&pic, 0, sizeof(pic));
        pic.iPicWidth = w;
        pic.iPicHeight = h;
        pic.iColorFormat = videoFormatI420;
        pic.iStride[0] = w;
        pic.iStride[1] = pic.iStride[2] = w / 2;
        pic.pData[0] = y;
        pic.pData[1] = u;
        pic.pData[2] = v;
        SFrameBSInfo info;
        memset(&info, 0, sizeof(info));
        rv = enc->EncodeFrame(&pic, &info);
        if (rv != 0) { fprintf(stderr, "enc fail %d\n", rv); break; }
        ok_frames++;
        if (info.eFrameType != videoFrameTypeSkip) {
            for (int l = 0; l < info.iLayerNum; l++) {
                SLayerBSInfo *li = &info.sLayerInfo[l];
                int off = 0;
                for (int s = 0; s < li->iNalCount; s++) {
                    if (fo) fwrite(li->pBsBuf + off, 1, li->pNalLengthInByte[s], fo);
                    total += li->pNalLengthInByte[s];
                    off += li->pNalLengthInByte[s];
                }
            }
            enc_frames++;
        }
    }
    double dt = now_ms() - t0;
    if (fo) fclose(fo);
    double fps = (dt > 0.0) ? ok_frames * 1000.0 / dt : 0.0;
    double kbps = (dt > 0.0) ? total * 8.0 / dt : 0.0;
    printf("res=%dx%d frames_in=%d frames_enc=%d frames_ok=%d time_ms=%.0f fps=%.2f bytes=%ld kbps=%.0f threads=%d\n",
           w, h, n, enc_frames, ok_frames, dt, fps, total, kbps, threads);

    enc->Uninitialize();
    WelsDestroySVCEncoder(enc);
    free(y); free(u); free(v);
    return 0;
}
