import re
p = r"<PROJECT_ROOT>\gc05a2\rk_develop510_gc05a2.c"
lines = open(p, encoding='utf-8', errors='replace').read().splitlines()
print("=== regval arrays ===")
for i,l in enumerate(lines):
    if re.search(r'static const struct regval\s+\w+\[\]', l):
        name = re.search(r'regval\s+(\w+)', l).group(1)
        # count until closing "};"
        j = i+1
        cnt = 0
        while j < len(lines) and not lines[j].startswith('};'):
            if '{' in lines[j] and ('0x' in lines[j] or 'REG_NULL' in lines[j]):
                cnt += 1
            j += 1
        print(f"{name}: line {i+1}, entries~{cnt}, end {j+1}")
        print("   first:", lines[i+1].strip()[:80], "|", lines[i+2].strip()[:80])
        print("   last :", lines[j-1].strip()[:80])
print("=== global_reg_list usage ===")
for i,l in enumerate(lines):
    if 'global_reg_list' in l or 'gc05a2_write_regs' in l:
        print(i+1, l.strip()[:110])
