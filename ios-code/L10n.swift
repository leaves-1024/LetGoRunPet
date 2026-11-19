//
//  L10n.swift
//  LetGoRunPet
//
//  本地化工具。从 Team 的 Theme.swift 里搬出来（规则：Theme 只放配色与字体）。
//
//  约定：
//  - **key 用英文**（"Settings"、"Today"），中文放表里，英文就是 key 本身；
//  - 语言编码统一 BCP-47：en / zh-Hans / zh-Hant；
//  - 首次启动跟随系统语言，用户手动选过之后记住；
//  - 不依赖 .lproj / NSLocalizedString，避免之前在 xcodeproj 里反复踩的路径问题；
//  - 新增文案：先用英文 key，再往下面两张表里补中文。
//

import Foundation

enum L10n {

    // MARK: - 语言

    /// 系统语言 → 我们支持的三种之一
    static var systemLanguageCode: String {
        for preferred in Locale.preferredLanguages {
            let tag = preferred.lowercased()
            if tag.hasPrefix("en") { return "en" }
            if tag.hasPrefix("zh") {
                return (tag.contains("hans") || tag.contains("cn") || tag.contains("sg"))
                    ? "zh-Hans" : "zh-Hant"
            }
        }
        // 日文 / 韓文 / 法文… 不支援的語言回退英文，而不是繁體中文
        return "en"
    }

    /// 当前语言：用户选过就用用户的，否则跟随系统
    static var languageCode: String {
        let stored = UserDefaults.standard.string(forKey: "appLanguage") ?? ""
        return stored.isEmpty ? systemLanguageCode : stored
    }

    static var isChinese: Bool {
        languageCode.lowercased().hasPrefix("zh")
    }

    // MARK: - 词表

    private static let zhHans: [String: String] = [
        "Today": "今天",
        "Focus": "专注",
        "Places": "地点",
        "Pet": "伙伴",
        "Me": "我的",
        "Settings": "设置",
        "Done": "完成",
        "Appearance": "外观",
        "Language": "语言",
        "Garden": "花园",
        "Sunset": "落日",
        "Arcade": "街机",
        "Blossom": "花期",
        "Cozy green": "暖绿",
        "Warm paper": "暖纸",
        "Blue ink": "蓝墨",
        "Soft rose": "柔粉"
    ]

    private static let zhHant: [String: String] = [
        "Today": "今天",
        "Focus": "專注",
        "Places": "地點",
        "Pet": "夥伴",
        "Me": "我的",
        "Settings": "設定",
        "Done": "完成",
        "Appearance": "外觀",
        "Language": "語言",
        "Garden": "花園",
        "Sunset": "落日",
        "Arcade": "街機",
        "Blossom": "花期",
        "Cozy green": "暖綠",
        "Warm paper": "暖紙",
        "Blue ink": "藍墨",
        "Soft rose": "柔粉"
    ]

    // MARK: - 查表

    /// 取本地化字符串。查不到就返回 key 本身（英文模式下等价于直接用英文）。
    static func string(_ key: String) -> String {
        switch languageCode {
        case "en":
            return key
        case "zh-Hans":
            return zhHans[key] ?? zhHant[key] ?? key
        default:
            return zhHant[key] ?? zhHans[key] ?? key
        }
    }

    static func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: string(key), arguments: args)
    }
}
