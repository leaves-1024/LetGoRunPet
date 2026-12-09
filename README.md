<div align="center">

<picture>
  <source srcset="docs/cat-happy.webp" type="image/webp">
  <img src="docs/cat-happy.gif" alt="橘猫伙伴" width="104" height="104">
</picture>

# LetGoRunPet

考试周的学习闭环，加一只不评判你的宠物。

![iOS](https://img.shields.io/badge/iOS-16.0%2B-000000?style=flat-square&logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5.0-F05138?style=flat-square&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-declarative-1E90FF?style=flat-square)
![Xcode](https://img.shields.io/badge/Xcode-14.3.1%2B-147EFB?style=flat-square&logo=xcode&logoColor=white)
![Dependencies](https://img.shields.io/badge/第三方依赖-0-3ddc84?style=flat-square)

[English](./README.en.md) · **简体中文**

[它解决什么](#它解决什么) · [界面](#界面) · [下载与运行](#下载与运行) · [怎么算的](#怎么算的) · [目录结构](#目录结构) · [路线](#路线) · [已知限制](#已知限制) · [素材与授权](#素材与授权) · [文档](#文档) · [分支与团队](#分支与团队)

</div>

## 它解决什么

学生卡住的通常是三件事：开始不了、坚持不住、看不到成果。

| 路线 | 做法 |
|---|---|
| 无任务直接专注 | 打开就是计时器，不用先建任务 |
| 任务行一键专注 | 任务行上的 ▶ 直接进专注，自动绑定 |
| 错题生成复习 | 存错题 → 排 1/3/7/14 日复习 → 自动进今天 |

宠物只陪伴，不评判：不死亡、不生病，断签只等待。白天精神，深夜会困，第二天自己恢复。

## 界面

五个 Tab，从上到下：

| Tab | 里面有什么 |
|---|---|
| 今天 | 任务增删改、科目筛选、行内快速输入、日历入口 |
| 专注 | 番茄钟、暂停与跳过休息、白噪音、离开页面自动结算 |
| 地点 | 地图与定位、地点搜索、收藏、路线、地点备注 |
| 伙伴 | 皮肤与自定义、待机动画、摸头反应、台词、等级与活力 |
| 我的 | 本周统计、专注热力图、成长日志、设置、账号、导入导出、本机备份与删除数据 |

<table>
  <tr>
    <td><img src="docs/shot-today.webp" width="180" alt="今天"></td>
    <td><img src="docs/shot-focus.webp" width="180" alt="专注"></td>
    <td><img src="docs/shot-pet.webp" width="180" alt="伙伴"></td>
    <td><img src="docs/shot-me.webp" width="180" alt="我的"></td>
  </tr>
  <tr align="center">
    <td>今天</td><td>专注</td><td>伙伴</td><td>我的</td>
  </tr>
</table>

仓库带四套内置皮肤（橘猫、灰模、金发、芙莉莲）。自定义皮肤可以存好几套：网格末尾「＋新建」，每套自己命名、传三张同画布图（身体 / 常态头 / 点击头），传完能调大小和上下位置：

<table>
  <tr>
    <td><img src="docs/shot-skins.webp" width="220" alt="皮肤列表"></td>
    <td><img src="docs/shot-customize.webp" width="220" alt="自定义皮肤面板"></td>
    <td><img src="docs/shot-custom.webp" width="220" alt="自定义皮肤效果"></td>
  </tr>
  <tr align="center">
    <td>四套内置 + 自己加的</td><td>传图、调大小和位置</td><td>切成自定义</td>
  </tr>
</table>

> 截图由 CI 生成（Actions 手动触发，`tour` 拍全部页面）；皮肤列表包含四套内置皮肤和自定义皮肤。三套角色包素材版权归原作者，按个人非商业许可使用。

## 下载与运行

不需要账号、后端或第三方 SDK。

| 项 | 要求 |
|---|---|
| 系统 | macOS（装 Xcode 即可） |
| Xcode | 14.3.1 或更新 |
| 部署目标 | iOS 16.0+ |
| 设备 | iPhone 模拟器即可，真机也行 |

### 1. 拿到代码

仓库是公开的，直接 clone 即可；也可以在首页点 `Code → Download ZIP`。

```bash
git clone https://github.com/leaves-1024/LetGoRunPet.git
cd LetGoRunPet
```

### 2. 打开工程并运行

```bash
open LetGoRunPet.xcodeproj
```

选 scheme `LetGoRunPet`，任意 iPhone 模拟器，`⌘R`。模拟器不需要签名；装真机要在 `Signing & Capabilities` 选自己的 Team，并换一个自己的 Bundle Identifier。

### 3. 跑一遍完整闭环

1. 在「今天」点「开始专注」，或者先加一条任务再点行上的 ▶
2. 专注结束结算经验，宠物升级
3. 切到「伙伴」看等级和活力，切到「我的」看本周统计
4. 想试错题本：今天页右上角进入，拍照或从相册选一张

「地点」页在模拟器里不显示香港是正常的：模拟器默认在 Cupertino，在 `Features → Location → Custom Location` 填 `22.3193, 114.1694` 即可。

| 编译不过 | 原因 |
|---|---|
| 工程打不开 / 格式报错 | Xcode 低于 14.3.1 |
| 真机签名失败 | 没选 Team，或 Bundle ID 冲突 |
| 「地点」页定位在国外 | 模拟器默认在 Cupertino |
| Google 登录失败 | 需要联网和有效的 OAuth 客户端；不影响本机功能 |

## 怎么算的

经验由账本现场派生，等级与经验不会对不上：

- 每条专注、每次完成目标、每次复习都是账本里的一条记录，只增不改
- 等级与当前经验由总经验现算，规则集中在 `ExpRules.swift`
- 规则都是纯函数，附带自检用例

| 项 | 规则 |
|---|---|
| 专注换经验 | 1 分钟 = 1 exp；前 5 分钟热身不计；每天上限 300 分钟 |
| 完成目标 | 用今日额度 1:1 核销，额度不够照常完成但不发经验 |
| 复习经验 | 按轮次 2 / 3 / 4 / 5 exp |
| 等级曲线 | `round((30 × L^1.2 + 10) / 10) × 10`，L1 需要 40 exp |
| 活力基线 | 白天 60、22:00–06:00 为 25；专注把活力推高，之后自然回落 |
| 活力倍率 | 80–100 → ×1.2；40–79 → ×1.0；20–39 → ×0.8 |

## 目录结构

```
LetGoRunPet.xcodeproj   工程文件
LetGoRunPet/            Assets、Info.plist、默认灰模 PNG
Resources/Skins/        四套内置皮肤（橘猫 / 灰模 / 金发 / 芙莉莲）的 character.json 与素材；自定义皮肤在沙盒里
ios-code/               全部 Swift 源码
  ├─ ExpStore / ExpRules       事件表 + 经验账本 + 规则
  ├─ EnergyRules / EnergyStore 活力值
  ├─ ContentView / FocusView   今天与专注
  ├─ Map* / Place*             地图与地点
  ├─ Mistake*                  错题本
  ├─ Pet* / Skin*              宠物、皮肤、台词
  └─ ProfileView / Heatmap / GrowthLog  我的页
scripts/preflight.py    提交前静态检查
docs/                   产品与需求文档、数据模型、界面截图
```

## 路线

- [x] 今日页任务与专注闭环
- [x] 经验账本、等级派生、防刷上限
- [x] 错题本与 1/3/7/14 日复习排程
- [x] 地图、地点搜索、收藏与路线
- [x] 宠物皮肤（四套内置 + 自定义）、待机动画、台词、活力状态
- [x] 我的页统计、热力图、成长日志
- [x] 本机档案与 Google 登录
- [x] 中英双语（界面文案走 `L10n` 词表，设置里可切换）
- [x] 收藏地点并入「删除我的数据」
- [ ] 真机截图与演示 GIF

## 已知限制

| 限制 | 说明 |
|---|---|
| Google 登录 | 可选。OAuth 客户端已在 `GoogleAuthService.swift` 与 `Info.plist` 的 URL scheme 里配好；登录失败或离线时仍可用本机档案，CI 不验证登录流程 |
| 双语 | 界面文案走 `L10n` 词表，设置里可切换中/英/繁；个别弹窗文案仍是中文 |
| 深色模式 | 只有浅色配色。`Theme.swift` 里的四套主题都是浅色，系统切深色时界面不跟着变 |
| 自定义皮肤 | 只吃三张图（身体 / 常态头 / 点击头），没有眨眼和被摸表情 |
| 数据只存本机 | 卸载 App 数据就没了。换机请先用「我的 → 导出数据」，在新设备「导入数据」恢复 |
| 本机备份也是本机 | 「我的 → 本机备份」只留 7 份快照在 `Documents/Backups`，救手滑删数据，救不了卸载或换机；卸载时和 `Documents` 一起删 |
| 地图定位 | 模拟器默认位置在 Cupertino，要在 `Features → Location` 里设成香港坐标才会看到附近地点 |
| 编译验证 | 每次推送 GitHub Actions 都会在 macOS 上编译（`.github/workflows/build.yml`）；截图任务要手动触发 |

## 素材与授权

代码可以自由参考，素材的版权归各自作者。

| 素材 | 来源 | 说明 |
|---|---|---|
| `Resources/Skins/cat` | 本项目自制 | 可随仓库使用 |
| `Resources/DefaultPet` | [BUG Clicker](https://github.com/BUG-INVADE/Bug-Clicker-download) 官方灰模 | 只在「自定义皮肤」里当拼接底稿和回落形象，版权归原作者 |
| `Resources/Skins/blonde`、`frieren`、`official` | BUG Clicker 自定义角色包，作者 [**linkiwwi**](https://vgen.co/linkiwwi) | 按作者的个人非商业许可证使用；随仓库分发需保留作者署名 |

> 角色包作者 linkiwwi，许可证为个人非商业用途，公共使用需注明作者，不允许按原样再分发资产文件。随仓库分发时请保留作者署名。
> 本地要用：把 `Resources/Skins/blonde|frieren|official` 放回原位，`SkinCatalog` 会自动扫 `character.json`，不用改代码。

## 文档

- [产品定义与愿景](./docs/LetGoRunPet-产品定义与愿景.md)
- [需求挖掘与痛点分析](./docs/LetGoRunPet-需求挖掘与痛点分析.md)
- [数据模型](./docs/数据模型.md)

## 分支与团队

| 分支 | 用途 |
|---|---|
| `main` | 稳定线，只合入编译验证过的代码 |
| `测试` | 集成分支，日常开发在这里 |

| | 负责 |
|---|---|
| Yin | Today、Focus |
| Hang | 地图与地点、错题本 |
| Leaves | 数据层（事件表 / 经验账本 / 活力值）、工程骨架、Pet、我的页、集成与发布 |

