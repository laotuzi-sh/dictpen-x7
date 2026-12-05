import io, sys

src = r"<PROJECT_ROOT>\boot\dtb_orig.dts"
dst = r"<PROJECT_ROOT>\boot\dtb_venc.dts"
dts = open(src, "r", encoding="utf-8", errors="surrogateescape").read()

marker = "\tiommu@ff36f000 {"
assert dts.count(marker) == 1, "marker count %d" % dts.count(marker)

venc = (
"\trkvenc@ff360000 {\n"
"\t\tcompatible = \"rockchip,rkv-encoder-rk3562\\0rockchip,rkv-encoder-v2\";\n"
"\t\treg = <0x00 0xff360000 0x00 0x6000>;\n"
"\t\tinterrupts = <0x00 0x88 0x04>;\n"
"\t\tinterrupt-names = \"irq_rkvenc\";\n"
"\t\tclocks = <0x02 0x14f 0x02 0x150 0x02 0x14c>;\n"
"\t\tclock-names = \"aclk_vcodec\\0hclk_vcodec\\0clk_core\";\n"
"\t\trockchip,normal-rates = <297000000 0x00 297000000>;\n"
"\t\tresets = <0x02 0x95 0x02 0x96 0x02 0x90>;\n"
"\t\treset-names = \"video_a\\0video_h\\0video_core\";\n"
"\t\tassigned-clocks = <0x02 0x14f 0x02 0x14c>;\n"
"\t\tassigned-clock-rates = <297000000 297000000>;\n"
"\t\tpower-domains = <0x40 0x0a>;\n"
"\t\tiommus = <0x72>;\n"
"\t\trockchip,srv = <0x71>;\n"
"\t\trockchip,taskqueue-node = <0x01>;\n"
"\t\trockchip,resetgroup-node = <0x01>;\n"
"\t\tstatus = \"okay\";\n"
"\t};\n\n"
)

dts = dts.replace(marker, venc + marker, 1)

# 使能 rkvenc 的 iommu 节点
idx = dts.index(marker)
end = dts.index("\n\t};", idx)
block = dts[idx:end]
assert 'status = "disabled";' in block, "iommu status not found"
block = block.replace('status = "disabled";', 'status = "okay";', 1)
dts = dts[:idx] + block + dts[end:]

open(dst, "w", encoding="utf-8", errors="surrogateescape", newline="\n").write(dts)
print("written", dst)
print("rkvenc count:", dts.count("rkvenc@ff360000"))
