# AGENTS.md — LetGoRunPet 协作规则（v2）

> 规则只保留**能被脚本检查**的部分。推之前跑一次 `python3 scripts/preflight.py`，全绿就能推。
> 项目：LetGoRunPet（SwiftUI，iOS 16.0，Xcode 14.3.1+）
> 分支：`main` = 稳定线，`测试` = 集成分支

---

## 0. 五条规则

1. **推之前** `git pull --rebase origin 测试`；**禁止 `git push -f`**（会冲掉别人的提交）
2. **新文件必须登记**进 `project.pbxproj`，否则等于没参与编译
3. **文件一律 UTF-8**（Windows 下别让编辑器存成 GBK / Big5）
4. **一次提交只做一件事**，提交信息写清验证等级
5. **推之前跑 `python3 scripts/preflight.py`**，全绿再推

违反 1 / 2 / 3 的提交会被打回重做。

---

## 1. 分工

| 角色 | 负责 |
|---|---|
| **Leaves** | 集成、数据层（`ExpStore`）、宠物页、我的页、工程文件 |
| **Yin** | Today（`ContentView` 的目标页）、Focus |
| **Hang** | 地图（`MapView` / `MapModels` / `PlaceSearchService`） |
| **Pun** | 错题本（`Mistake*`） |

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

```
feat|fix|refactor|chore: 一句话说清改了什么 (验证等级)
```

例：
- `feat: 宠物页四套皮肤切换 (L2: build + manual check)`
- `fix: 专注结算改用开始时间 (L3: end-to-end verified)`

推完汇报四样：**改了哪些文件 / 验证等级 / commit hash / 下一步**。

---

## 5. 推之前

```bash
git pull --rebase origin 测试
python3 scripts/preflight.py
git push origin 测试
```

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
