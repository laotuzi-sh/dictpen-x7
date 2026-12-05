import re
p = r"<PROJECT_ROOT>\gc05a2\gc05a2_720p.c"
src = open(p, encoding="utf-8").read()

# 1) set_fmt 内声明 exposure_max（只改第一处）
old_decl = "\ts64 h_blank, vblank_def;"
new_decl = "\ts64 h_blank, vblank_def, exposure_max;"
assert old_decl in src
src = src.replace(old_decl, new_decl, 1)

# 2) set_fmt 内 vblank 更新后同步曝光上限
old = """\t\tvblank_def = mode->vts_def - mode->height;
\t\t__v4l2_ctrl_modify_range(gc05a2->vblank, vblank_def,
\t\t\t\t\t GC05A2_VTS_MAX - mode->height,
\t\t\t\t\t 1, vblank_def);
"""
new = old + """\t\texposure_max = mode->vts_def - 4;
\t\t__v4l2_ctrl_modify_range(gc05a2->exposure, 4,
\t\t\t\t\t exposure_max, 1, mode->exp_def);
"""
assert old in src
src = src.replace(old, new, 1)

open(p, "w", encoding="utf-8").write(src)
print("patched set_fmt, size", len(src))
i = src.index("exposure_max = mode->vts_def - 4")
print(src[i-260:i+180])
