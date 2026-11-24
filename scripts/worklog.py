"""从 git 全史生成「项目纪事」的事实脊柱。

用法：
    python scripts/worklog.py                 # 打印到 stdout
    python scripts/worklog.py --out 文件路径   # 写入文件

只做事实，不做叙事：
1. 主线时间线（当前分支 HEAD 的提交，按周分组）；
2. 侧枝历史（`--all` 里不在主线上的提交：被改写的旧提交、实验分支、main 独有提交）；
3. 按文件域把每个提交归到模块，再按下面的口径判作者：
   - 账号 `punsky5225-cyber`（Hang）= 就是 Hang 自己做的，不按文件域反推；
   - 账号 `leaves-1024`（Leaves）= 默认他本人，落在 Yin 的模块才标「疑似代提交」，
     落在 Hang 的模块标「导入队友」；
   - 落在共享入口（ContentView / AppRouter / L10n 等）判不出来，记「待确认」。
"""

import argparse
import collections
import datetime
import re
import subprocess
import sys

FIELD = "\x1f"

# 文件域 → (模块名, 推定作者)
DOMAINS = [
    ("地图与错题", "Hang", re.compile(r"(^|/)(Map|Mistake|Place)[A-Za-z]*\.swift$")),
    # 数据层文件是共享的：各自功能的数据各自负责，所以这里不给人，
    # 交给提交信息里的模块标签去判；判不出来就记「待确认」。
    ("数据层", "待确认", re.compile(
        r"(^|/)(ExpStore|ExpRules|EventModels|EnergyStore|EnergyRules|"
        r"AppStore|MockData)\.swift$")),
    ("专注与任务", "Yin", re.compile(
        r"(^|/)(FocusView|WhiteNoisePlayer|CalendarView)\.swift$")),
    ("宠物与皮肤", "Leaves", re.compile(
        r"(^|/)(PetView|PetLines|SkinCatalog|SkinCharacter|SkinPickerView)\.swift$")),
    ("我的页", "Leaves", re.compile(
        r"(^|/)(ProfileView|HeatmapView|GrowthLogView|StatsView|AccountView|AccountStore|"
        r"AppSettingsView|DeleteDataView|GoogleAuthService|Theme|CardSurface)\.swift$")),
    ("工程与 CI", "Leaves", re.compile(r"^(scripts/|\.github/|\.gitattributes|\.gitignore|LetGoRunPet\.xcodeproj/)")),
    ("文档与素材", "Leaves", re.compile(r"^(docs/|README\.md|AGENTS\.md|Resources/|LetGoRunPet/Assets\.xcassets/)")),
    ("共享入口", "待确认", re.compile(r"(^|/)(ContentView|AppRouter|LetGoRunPetApp|L10n|PageSnapshot|Info\.plist)")),
]

# 归属判定用的模块名（和上面的 DOMAINS 对齐）
YIN_DOMAINS = {"专注与任务"}
HANG_DOMAINS = {"地图与错题"}
UNSURE_DOMAINS = {"数据层", "其它"}

# 提交信息里的模块标签比文件域更可信：一条提交常常同时动到别人的文件
# （例如「feat(宠物页): 名字可自定义」也改了 MockData），只看文件域会把归属判错。
TAG_RULES = [
    (re.compile(r"(宠物页|伙伴页|皮肤|Pet)"), "宠物与皮肤", "Leaves"),
    (re.compile(r"(我的页|热力图|成长日志|账号页|设置页|统计)"), "我的页", "Leaves"),
    (re.compile(r"(工程|CI|工作流)"), "工程与 CI", "Leaves"),
    (re.compile(r"(文档|README|素材)"), "文档与素材", "Leaves"),
    (re.compile(r"(地图|错题|Map|Mistake)"), "地图与错题", "Hang"),
    # Yin 的领域是「专注 + 任务」；数据层文件是共享的，看标签落在谁的页面上
    (re.compile(r"(今日|Today|任务|目标页)"), "专注与任务", "Yin"),
    (re.compile(r"(专注|Focus|番茄)"), "专注与任务", "Yin"),
    # 「数据」类提交分不清是谁的功能数据，留给文件域 / 人工确认表
    (re.compile(r"(数据|ExpStore|事件表|账本|经验|活力|防刷)"), "数据层", "待确认"),
]


def tag_of(subject):
    """从提交信息里读模块标签，返回 (模块, 该模块的负责人) 或 (None, None)。"""
    for pattern, module, owner in TAG_RULES:
        if pattern.search(subject):
            return module, owner
    return None, None


# 人工确认过的作者，按提交 hash 前 7 位。优先级最高，用来纠正按模块推断的误判。
# 只放有硬证据的（改的是整个项目骨架 / 删页面改 pbxproj / 修编码事故这种事，
# 不可能是「别人写好、Leaves 只是提交」）。
AUTHOR_OVERRIDES = {
    "b11a3c5": "Leaves",   # 六个 Tab 骨架 + MockData + Theme + PetView，一人搭的架子
    "928782a": "Leaves",   # 删 TodayView、改 pbxproj，集成决策
    "7a37494": "Leaves",   # 回滚 5 个编码损坏文件，修事故
    "64801ff": "Leaves",   # 目标页并入今日页单 Tab，Tab 回到 5 个（集成决策）
    "219211b": "Leaves",   # 去掉目标页分段切换（集成决策）
    # 这三条「数据」提交，Leaves 本人确认是他写的（数据模型部分）
    "5ab956f": "Leaves",   # 完成与专注记录、快乐值、防刷
    "11734b3": "Leaves",   # 事件模型与经验规则骨架
    "d0ad8de": "Leaves",   # 事件表 + 经验账本 + 原子落盘
}


def run(*args):
    result = subprocess.run(args, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if result.returncode != 0:
        sys.stderr.write(result.stderr)
        raise SystemExit(result.returncode)
    return result.stdout


def load_commits(*rev_args):
    """返回 [{hash,date,author,subject,files}]，按时间升序。"""
    raw = run("git", "log", *rev_args, "--reverse", "--date=short",
              "--format=%H{0}%ad{0}%an{0}%s".format(FIELD), "--name-only")

    commits, current = [], None
    for line in raw.splitlines():
        if FIELD in line:
            parts = line.split(FIELD)
            if len(parts) != 4:
                continue
            sha, date, author, subject = parts
            current = {"hash": sha, "date": date, "author": author, "subject": subject, "files": []}
            commits.append(current)
        elif line.strip() and current is not None:
            current["files"].append(line.strip())
    return commits


def classify(files):
    """返回 (模块 Counter, 作者 Counter)。"""
    modules, authors = collections.Counter(), collections.Counter()
    for path in files:
        for name, owner, pattern in DOMAINS:
            if pattern.search(path):
                modules[name] += 1
                authors[owner] += 1
                break
        else:
            modules["其它"] += 1
    return modules, authors


def file_owner(path):
    """这个文件归谁的页面。只用来标「地盘」，不代表改动归属。"""
    for name, owner, pattern in DOMAINS:
        if pattern.search(path):
            return name, owner
    return "其它", "待确认"


def file_table(rows):
    """按文件统计：首次提交者 + 被谁各改了多少次。

    为什么要分开算：文件归谁是一回事，谁真的动了手是另一回事。
    例如 Yin 的专注页，Hang 可能帮他改过一版——那次改动记 Hang，不记 Yin。
    """
    stats = {}
    for r in rows:                      # rows 已按时间升序
        for path in r["files"]:
            if not path.endswith(".swift"):
                continue
            entry = stats.get(path)
            if entry is None:
                entry = {"creator": r["owner"], "first": r["date"],
                         "by": collections.Counter()}
                stats[path] = entry
            entry["by"][r["owner"]] += 1
    return stats


def describe(commit):
    modules, _ = classify(commit["files"])
    file_module = modules.most_common(1)[0][0] if modules else "其它"

    # 提交信息里的模块标签优先：它比「改了哪些文件」更接近作者意图
    tag_module, tag_owner = tag_of(commit["subject"])
    module = tag_module or file_module

    account = "Leaves" if "leaves" in commit["author"] else "Hang"

    # 人工确认表优先：有硬证据的那些不再靠推断
    override = AUTHOR_OVERRIDES.get(commit["hash"][:7])
    if override:
        return module, override, account, "人工确认"

    # 只改脚本 / 文档的提交，模块就按文件域算——提交信息里顺口提到「今日页」不算改页面
    if file_module in {"工程与 CI", "文档与素材"}:
        owner = "Hang" if account == "Hang" else "Leaves"
        return file_module, owner, account, ""

    # 团队约定（2026-11-24 确认）：
    # 队友用自己的账号提交 = 就是他自己做的，不按文件域反推；
    # 只有 Leaves 的账号才可能出现代提交，而且只有 Yin 的代码会由他代交。
    if account == "Hang":
        return module, "Hang", account, ""

    if tag_owner:
        if tag_owner == "Leaves":
            return module, "Leaves", account, ""
        if tag_owner == "Yin":
            return module, "Yin", account, "疑似代提交"
        if tag_owner == "Hang":
            return module, "Hang", account, "导入队友"
        # 「数据」类标签：分不清是谁那部分功能的数据，等人确认
        return module, "待确认", account, "待确认"

    # 提交信息没写模块（早期英文 / 无前缀的提交），退回文件域。
    if file_module in YIN_DOMAINS:
        return module, "Yin", account, "疑似代提交"
    if file_module in HANG_DOMAINS:
        return module, "Hang", account, "导入队友"
    if file_module in UNSURE_DOMAINS:
        return module, "待确认", account, "待确认"
    # 共享入口（ContentView / AppRouter / L10n …）已确认都是 Leaves 整合时改的
    return module, "Leaves", account, ""


def week_of(date_text):
    day = datetime.date.fromisoformat(date_text)
    return (day - datetime.timedelta(days=day.weekday())).isoformat()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out")
    args = parser.parse_args()

    mainline = load_commits("HEAD")
    extra = load_commits("--all", "--not", "HEAD")

    out = []
    out.append("# 事实脊柱（由 scripts/worklog.py 生成，请勿手改）\n")
    out.append(f"- 主线提交（当前分支 HEAD）：**{len(mainline)}**，"
               f"{mainline[0]['date']} → {mainline[-1]['date']}")
    out.append(f"- 不在此主线上的历史（被改写的旧提交 / 实验分支 / main 独有）：**{len(extra)}**")
    accounts = collections.Counter(c["author"] for c in mainline)
    out.append(f"- 主线账号分布：{', '.join(f'{k} {v}' for k, v in accounts.most_common())}\n")

    rows = []
    for commit in mainline:
        module, owner, account, flag = describe(commit)
        rows.append(dict(**commit, module=module, owner=owner, account=account, flag=flag))

    by_week = collections.Counter(week_of(r["date"]) for r in rows)
    out.append("## 主线：按周提交量\n")
    out.append("| 周起始 | 提交数 |")
    out.append("|---|---|")
    for week, count in sorted(by_week.items()):
        out.append(f"| {week} | {count} |")

    # ---- 按文件：谁的地盘 vs 谁动的手 ----
    files = file_table(rows)
    out.append("\n## 按文件：地盘归谁、被谁改了多少次\n")
    out.append("**「地盘」和「改动」是两件事。** 地盘是文件属于谁的页面；")
    out.append("改动是这条提交记在谁头上（Hang 帮队友优化的那次记 Hang，代交的记原作者）。\n")
    out.append("| 文件 | 地盘 | 首次提交者 | Leaves | Hang | Yin | 待确认 |")
    out.append("|---|---|---|---|---|---|---|")
    for path, entry in sorted(files.items(), key=lambda kv: kv[0]):
        name, owner = file_owner(path)
        by = entry["by"]
        out.append(f"| `{path}` | {name}（{owner}） | {entry['creator']} | "
                   f"{by.get('Leaves', 0)} | {by.get('Hang', 0)} | {by.get('Yin', 0)} | "
                   f"{by.get('待确认', 0)} |")

    # 谁改过别人的文件：这才是「帮别人优化」或「代交」的证据
    crossed = collections.defaultdict(list)
    for path, entry in files.items():
        name, owner = file_owner(path)
        for author, count in entry["by"].items():
            if author in ("待确认", owner):
                continue
            crossed[(author, owner)].append((path, count))
    out.append("\n### 跨了地盘的改动（谁改了别人的文件）\n")
    if crossed:
        out.append("| 改的人 | 文件的地盘 | 文件（次数） |")
        out.append("|---|---|---|")
        for (author, owner), items in sorted(crossed.items()):
            listing = "、".join(f"`{p}`×{c}" for p, c in sorted(items, key=lambda x: -x[1])[:4])
            out.append(f"| {author} | {owner} | {listing} |")
    else:
        out.append("没有。")

    for title, counter in [
        ("主线：模块分布", collections.Counter(r["module"] for r in rows)),
        ("主线：作者", collections.Counter(r["owner"] for r in rows)),
    ]:
        out.append(f"\n## {title}\n")
        out.append("| 名称 | 提交数 |")
        out.append("|---|---|")
        for name, count in counter.most_common():
            out.append(f"| {name} | {count} |")

    suspect = [r for r in rows if r["flag"] == "疑似代提交"]
    out.append(f"\n## 疑似代提交（Leaves 的账号提交了 Yin 的模块）：{len(suspect)} 条\n")
    out.append("Hang 用自己的账号提交，一律记他本人；只有 `leaves-1024` 的提交会出现代交。\n")
    out.append("| 日期 | 账号 | 作者 | 模块 | 提交信息 |")
    out.append("|---|---|---|---|---|")
    for r in suspect:
        out.append(f"| {r['date']} | {r['account']} | {r['owner']} | {r['module']} | {r['subject'][:42]} |")

    imported = [r for r in rows if r["flag"] == "导入队友"]
    out.append(f"\n## 导入队友（Leaves 的账号提交了 Hang 的模块）：{len(imported)} 条\n")
    out.append("这些多半是「导入 / 整合队友 Map 与错题本」，作者记 Hang，不算代提交。\n")
    out.append("| 日期 | 账号 | 作者 | 模块 | 提交信息 |")
    out.append("|---|---|---|---|---|")
    for r in imported:
        out.append(f"| {r['date']} | {r['account']} | {r['owner']} | {r['module']} | {r['subject'][:42]} |")

    unknown = [r for r in rows if r["owner"] == "待确认"]
    out.append(f"\n## 待确认作者：{len(unknown)} 条\n")
    out.append("Leaves 的账号改到了共享入口（ContentView / AppRouter / L10n 等），模块归属判不出来。\n")
    out.append("| 日期 | 账号 | 模块 | 提交信息 | 涉及文件 |")
    out.append("|---|---|---|---|---|")
    for r in unknown:
        files = ", ".join(r["files"][:2])
        out.append(f"| {r['date']} | {r['account']} | {r['module']} | {r['subject'][:32]} | {files[:56]} |")

    out.append("\n## 主线全量时间线\n")
    out.append("| 日期 | 周 | 账号 | 作者 | 模块 | 标记 | 提交 | 文件数 |")
    out.append("|---|---|---|---|---|---|---|---|")
    for r in rows:
        out.append(f"| {r['date']} | {week_of(r['date'])} | {r['account']} | {r['owner']} | "
                   f"{r['module']} | {r['flag']} | {r['subject'][:44]} | {len(r['files'])} |")

    out.append(f"\n## 侧枝历史（{len(extra)} 条，不在当前主线上）\n")
    out.append("包含被 force-push 改写的旧提交、已删除的实验分支、以及只在 main 上的提交。")
    out.append("归叙事时只用来说明「有没有被丢弃的成果」，不并入主线统计。\n")
    out.append("| 日期 | 账号 | 提交信息 |")
    out.append("|---|---|---|")
    for c in extra:
        out.append(f"| {c['date']} | {c['author']} | {c['subject'][:64]} |")

    text = "\n".join(out) + "\n"
    if args.out:
        with open(args.out, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(text)
        print(f"写入 {args.out}（主线 {len(mainline)} 条，侧枝 {len(extra)} 条）")
    else:
        print(text)


if __name__ == "__main__":
    main()
