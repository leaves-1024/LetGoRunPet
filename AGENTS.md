# AGENTS.md — LetGoRunPet 协作规则（v2）

> 规则只保留**能被脚本检查**的部分。推之前跑一次 `python3 scripts/preflight.py`，全绿就能推。
> 项目：LetGoRunPet（SwiftUI，iOS 16.0，Xcode 14.3.1+）
> 分支：`main` = 稳定线，`测试` = 集成分支

---

## 0. 六条规则

1. **推之前** `git pull --rebase origin 测试`；**禁止 `git push -f`**（会冲掉别人的提交）
2. **新文件必须登记**进 `project.pbxproj`，否则等于没参与编译
3. **文件一律 UTF-8**（Windows 下别让编辑器存成 GBK / Big5）
4. **一次提交只做一件事**，提交信息写清验证等级
5. **推之前跑 `python3 scripts/preflight.py`**，全绿再推
6. **代提交必须署名原作者**：别人通过聊天工具（WhatsApp / 微信 / 邮件）交付的代码，
   由 Leaves 提交时写成 `feat(Today): Yin — 重做今日页卡片布局（L2: 未编译）`；
   **一条提交只装一个人的改动，不许混**。

违反 1 / 2 / 3 / 6 的提交会被打回重做。

### 为什么第 6 条必须写进规则

GitHub 上只有两个账号（`leaves-1024`、`punsky5225-cyber`），实际干活的是三个人（Leaves / Hang / Yin），Yin 的代码通过 WhatsApp 交付、由 Leaves 代提交。如果代提交不署名：

- `git log` 查不到「这段代码是谁写的」，出问题只能去翻聊天记录
- 回滚粒度变成「一批人一起回滚」，而不是「回滚 Yin 的今日页」
- 提交信息只能写成 `Add files via upload` 这种零信息

所以代提交的信息必须包含三样：**模块、原作者、验证等级**。

### 谁需要署名

| 账号 | 作者 | 要不要在提交信息里写名字 |
|---|---|---|
| `punsky5225-cyber` | **Hang** | 不用。他自己账号交的都是他自己的活，**不要按模块反推** |
| `leaves-1024`，改的是 Leaves 的模块 | Leaves | 不用 |
| `leaves-1024`，改的是 **Yin** 的模块 | Yin | **必须**写成 `feat(Today): Yin — …` |
| `leaves-1024`，改的是 **Hang** 的模块（整包导入队友代码） | Hang | 建议写 `feat(地图+错题本): Hang — …` |

---

## 1. 分工

| 角色 | 负责 |
|---|---|
| **Leaves** | 集成、宠物页、我的页、数据模型（事件表 / 经验账本 / 活力值）、工程文件、发布 |
| **Yin** | **专注 + 任务**（`FocusView`、今日页） |
| **Hang** | 地图（`MapView` / `MapModels` / `PlaceSearchService`）、错题本（`Mistake*`） |

> **数据层文件是共享的**（`ExpStore` / `EventModels` / `EnergyStore` / `ExpRules`）：
> 各自功能的数据各自负责，不整块归某一个人。
> **Hang 用自己的账号提交，一律记他本人**，不要按模块反推（2026-11-24 确认）。

三个人只有两个 GitHub 账号：Yin 的代码由 Leaves 代提交（见第 6 条）。

`main` 只有 Leaves 能推。其他人在 `测试` 上工作。

---

## 2. 共享文件：不禁止，但要打招呼

`Theme.swift`、`ContentView.swift`、`MockData.swift`、`project.pbxproj`、`.gitignore`

- 动手前在群里说一声，提交信息里注明「改了共享文件」
- 改完 @ 负责人
- 不是"禁区"，是"容易影响别人，所以先沟通"

约定：
- `Theme.swift` 只放配色与字体，**本地化放 `ios-code/L10n.swift`**
- `project.pbxproj` 改坏了 Xcode 打不开，不确定就先问

---

## 3. 验证分级

| 等级 | 适用 | 验证动作 | 标注 |
|---|---|---|---|
| **L1** | 文案、颜色、间距、注释 | 编译通过 | `(L1: build pass)` |
| **L2** | 按钮、动画、跳转、状态展示 | 编译 + 模拟器点一遍 | `(L2: build + manual check)` |
| **L3** | 数据模型、经验逻辑、联网读写 | 编译 + 完整链路跑通 | `(L3: end-to-end verified)` |

**不许提交**：编译不过、改到一半、已知数据错误没修。

---

## 4. 提交信息

固定一种格式，只写**改了什么**：

```
type(模块): 一句话说清改了什么（验证等级：状态）
```

| 段 | 写什么 | 例 |
|---|---|---|
| `type` | 只能是这几个 | `feat` `fix` `refactor` `chore` `docs` `ci` `revert` |
| `(模块)` | 改的是哪一页 / 哪一块，没把握可不写 | `(热力图)` `(宠物页)` `(工程)` |
| 一句话 | 动词开头，说结果。**不写动机、不写背景、不写「因为…」** | `图例只留刻度，洞察压成一句事实` |
| 验证等级 | 见第 3 节；没编译就写 `未编译` | `L1: 未编译，preflight 全绿` |

对照：

| 别这样写 | 这样写 |
|---|---|
| `Add files via upload` | `feat(Today): Yin — 重做今日页卡片布局（L2: 未编译）` |
| `fix: 修了一些问题` | `fix(专注): 结算改用开始时间（L3: 未编译）` |
| `chore: 删除 TodayView、目标页持久化、修文案` | 拆三条，一条一件事 |
| `feat: 改了卡片，因为用户说文字太多` | `feat(我的页): 设置行去掉右侧旁白（L1: 未编译）` |

代提交必须署名原作者：`feat(Today): Yin — …`

推完汇报四样：**改了哪些文件 / 验证等级 / commit hash / 下一步**。

---

## 5. 推之前

```bash
git pull --rebase origin 测试
python3 scripts/preflight.py
git push origin 测试
```

**自动检查在 CI 上，不用装任何东西**：每次 push 到 `测试` / `main` / `实验/**`，GitHub Actions 会跑一遍 `preflight.py`（`.github/workflows/build.yml`），结果在仓库页面的 Actions 里看。

本地 hook 不挂——Git 的 hook 不能随仓库分发，谁不装谁就没有，装了也不代表队友装了，不如统一看 CI。

`preflight.py` 会检查：

| 检查 | 抓什么 |
|---|---|
| 乱码 / 非法编码 | 中文被存成 GBK/Big5（之前的重大事故） |
| 字符串闭合 | 跨行漏写引号（会编译失败） |
| 括号平衡 | 少写或多写 `{}` `()` `[]` |
| 工程登记 | 新文件没加进 `pbxproj` |
| 换行符 | 混入 CRLF（会让 diff 变成整份文件） |
| 类型重名 | 两个文件定义了同名结构体 |

---

## 6. 出问题怎么办

| 情况 | 做法 |
|---|---|
| rebase 冲突 | `git rebase --abort`，把冲突文件列表发群里，**别自己覆盖** |
| preflight 报乱码 | 用 VS Code 另存为 UTF-8，重新提交 |
| preflight 报未登记 | 把文件路径发给 Leaves，由他改 `pbxproj` |
| push 被拒 | 只是没拉最新：`git pull --rebase origin 测试` 再推 |
| 已推的坏提交 | `git revert <hash>`，**不要 `reset --hard`** |
| 本地改崩了 | `git restore .`（未提交时） |

---

## 7. 依赖与联网

- 优先用系统框架 + 免费公开 API（`URLSession` + Open-Meteo / ZenQuotes / MapKit）
- 要加第三方 SDK（Firebase / Supabase 等）先在群里申请：库名、免费额度、影响面、回退方案
- 由 Leaves 统一加包并确认 `.xcodeproj` 变更

---

## 8. 评分要点（别漏）

- **Basic UI controls**：按钮、输入框可交互
- **Multimedia**：至少一个音效 / 图片 / 动画
- **Navigation**：5 个 Tab
- **Networked function**：地图 + 公开 API
- **应用对用户有意义**：宠物陪伴 + 专注闭环

---

## 9. 实验分支

不确定的改动不要直接进 `测试`，开一条 `实验/xxx`，并写一份说明文档（参考 `docs/实验-动森视觉.md`）。

| 分支 | 内容 | 说明文档 |
|---|---|---|
| `实验/自定义宠物` | 宠物自定义部件 | — |
| `实验/动森视觉` | 动森风天空背景、卡片投影、宠物待机动效 | `docs/实验-动森视觉.md` |

为什么：视觉与动效好不好只能靠眼睛判断，脚本查不出来；混进集成分支后，合 `main` 时说不清哪部分验证过。
