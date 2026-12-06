# -*- coding: utf-8 -*-
# 生成 AI 照片（旋转前/旋转后）及其 180° 对照，用于判断原始方向
from PIL import Image

for src, dst in [
    (r'<PROJECT_ROOT>\vidrec\ai_prerotate_1205.JPG', r'<PROJECT_ROOT>\vidrec\ai_pre_r180.jpg'),
    (r'<PROJECT_ROOT>\vidrec\sample_flipped_1205.JPG', r'<PROJECT_ROOT>\vidrec\ai_post_r180.jpg'),
]:
    im = Image.open(src).convert('RGB')
    im.rotate(180).save(dst, quality=92)
    print('saved', dst, im.size)
