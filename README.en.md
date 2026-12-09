<div align="center">

<picture>
  <source srcset="docs/cat-happy.webp" type="image/webp">
  <img src="docs/cat-happy.gif" alt="Orange tabby companion" width="104" height="104">
</picture>

# LetGoRunPet

A study loop for exam week, with a pet that never judges you.

![iOS](https://img.shields.io/badge/iOS-16.0%2B-000000?style=flat-square&logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5.0-F05138?style=flat-square&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-declarative-1E90FF?style=flat-square)
![Xcode](https://img.shields.io/badge/Xcode-14.3.1%2B-147EFB?style=flat-square&logo=xcode&logoColor=white)
![Dependencies](https://img.shields.io/badge/dependencies-0-3ddc84?style=flat-square)

**English** · [简体中文](./README.md)

[What it solves](#what-it-solves) · [Screens](#screens) · [Quick start](#quick-start) · [How it is calculated](#how-it-is-calculated) · [Project layout](#project-layout) · [Roadmap](#roadmap) · [Known limitations](#known-limitations) · [Assets and licensing](#assets-and-licensing) · [Docs](#docs) · [Branches and team](#branches-and-team)

</div>

## What it solves

Students are usually blocked by three things: starting, keeping going, and seeing results.

| Path | How |
|---|---|
| Focus without a task | Open the app and the timer is there; no setup needed |
| One-tap focus from a task | ▶ on the task row jumps into focus and binds the task |
| Mistakes become reviews | Save a mistake → schedule reviews on days 1/3/7/14 → they appear today |

The pet only keeps you company, it does not judge: it never dies, never gets sick, and when you skip days it just waits. Awake in the day, sleepy late at night, back to normal the next day.

## Screens

Five tabs, in order:

| Tab | What is inside |
|---|---|
| Today | Add / edit / delete tasks, subject filter, inline quick input, calendar entry |
| Focus | Pomodoro, pause and skip break, white noise, auto-settle on leaving the page |
| Places | Map and location, place search, favourites, routes, place notes |
| Pet | Skins and custom skins, idle animation, head-rub reaction, lines, level and energy |
| Me | Weekly stats, focus heatmap, growth log, settings, account, export / import, on-device backup, delete data |

<table>
  <tr>
    <td><img src="docs/shot-today.webp" width="180" alt="Today"></td>
    <td><img src="docs/shot-focus.webp" width="180" alt="Focus"></td>
    <td><img src="docs/shot-pet.webp" width="180" alt="Pet"></td>
    <td><img src="docs/shot-me.webp" width="180" alt="Me"></td>
  </tr>
  <tr align="center">
    <td>Today</td><td>Focus</td><td>Pet</td><td>Me</td>
  </tr>
</table>

The repository ships four built-in skins (tabby, grey model, blonde, Frieren) and supports any number of custom skins: the last cell in the grid is "＋ New". Each skin has its own name and three images (body / normal head / pressed head, same canvas), and can be scaled and shifted vertically:

<table>
  <tr>
    <td><img src="docs/shot-skins.webp" width="220" alt="Skin list"></td>
    <td><img src="docs/shot-customize.webp" width="220" alt="Custom skin panel"></td>
    <td><img src="docs/shot-custom.webp" width="220" alt="Custom skin in use"></td>
  </tr>
  <tr align="center">
    <td>Four built-in + your own</td><td>Upload images, adjust size and position</td><td>Switch to the custom skin</td>
  </tr>
</table>

> Screenshots come from CI (Actions, manual trigger; `tour` captures every page). The skin picker shows the four built-in skins plus custom skins. The three character packs belong to their author and are used under a personal, non-commercial licence.

## Quick start

No account, no backend, no third-party SDK.

| Item | Requirement |
|---|---|
| OS | macOS with Xcode |
| Xcode | 14.3.1 or newer |
| Deployment target | iOS 16.0+ |
| Device | iPhone simulator is enough; a real device works too |

### 1. Get the code

The repository is public; just clone it, or use `Code → Download ZIP` on the repository page.

```bash
git clone https://github.com/leaves-1024/LetGoRunPet.git
cd LetGoRunPet
```

### 2. Open and run

```bash
open LetGoRunPet.xcodeproj
```

Select the `LetGoRunPet` scheme, any iPhone simulator, then `⌘R`. The simulator needs no signing; for a real device pick your Team in `Signing & Capabilities` and use your own Bundle Identifier.

### 3. Walk the full loop

1. On Today, tap "Start focus", or add a task and tap ▶ on its row
2. When the session ends, experience is settled and the pet levels up
3. Open Pet to see level and energy, open Me to see this week's stats
4. To try the mistake book: tap the book icon on Today, take a photo or pick one from the library

Places showing nothing near Hong Kong in the simulator is expected: it defaults to Cupertino. Set `Features → Location → Custom Location` to `22.3193, 114.1694`.

| Build problem | Cause |
|---|---|
| Project will not open / format error | Xcode older than 14.3.1 |
| Device signing fails | No Team selected, or Bundle ID conflict |
| Places shows a location abroad | Simulator defaults to Cupertino |
| Google sign-in fails | Requires network and a valid OAuth client; local features keep working |

## How it is calculated

Experience is never stored as a number; it is derived from the ledger, so level and experience cannot drift apart:

- Every focus session, completed task and review is one append-only ledger record
- Level and current experience are computed from total experience; rules live in `ExpRules.swift`
- The rules are pure functions with self-check cases

| Item | Rule |
|---|---|
| Focus to experience | 1 minute = 1 exp; first 5 minutes are warm-up; cap 300 minutes per day |
| Completing a task | Redeemed 1:1 against today's earned quota; if quota is short the task still completes but grants no experience |
| Review experience | 2 / 3 / 4 / 5 exp by round |
| Level curve | `round((30 × L^1.2 + 10) / 10) × 10`; level 1 needs 40 exp |
| Energy baseline | 60 in daytime, 25 between 22:00 and 06:00; focus pushes energy up, it then decays |
| Energy multiplier | 80–100 → ×1.2; 40–79 → ×1.0; 20–39 → ×0.8 |

## Project layout

```
LetGoRunPet.xcodeproj   Xcode project
LetGoRunPet/            Assets, Info.plist, default grey model PNGs
Resources/Skins/        Four built-in skins (tabby / grey model / blonde / Frieren): character.json and assets; custom skins live in the sandbox
ios-code/               All Swift source
  ├─ ExpStore / ExpRules       Event table + experience ledger + rules
  ├─ EnergyRules / EnergyStore Energy value
  ├─ ContentView / FocusView   Today and Focus
  ├─ Map* / Place*             Map and places
  ├─ Mistake*                  Mistake book
  ├─ Pet* / Skin*              Pet, skins, lines
  └─ ProfileView / Heatmap / GrowthLog  Me tab
scripts/preflight.py    Static checks before pushing
docs/                   Product and requirements docs, data model, screenshots
```

## Roadmap

- [x] Today tasks and the focus loop
- [x] Experience ledger, derived levels, anti-farming cap
- [x] Mistake book with 1/3/7/14 day review scheduling
- [x] Map, place search, favourites and routes
- [x] Pet skins (four built-in + custom), idle animation, lines, energy state
- [x] Me tab: stats, heatmap, growth log
- [x] On-device profile and Google sign-in
- [x] Chinese / English UI strings through the localization table
- [x] Favourite places cleared by "Delete my data"
- [ ] Real-device screenshots and demo GIF

## Known limitations

| Limitation | Details |
|---|---|
| Google sign-in | Optional. The OAuth client is already set in `GoogleAuthService.swift` and in the `Info.plist` URL scheme; if sign-in fails or the device is offline, the on-device profile still works. CI does not exercise the sign-in flow |
| Localization | UI strings go through `L10n`; a couple of alert labels are still Chinese |
| Dark mode | Light palettes only. All four themes in `Theme.swift` are light and the UI does not follow the system setting |
| Custom skins | Accept exactly three images (body / normal head / pressed head), so they have no blinking or head-pet expression |
| Local data only | Uninstalling removes the data. Before switching devices use "Me → Export data" and "Import data" on the new device |
| On-device backup is still on this device | "Me → On-device backup" keeps 7 snapshots in `Documents/Backups`; it protects against accidental deletion, not uninstall or device changes |
| Map location | The simulator defaults to Cupertino; set `Features → Location` to Hong Kong coordinates to see nearby places |
| Build verification | Every push is compiled on macOS by GitHub Actions (`.github/workflows/build.yml`); the screenshot job is manual |

## Assets and licensing

Code may be referenced freely; asset copyright belongs to their authors.

| Asset | Source | Notes |
|---|---|---|
| `Resources/Skins/cat` | Made for this project | May be used with the repository |
| `Resources/DefaultPet` | Official grey model from [BUG Clicker](https://github.com/BUG-INVADE/Bug-Clicker-download) | Default placeholder, copyright stays with the original author |
| `Resources/Skins/blonde`, `frieren`, `official` | BUG Clicker character packs by [**linkiwwi**](https://vgen.co/linkiwwi) | Used under the author's personal non-commercial licence; keep the author credited when distributing |

> The character packs are by linkiwwi under a personal, non-commercial licence that requires attribution for public use and forbids redistributing the asset files as-is. Keep the author credited when this repository is shared.
> To use them locally, put `Resources/Skins/blonde|frieren|official` back; `SkinCatalog` scans `character.json` at launch.

## Docs

- [Product definition and vision](./docs/LetGoRunPet-产品定义与愿景.md) (Chinese)
- [Requirements and pain points](./docs/LetGoRunPet-需求挖掘与痛点分析.md) (Chinese)
- [Data model](./docs/数据模型.md) (Chinese)

## Branches and team

| Branch | Purpose |
|---|---|
| `main` | Stable line; only compiled and verified code lands here |
| `测试` | Integration branch; day-to-day work happens here |

| | Responsibility |
|---|---|
| Yin | Today, Focus |
| Hang | Map & Places, Mistake Book |
| Leaves | Data layer (events, experience, energy), project skeleton, Pet, Me, integration and release |
