//
//  AccountStore.swift
//  LetGoRunPet
//
//  P1：本机档案。不上传、不联网，数据只在这台设备上。
//  P2：Google 登录只用来「绑定身份」（显示头像/昵称），学习数据仍然留在本机。
//
//  存储：Application Support/LetGoRunPet/profile.json（原子写）
//

import Foundation
import Combine

/// Google 身份（只存展示需要的字段，不存 token）
struct GoogleIdentity: Codable, Equatable {
    var email: String
    var name: String
    var pictureURL: String?
    var boundAt: Date
}

/// 本机档案
struct LocalProfile: Codable, Equatable {
    var username: String
    var email: String
    var createdAt: Date
    /// 已绑定 Google 时才有值
    var google: GoogleIdentity?

    var displayName: String {
        google?.name.isEmpty == false ? (google?.name ?? username) : username
    }
}

final class AccountStore: ObservableObject {

    static let shared = AccountStore()

    @Published private(set) var profile: LocalProfile?

    private var directoryURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LetGoRunPet", isDirectory: true)
    }

    private var fileURL: URL { directoryURL.appendingPathComponent("profile.json") }

    private init() {
        load()
    }

    // MARK: - 读写

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        profile = try? JSONDecoder().decode(LocalProfile.self, from: data)
    }

    private func persist() {
        let fm = FileManager.default
        try? fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        guard let profile, let data = try? JSONEncoder().encode(profile) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: - P1 本机档案

    /// 创建 / 修改本机档案。用户名必填，邮箱可空（空则表示"不填邮箱"）。
    @discardableResult
    func saveProfile(username: String, email: String) -> Bool {
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return false }
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)

        if var existing = profile {
            existing.username = name
            existing.email = mail
            profile = existing
        } else {
            profile = LocalProfile(username: name, email: mail, createdAt: Date(), google: nil)
        }
        persist()
        return true
    }

    /// 删除档案（连同 Google 绑定；学习数据由「我的 → 清除数据」负责）
    func deleteProfile() {
        profile = nil
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: - P2 Google 绑定

    /// 绑定 Google：只写身份信息，不换任何学习数据
    func bindGoogle(_ identity: GoogleIdentity) {
        guard var existing = profile else { return }
        existing.google = identity
        profile = existing
        persist()
    }

    /// 解除 Google 绑定，保留本机档案
    func unbindGoogle() {
        guard var existing = profile else { return }
        existing.google = nil
        profile = existing
        persist()
    }

    var isSignedInWithGoogle: Bool {
        profile?.google != nil
    }

    /// 用于界面展示的那一行副标题
    var identitySummary: String {
        guard let profile else { return "未创建档案" }
        if let google = profile.google {
            return "Google · \(google.email)"
        }
        return profile.email.isEmpty ? "本机档案" : profile.email
    }
}
