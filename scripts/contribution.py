"""从「事实脊柱」生成按人分的贡献概览。

用法：
    python scripts/worklog.py --out docs/项目纪事-事实脊柱.md
    python scripts/contribution.py --out docs/贡献概览.md

只读事实脊柱的表格，不重新跑 git；归属规则与 worklog.py 一致：
- 账号 `punsky5225-cyber`（Hang）= Hang 本人做的；
- 账号 `leaves-1024`（Leaves）= 默认他本人，落在 Yin 的模块才记 Yin（代提交），
  落在 Hang 的模块记 Hang（导入队友）。
"""

import argparse
import collections

MODULE_ORDER = ["宠物与皮肤", "我的页", "工程与 CI", "文档与素材",
                "数据与今日专注", "地图与错题", "共享入口", "其它"]
PEOPLE = ["Leaves", "Yin", "Hang", "待确认"]


def load_rows(spine_path):
    rows = []
    with open(spine_path, encoding="utf-8") as handle:
        for line in handle:
            if not line.startswith("| 2026-"):
                continue
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if len(cells) < 7:
                continue
            rows.append({
                "date": cells[0], "account": cells[2], "owner": cells[3],
                "module": cells[4], "flag": cells[5], "subject": cells[6],
            })
    return rows


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--spine", default="docs/项目纪事-事实脊柱.md")
    parser.add_argument("--out", default="docs/贡献概览.md")
    args = parser.parse_args()

    rows = load_rows(args.spine)
    out = []
    out.append("# 贡献概览（按账号 + 模块归属）\n")
    out.append("> 数据来自 `docs/项目纪事-事实脊柱.md`，由 `scripts/worklog.py` 从 git 全史生成，")
    out.append("> `scripts/contribution.py` 汇总。")
    out.append("> **Hang 用自己的账号提交，一律记他本人**；只有 `leaves-1024` 的提交会出现代交：")
    out.append("> 落在 Yin 的模块记 Yin（代提交），落在 Hang 的模块记 Hang（导入队友）。\n")
    out.append(f"- 统计范围：当前主线的 {len(rows)} 条提交\n")
    out.append("**口径说明**：模块先看提交信息里的 `feat(模块)` 前缀，没有再按改动文件数最多的一侧。")
    out.append("一条提交常常同时动到别人的文件，所以模块计数天然带点偏差——")
    out.append("判断某人到底做了什么，看下面的代表提交比看计数更准。\n")

    for person in PEOPLE:
        subset = [r for r in rows if r["owner"] == person]
        if not subset:
            continue
        out.append(f"## {person}（{len(subset)} 条）\n")
        counts = collections.Counter(r["module"] for r in subset)
        out.append("| 模块 | 提交数 |")
        out.append("|---|---|")
        for module in MODULE_ORDER:
            if counts.get(module):
                out.append(f"| {module} | {counts[module]} |")
        out.append("")

        picked = collections.defaultdict(list)
        for r in subset:
            if len(picked[r["module"]]) < 3:
                picked[r["module"]].append(f"{r['date']} · {r['subject']}")
        out.append("代表提交：\n")
        for module in MODULE_ORDER:
            if picked.get(module):
                out.append(f"- **{module}**")
                for line in picked[module]:
                    out.append(f"  - {line}")
        out.append("")

    with open(args.out, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(out) + "\n")
    print(f"写入 {args.out}（{len(rows)} 条提交）")


if __name__ == "__main__":
    main()
