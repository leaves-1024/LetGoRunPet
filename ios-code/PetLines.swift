//
//  PetLines.swift
//  LetGoRunPet
//
//  宠物说的所有话都集中在这里，方便统一改语气、也方便以后做多语言。
//
//  写词三条原则（改词时请守住）：
//  1. 想念 ≠ 埋怨：可以说「好想你」，不能说「你怎么才来」
//  2. 可爱 ≠ 幼稚：不用叠字堆砌，语气软一点就好
//  3. 鼓励 ≠ 打鸡血：「慢慢来，我在呢」好过「加油你一定行」
//
//  每条控制在 14 个汉字以内，气泡框（300pt 宽、62pt 高）才放得下。
//  标点统一用全角「～」和「。」，不要混用半角 "~"。
//

import Foundation

enum PetLines {

    // MARK: - 久别重逢（只说想念，不说埋怨）

    static func reunion(days: Int) -> String {
        let pool: [String]
        switch days {
        case 1...2:
            pool = [
                L10n.string("好想你哦～"),
                L10n.string("你终于来啦，我在等你呢～")
            ]
        case 3...6:
            pool = [
                L10n.string("这几天都有好好想你哦～"),
                L10n.string("好久没见，让我看看你～")
            ]
        default:
            pool = [
                L10n.string("好多天没见了，可我一直惦念着你呢～"),
                L10n.string("你回来啦～这些天我都在想你呢")
            ]
        }
        return pool.randomElement() ?? pool[0]
    }

    // MARK: - 时段问候（按时段必出，不参与随机）

    static func greeting(hour: Int) -> String {
        switch hour {
        case 5..<11:
            return L10n.string("早上好呀～今天也一起慢慢来")
        case 11..<14:
            return L10n.string("中午啦，先吃点好吃的～")
        case 14..<18:
            return L10n.string("下午有点困吧？我陪你～")
        case 18..<23:
            return L10n.string("晚上好呀，今天辛苦啦～")
        default:
            return L10n.string("这么晚还在呀，早点睡哦～")
        }
    }

    /// 深夜专属（23 点后点它才会出现）
    static func lateNight(excluding last: String?) -> String {
        pick([
            L10n.string("还不睡吗？我陪你再坐一会儿～"),
            L10n.string("熬夜会变胖哦（小声）")
        ], excluding: last)
    }

    // MARK: - 日常随机

    static func daily(excluding last: String?) -> String {
        pick([
            L10n.string("摸摸我嘛～"),
            L10n.string("今天也想和你待在一起"),
            L10n.string("累了就歇一会儿，没关系的"),
            L10n.string("我一直在这儿哦"),
            L10n.string("嘿嘿，被你点到啦～"),
            L10n.string("慢慢来，我等你")
        ], excluding: last)
    }

    // MARK: - 摸头

    static func petted(excluding last: String?) -> String {
        pick([
            L10n.string("好舒服呀～"),
            L10n.string("再摸一下嘛～"),
            L10n.string("呜～喜欢")
        ], excluding: last)
    }

    // MARK: - 行为反馈（做完事之后说的话）

    static func goalDone(excluding last: String?) -> String {
        pick([
            L10n.string("做到啦！我就知道你可以～"),
            L10n.string("又一个，好厉害呀～")
        ], excluding: last)
    }

    static func reviewDone(excluding last: String?) -> String {
        pick([
            L10n.string("这道你记住了吧？真棒～"),
            L10n.string("又来复习啦，好认真～")
        ], excluding: last)
    }

    static func focusFinished(minutes: Int, excluding last: String?) -> String {
        if minutes <= 5 {
            return pick([
                L10n.string("虽然短了一点，但开始了就很好啦～"),
                L10n.string("先做一点点，也算数哦～")
            ], excluding: last)
        }
        return pick([
            L10n.string("刚才好专注哦，我一直在旁边看着～"),
            L10n.format("专注了 %@ 分钟，辛苦啦～", "\(minutes)")
        ], excluding: last)
    }

    // MARK: - 记忆（宠物记得你最近做了什么）

    /// 昨天专注很久
    static func yesterdayLong(excluding last: String?) -> String {
        pick([
            L10n.string("昨天那么久，我还以为你要住下来了～"),
            L10n.string("昨天你可专注啦，我在旁边偷偷看了一整天～")
        ], excluding: last)
    }

    /// 昨天没怎么动
    static func yesterdayQuiet(excluding last: String?) -> String {
        pick([
            L10n.string("昨天我们都在发呆，今天也是吗～"),
            L10n.string("昨天歇够了吧？那我们今天试试看～")
        ], excluding: last)
    }

    /// 这一周几乎每天都在
    static func weekStreak(excluding last: String?) -> String {
        pick([
            L10n.string("这一周你都没怎么偷懒呢，我有点舍不得打扰你～"),
            L10n.string("跟着你忙了一周，我也有点累啦～")
        ], excluding: last)
    }

    /// 刚升级（每次只会说一次）
    static func justLeveledUp(excluding last: String?) -> String {
        pick([
            L10n.string("我又长大一点点啦，能陪你更久啦～"),
            L10n.string("升级啦！不许笑我，是有点激动～")
        ], excluding: last)
    }

    /// 等级已经很高
    static func highLevel(excluding last: String?) -> String {
        pick([
            L10n.string("我们都走这么远啦，回头看看还有点想笑～"),
            L10n.string("这么久啦，我还是最喜欢你认真的时候")
        ], excluding: last)
    }

    /// 今天还没开始
    static func dayStart(excluding last: String?) -> String {
        pick([
            L10n.string("今天还没开始呢，要不要一起？"),
            L10n.string("先做一点点就好，我陪你～")
        ], excluding: last)
    }

    // MARK: - 活力状态（打开宠物页时说的话）

    static func energy(tier: EnergyTier, excluding last: String?) -> String {
        switch tier {
        case .energized:
            return pick([
                L10n.string("今天力气好足，想多陪你一会儿～"),
                L10n.string("我现在状态很好哦，随时可以开始！")
            ], excluding: last)
        case .steady:
            return pick([
                L10n.string("不大不小的一天，刚刚好～"),
                L10n.string("慢慢来吧，我在这儿呢。")
            ], excluding: last)
        case .sleepy:
            return pick([
                L10n.string("有点犯困……但我还是笑着等你～"),
                L10n.string("困了困了，你忙你的，我眯一下下。")
            ], excluding: last)
        }
    }

    // MARK: - 工具

    /// 随机取一条，避开上一条（只有一条可选时允许重复）
    private static func pick(_ pool: [String], excluding last: String?) -> String {
        let candidates = pool.count > 1 ? pool.filter { $0 != last } : pool
        return candidates.randomElement() ?? pool[0]
    }
}
