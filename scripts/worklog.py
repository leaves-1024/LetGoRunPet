"""从 git 全史生成「项目纪事」的事实脊柱。

用法：
    python scripts/worklog.py                 # 打印到 stdout
    python scripts/worklog.py --out 文件路径   # 写入文件

只做事实，不做叙事：
1. 主线时间线（当前分支 HEAD 的提交，按周分组）；
2. 侧枝历史（`--all` 里不在主线上的提交：被改写的旧提交、实验分支、main 独有提交）；
3. 按文件域把每个提交归到模块，并用「账号 + 文件域」推断推定作者。
   账号只是按下提交的人，和文件域不一致的一律标「疑似代提交」，不硬判。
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
    ("数据与今日专注", "Yin", re.compile(
        r"(^|/)(ExpStore|ExpRules|EventModels|EnergyStore|EnergyRules|FocusView|"
        r"WhiteNoisePlayer|AppStore|CalendarView|MockData)\.swift$")),
    ("宠物与皮肤", "Leaves", re.compile(
        r"(^|/)(PetView|PetLines|SkinCatalog|SkinCharacter|SkinPickerView)\.swift$")),
    ("我的页", "Leaves", re.compile(
        r"(^|/)(ProfileView|HeatmapView|GrowthLogView|StatsView|AccountView|AccountStore|"
        r"AppSettingsView|DeleteDataView|GoogleAuthService|Theme|CardSurface)\.swift$")),
    ("工程与 CI", "Leaves", re.compile(r"^(scripts/|\.github/|\.gitattributes|\.gitignore|LetGoRunPet\.xcodeproj/)")),
    ("文档与素材", "Leaves", re.compile(r"^(docs/|README\.md|AGENTS\.md|Resources/|LetGoRunPet/Assets\.xcassets/)")),
    ("共享入口", "待确认", re.compile(r"(^|/)(ContentView|AppRouter|LetGoRunPetApp|L10n|PageSnapshot|Info\.plist)")),
]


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


def describe(commit):
    modules, authors = classify(commit["files"])
    module = modules.most_common(1)[0][0] if modules else "其它"
    owner = authors.most_common(1)[0][0] if authors else "待确认"
    account = "Leaves" if "leaves" in commit["author"] else "Hang"
    flag = ""
    if owner != "待确认" and owner != account:
        flag = "疑似代提交"
    return module, owner, account, flag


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

    for title, counter in [
        ("主线：模块分布", collections.Counter(r["module"] for r in rows)),
        ("主线：推定作者（按文件域，不代表账号）", collections.Counter(r["owner"] for r in rows)),
    ]:
        out.append(f"\n## {title}\n")
        out.append("| 名称 | 提交数 |")
        out.append("|---|---|")
        for name, count in counter.most_common():
            out.append(f"| {name} | {count} |")

    suspect = [r for r in rows if r["flag"]]
    out.append(f"\n## 疑似代提交（账号与文件域不一致）：{len(suspect)} 条\n")
    out.append("账号只是按下提交的人。下面这些提交，改动内容属于别人的模块。\n")
    out.append("| 日期 | 账号 | 推定作者 | 模块 | 提交信息 |")
    out.append("|---|---|---|---|---|")
    for r in suspect:
        out.append(f"| {r['date']} | {r['account']} | {r['owner']} | {r['module']} | {r['subject'][:42]} |")

    unknown = [r for r in rows if r["owner"] == "待确认"]
    out.append(f"\n## 待确认作者：{len(unknown)} 条\n")
    out.append("改动落在共享入口（ContentView / AppRouter / L10n 等），文件域判不出来。\n")
    out.append("| 日期 | 账号 | 模块 | 提交信息 | 涉及文件 |")
    out.append("|---|---|---|---|---|")
    for r in unknown:
        files = ", ".join(r["files"][:2])
        out.append(f"| {r['date']} | {r['account']} | {r['module']} | {r['subject'][:32]} | {files[:56]} |")

    out.append("\n## 主线全量时间线\n")
    out.append("| 日期 | 周 | 账号 | 推定作者 | 模块 | 标记 | 提交 | 文件数 |")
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
