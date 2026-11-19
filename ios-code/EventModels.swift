//
//  EventModels.swift
//  LetGoRunPet
//
//  docs/升级方案.md §2（数据模型）+ §3（经验规则）的纯数据层。
//  本文件只定义类型与初始化器：不含经验计算、文件读写，也不依赖视图层或持久化层。
//

import Foundation

// MARK: - 枚举（§2.1 / §2.2）

/// 会话类型。对应 §2.1；§3.1 规定 .break 不产生任何经验与额度。
enum SessionKind: String, Codable {
    case focus
    case `break`
}

/// 会话结束原因。对应 §2.1 的 endReason 取值。
enum EndReason: String, Codable {
    case completed
    case skipped
    case manual
    case killed
}

/// 经验发放来源。对应 §2.2 账本条目的 source。
enum ExpSource: String, Codable {
    case focus
    case goal
    case review
    case task
}

// MARK: - 事件表（append-only，§2.1）

/// 一次专注会话，对应 §2.1 的 FocusSession；结算后不再修改。
struct FocusSessionRecord: Codable, Identifiable {
    /// 幂等键 & 唯一标识（§3.1：focus:<sessionID>）
    let id: UUID
    /// UTC 存储，按本地历分桶
    let startedAt: Date
    let endedAt: Date
    /// 真实时长（分钟）
    let realMinutes: Int
    let kind: SessionKind
    let endReason: EndReason
    /// 从目标行发起的专注才有值，用于「兑现」统计
    let goalID: UUID?
    /// 结算时实际发放的专注经验（快照）
    let expAwarded: Int
    /// 规则版本，便于以后改规则时对账
    let ruleVersion: Int

    init(id: UUID = UUID(),
         startedAt: Date,
         endedAt: Date,
         realMinutes: Int,
         kind: SessionKind,
         endReason: EndReason,
         goalID: UUID? = nil,
         expAwarded: Int = 0,
         ruleVersion: Int = 1) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.realMinutes = realMinutes
        self.kind = kind
        self.endReason = endReason
        self.goalID = goalID
        self.expAwarded = expAwarded
        self.ruleVersion = ruleVersion
    }
}

/// 目标完成事件，对应 §2.1 的 GoalDoneEvent；勾选瞬间写入，取消勾选不删除。
struct GoalDoneRecord: Codable, Identifiable {
    let id: UUID
    let goalID: UUID
    let at: Date
    /// 勾选那一刻的 estimatedMinutes 快照，防止事后改时长刷额度
    let estimatedMinutes: Int
    /// 0 表示额度不足，未发放
    let expAwarded: Int
    /// 实际核销掉的额度
    let consumedMinutes: Int

    init(id: UUID = UUID(),
         goalID: UUID,
         at: Date,
         estimatedMinutes: Int,
         expAwarded: Int,
         consumedMinutes: Int) {
        self.id = id
        self.goalID = goalID
        self.at = at
        self.estimatedMinutes = estimatedMinutes
        self.expAwarded = expAwarded
        self.consumedMinutes = consumedMinutes
    }
}

/// 错题复习事件，对应 §2.1 的 ReviewEvent（经验规则见 §3.3）。
struct ReviewRecord: Codable, Identifiable {
    let id: UUID
    let mistakeID: UUID
    /// 单调递增的复习轮次
    let round: Int
    let at: Date
    let expAwarded: Int

    init(id: UUID = UUID(),
         mistakeID: UUID,
         round: Int,
         at: Date,
         expAwarded: Int) {
        self.id = id
        self.mistakeID = mistakeID
        self.round = round
        self.at = at
        self.expAwarded = expAwarded
    }
}

// MARK: - 账本（§2.2）

/// 经验账本条目，对应 §2.2；key 唯一，用于防重复发奖（§5.1）。
struct ExpAwardRecord: Codable, Identifiable {
    let id: UUID
    /// 唯一键，如 focus:<sessionID>
    let key: String
    let source: ExpSource
    let amount: Int
    let at: Date

    init(id: UUID = UUID(),
         key: String,
         source: ExpSource,
         amount: Int,
         at: Date) {
        self.id = id
        self.key = key
        self.source = source
        self.amount = amount
        self.at = at
    }
}

// MARK: - 持久化结构（§2.4）

/// 全量落库结构，对应 §2.4：schemaVersion 当前为 1，四组数据一次读写。
struct ExpDatabase: Codable {
    var schemaVersion: Int
    var sessions: [FocusSessionRecord]
    var goalEvents: [GoalDoneRecord]
    var reviewEvents: [ReviewRecord]
    var ledger: [ExpAwardRecord]

    /// 当前 schema 版本，对应 §2.4 的 schemaVersion = 1。
    static let currentSchemaVersion = 1

    init(schemaVersion: Int = ExpDatabase.currentSchemaVersion,
         sessions: [FocusSessionRecord] = [],
         goalEvents: [GoalDoneRecord] = [],
         reviewEvents: [ReviewRecord] = [],
         ledger: [ExpAwardRecord] = []) {
        self.schemaVersion = schemaVersion
        self.sessions = sessions
        self.goalEvents = goalEvents
        self.reviewEvents = reviewEvents
        self.ledger = ledger
    }

    /// 空库，首次启动或迁移失败时兜底；本身不发奖、不写文件。
    static var empty: ExpDatabase {
        ExpDatabase()
    }
}

// MARK: - 核销结果（§3.2）

/// 目标核销结果，对应 §3.2 伪代码 redeemGoal 的返回值。
enum RedeemResult: Equatable {
    /// 发放成功，关联值为实际发放的 EXP（M）
    case awarded(Int)
    /// 额度不足：目标照常完成，但本次不计经验
    case notEnoughQuota
    /// 幂等键已存在，静默跳过
    case alreadyRedeemed
    /// 目标时长非法（M <= 0）
    case invalidMinute
}
