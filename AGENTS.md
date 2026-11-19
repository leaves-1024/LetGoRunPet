# AGENTS.md — Agent 协作规范（LetGoRunPet）

> 本文件是 Agent 每次启动必读的项目规则。违反规则的改动一律视为无效，需回滚。
> 项目：LetGoRunPet（SwiftUI，iOS 16.0，Xcode 14.3.1+）
> 角色：Leaves = 主程 / 集成负责人；Yin = Today/Focus；Hang = Map。
> 协作方式：Leaves 用 Agent 写代码并推 GitHub；队友下载 zip 改自己的文件后发回，Leaves 覆盖验证提交。

---

## 0. 铁律（最高优先级）

1. **只在 Leaves 指定的分支工作**，不许直接改 `main`（除非 Leaves 明确说「在 main 上提交」）。
2. **共享底层 = 只许追加，不许修改**（见 0.1 的三档表）：改已有内容必须 Leaves 点名授权。
3. **一次只改一个文件**（新建文件除外），改完验证再下一个。
4. **合并由 Leaves 独占**：Agent 不许自己 `git merge`，不许 `git push` 到 `main`（除非 Leaves 明确授权）。
5. **改崩了先停下**，不许在烂摊子上继续叠代码。
6. **推之前必 pull**：`git pull --rebase origin 测试`；**禁止 `git push -f`**（会冲掉别人的提交）。
7. **新文件必须登记进 `project.pbxproj`**，否则等于没参与编译（已在 `测试` 上踩过：三个 Swift 文件只躺在磁盘里）。
8. **文件编码统一 UTF-8**。Windows 下务必确认编辑器不会把中文存成 Big5/CP950，
   否则会出现「字符串未闭合 + 乱码」这种必挂编译的提交。

---

## 0.1 三档文件权限（替代原来的"禁区"一刀切）

| 档位 | 文件 | 规则 |
|---|---|---|
| **A 共享底层** | `Theme.swift`、`MockData.swift`、`ContentView.swift` | **可以追加**（append-only，如新增一个 enum、一处入口）；**不许改已有内容**；改已有内容要先在群里说一声 |
| **B 工程配置** | `.xcodeproj/project.pbxproj`、`.gitignore` | 只有 Leaves 改；其他人要加文件，把改动和说明发给 Leaves |
| **C 个人文件** | 各人负责的 View（Yin：Focus/Today；Hang：Map；Pun：错题本） | 自由改，推前先 `pull --rebase` |

**当前例外**：`L10n` 已从 `Theme.swift` 迁到独立的 `ios-code/L10n.swift`（commit `cf7ff7b`），
今后语言/文案相关改动请改 `L10n.swift`，不要再往 `Theme.swift` 里塞。

---

## 1. 提交纪律（验证分级）

### 1.1 什么时候可以提交

每完成一个「可编译、可运行」的最小单元，**立即 commit + push** 到指定分支。

**禁止提交**：编译报错、改到一半、未验证的状态。

### 1.2 验证分级

| 等级 | 适用场景 | 验证动作 | commit 标注 |
|---|---|---|---|
| **L1 编译级** | 只改文案、颜色、间距、注释，不涉及逻辑 | `xcodebuild build` 通过 | `(L1: build pass)` |
| **L2 交互级** | 改了按钮、动画、页面跳转、状态展示 | 编译通过 + 模拟器手动点一遍该功能 | `(L2: build + manual check)` |
| **L3 数据级** | 改了 AppStore、数据模型、加经验/升级逻辑、联网读写 | 编译通过 + 模拟器跑通完整链路 | `(L3: end-to-end verified)` |

### 1.3 有 bug 怎么办

- **L1 编译错误**：不许 commit，修到通过。
- **L2 交互 bug**：不许 commit，修到手动验证通过。
- **L3 数据 bug**：本次引入的修到端到端通过；之前就有的先 `git stash`，报告 Leaves 决定，**不许带着已知数据 bug 继续往下改**。

### 1.4 commit 格式

`feat|fix|refactor|chore|merge: 描述（验证等级）`

示例：
- `feat: PetView tap spring animation (L2: build + manual check)`
- `feat: AppStore completeTask +10exp (L3: end-to-end verified)`

### 1.5 推送后汇报

push 后必须回报：**改了哪些文件 + 验证等级 + commit hash + 分支名**。

---

## 2. 动手前

- 先跑 `git status` + `git branch`，确认工作区干净、在正确分支。
- **声明本次要改哪些文件、预计验证等级**，等 Leaves 确认后再动手。
- 不许顺手「优化」没被要求的文件。

---

## 3. 文件边界

- 一次一个 View 文件（新建文件除外），改完按第 1 节验证通过，再下一个。
- 禁区清单见铁律第 2 条。
- 新建文件（如 `AppStore.swift`）需先声明用途。

---

## 4. 联网与数据方案（分层决策）

### 4.1 核心原则

必须覆盖评分要求的 **Networked function**。按风险和收益分层，不押单一方案：

1. **保底（必做，30 分钟内）**：方案 A，`URLSession` 调免费公开 API。零依赖、不改工程配置、演示一定跑得通。**做完即满足 Networked 评分。**
2. **加分（可选）**：方案 B/C/D 存用户数据，做不成直接砍，不影响交付。

**不要一上来搞 Firebase。** 先方案 A 跑通、提交、push，再考虑 B/C/D。

### 4.2 方案 A：系统框架 + 免费公开 API（保底，必做）

- `URLSession` 调用无需 Key 的公开接口，推荐（选一个，不贪多）：
  - **Open-Meteo**：免费天气，专注页显示「今天 XX°C，适合专注」
  - **Quotable / ZenQuotes**：免费名言，专注结束展示
  - **MapKit**：Hang 地图页本身即联网能力
- 验收标准：模拟器点一下能拿到真实数据并显示，即 L3 通过。
- 用 `.task` 只请求一次，不许放 `body` 里；失败降级本地 Mock。
- **Swift Charts 在 iOS 16 可用**（系统自带，无需额外依赖），统计图表可直接 `import Charts`，部署目标 16.0 不挡路。

### 4.3 方案 B/C/D：BaaS 存储（可选，加分）

**仅在方案 A 已完成并 push、且时间充足时才考虑。**

- **B：Firebase/Firestore**（Spark 免费）：50k 读 / 20k 写 / 1 GiB 每天。成本：SPM 拉包 5–15 分钟、`.xcodeproj`+`Package.resolved` 变更、队友 pull 后需 resolve。
- **C：Supabase**（免费）：500 MB 数据库，有 Swift SDK，但 SDK 较新需磨合。
- **D：Appwrite**（开源）：免费云一周不活跃暂停，机房临时项目注意。
- **E：其他**：满足「免费、无需信用卡、机房能访问」即可，按 4.6 申请。

### 4.4 配额红线（所有方案通用）

- 单次调试循环联网请求 ≤ 100 次。
- 不许死循环请求测试。
- 不许在 `onAppear`/`body` 里高频请求。
- 批量测试先用本地 Mock，确认后再切真实联网。

### 4.5 接入流程

1. Leaves 确认方案（A 必做；B/C/D 可选）。
2. 涉及新增依赖（Firebase/Supabase SDK），**由 Leaves 通过 SPM 添加并确认 `.xcodeproj` 变更**，Agent 不许自行加包后 push。
3. Agent 先本地 Mock 跑通逻辑（L3），再替换真实联网调用。
4. 替换后再做 L3 端到端验证。
5. 报告注明：方案名、免费额度、网络降级处理。

### 4.6 破例申请格式

【方案申请】

要加什么：<库名/服务名>
为什么现有方案不够：<具体痛点>
免费额度/成本：<完全免费？隐藏费用？>
影响面：<是否改 .xcodeproj / 队友 pull 后要做什么>
回退方案：<不 work 时能否 5 分钟内退回本地 Mock 或方案 A>
网络风险：<机房能否稳定访问>

Leaves 点头才准动。批准后由 Leaves 亲自配置并通知全队。

---

## 5. 汇报格式（每轮必须四样，缺一不放行）

1. 改了哪些文件（列表）
2. 验证等级 + 结果（L1/L2/L3，通过 / 报错原文）
3. 是否 commit + push（贴 hash + 分支名）
4. 下一步建议

---

## 6. 分支与集成（Leaves 独占集成权）

- `main` = 可运行主线，只有 Leaves 集成后 push。
- Agent 只推 Leaves 指定的分支，**永远不碰 main**（除非明确授权）。
- **队友不发 Git 提交，发的是改过的 `.swift` 文件**；Leaves 收到后覆盖到本地工程 → 验证 → commit + push。
- Leaves 集成队友文件时：覆盖 → `Cmd+R` 验证 → 跑通才 `git add/commit/push`；跑不通截图发群让队友修。

---

## 7. 回滚与急救

- **未 commit 改崩了**：`git restore .`（或 `git restore <文件>`）回到上次干净点。
- **已 commit 但这次坏了**：`git log --oneline` 找干净 hash → `git reset --hard <hash>`（仅确认不要了才用）。
- **合并出问题**：`git merge --abort` 一键撤回。
- **已 push 的坏提交**：`git revert <hash>` 生成反向提交（不删历史，安全）。
- 急救前先 `git status`；**不确定就停下来问 Leaves**，不许瞎 reset。

---

## 8. 项目评分硬要求（不许漏）

- **Basic UI controls**：按钮、输入框可交互（Yin/Hang 负责）。
- **Multimedia**：至少一个音效/图片/动画（Leaves 用 AVFoundation 或 AudioToolbox）。
- **Navigation**：5 Tab 已满足。
- **Networked function**：方案 A 跑通即满足；B/C/D 为加分。
- **应用对用户有意义**：宠物陪伴 + 专注闭环故事成立。

---

## 9. 急救联系人

任何不确定、报错、冲突、想破例、想换联网方案 → **停下来问 Leaves**，不许自行发挥。
