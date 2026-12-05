import re
vp = r"<PROJECT_ROOT>\gc05a2\rk_develop510_gc05a2.c"
up = r"<PROJECT_ROOT>\gc05a2\upstream_gc05a2_full.c"
out = r"<PROJECT_ROOT>\gc05a2\gc05a2_720p.c"
src = open(vp, encoding='utf-8').read()
ul = open(up, encoding='utf-8', errors='replace').read().splitlines()

def parse_cci(lines, start_pat):
    d = {}
    order = []
    i = next(i for i,l in enumerate(lines) if start_pat in l)
    j = i+1
    while j < len(lines) and not lines[j].strip().startswith('};'):
        m = re.search(r'CCI_REG(8|16)\((0x[0-9a-fA-F]+)\)\s*,\s*(0x[0-9a-fA-F]+|[-0-9]+)', lines[j])
        if m:
            addr = int(m.group(2),16); val = int(m.group(3),0) & 0xffff
            if addr not in d: order.append((addr,val))
            d[addr] = val
        j += 1
    return d, order

m2592,_ = parse_cci(ul, 'mode_2592x1944')
m720, order720 = parse_cci(ul, 'mode_1280x720')
diff = {k for k in set(m2592)|set(m720) if m2592.get(k) != m720.get(k)}
print("diff addrs", len(diff))

entries = []
for addr, val in order720:
    if addr not in diff: continue
    if 0x340 <= addr <= 0x34f and val > 0xff:
        entries.append((addr, (val>>8)&0xff))
        entries.append((addr+1, val & 0xff))
    else:
        entries.append((addr, val & 0xff))
print("720 entries", len(entries))
body = "\n".join("\t{0x%04X, 0x%02X}," % (a,v) for a,v in entries)
block = "static const struct regval gc05a2_1280x720_regs[] = {\n" + body + "\n\t{REG_NULL, 0x00},\n};\n\n"

anchor = "static const struct gc05a2_mode supported_modes_2lane[] = {"
assert anchor in src
src = src.replace(anchor, block + anchor, 1)

mode_entry = """	{
		.width = 1280,
		.height = 720,
		.max_fps = {
			.numerator = 10000,
			.denominator = 600000,
		},
		.exp_def = 0x03E8,
		.hts_def = 3616,
		.vts_def = 1032,
		.reg_list = gc05a2_1280x720_regs,
		.global_reg_list = gc05a2_global_regs,
		.mipi_freq_idx = 0,
		.vc[PAD0] = V4L2_MBUS_CSI2_CHANNEL_0,
	},
};
"""
old_tail = """		.mipi_freq_idx = 0,
		.vc[PAD0] = V4L2_MBUS_CSI2_CHANNEL_0,
	},
};
"""
assert old_tail in src
src = src.replace(old_tail, """		.mipi_freq_idx = 0,
		.vc[PAD0] = V4L2_MBUS_CSI2_CHANNEL_0,
	},
""" + mode_entry, 1)

old_write = """		ret = gc05a2_write_array(gc05a2->client, gc05a2->cur_mode->global_reg_list);
		if (ret) {
			v4l2_err(sd, "could not set init registers\\n");
			pm_runtime_put_noidle(&client->dev);
			goto unlock_and_return;
		}
"""
new_write = old_write + """
		if (gc05a2->cur_mode->reg_list) {
			ret = gc05a2_write_array(gc05a2->client, gc05a2->cur_mode->reg_list);
			if (ret) {
				v4l2_err(sd, "could not set mode registers\\n");
				pm_runtime_put_noidle(&client->dev);
				goto unlock_and_return;
			}
		}
"""
assert old_write in src
src = src.replace(old_write, new_write, 1)

open(out, "w", encoding="utf-8").write(src)
print("written", out, len(src))
print("=== generated 720 table ===")
i = src.index("gc05a2_1280x720_regs[]")
print(src[i-40:i+900])
