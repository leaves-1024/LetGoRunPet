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
import UIKit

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
    /// 用户自己上传的头像文件名（存在 Application Support/LetGoRunPet 下）
    var customAvatarFileName: String?

    /// 界面显示的名字：**优先用用户自己填的昵称**，
    /// 昵称为空时才退回 Google 的名字（用户自定义 > 平台资料）
    var displayName: String {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let name = google?.name, !name.isEmpty { return name }
        return L10n.string("未命名")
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

    private var avatarFileName: String { "avatar.jpg" }
    private var avatarURL: URL { directoryURL.appendingPathComponent(avatarFileName) }

    /// 用户自定义头像（没有则为 nil，界面回落到 Google 头像或占位图标）
    @Published private(set) var avatarImage: UIImage?

    private init() {
        load()
        loadAvatar()
    }

    // MARK: - 读写

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        if let decoded = try? JSONDecoder().decode(LocalProfile.self, from: data) {
            profile = decoded
            return
        }
        // 解不开的档案先挪走再当「没有档案」，否则下一次保存会把它直接覆盖掉
        let stamp = Self.brokenStamp.string(from: Date())
        let broken = directoryURL.appendingPathComponent("profile.broken-\(stamp).json")
        try? FileManager.default.moveItem(at: fileURL, to: broken)
        profile = nil
    }

    /// 写档案。返回是否真的落盘：以前这里吞掉错误，界面照样显示保存成功，重启就丢。
    @discardableResult
    private func persist() -> Bool {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        } catch {
            return false
        }
        guard let profile, let data = try? JSONEncoder().encode(profile) else { return false }
        do {
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private static let brokenStamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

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
        return persist()
    }

    /// 删除档案（连同 Google 绑定；学习数据由「我的 → 清除数据」负责）
    func deleteProfile() {
        profile = nil
        avatarImage = nil
        try? FileManager.default.removeItem(at: fileURL)
        try? FileManager.default.removeItem(at: avatarURL)
    }

    // MARK: - 自定义头像

    private func loadAvatar() {
        guard let profile,
              profile.customAvatarFileName != nil,
              FileManager.default.fileExists(atPath: avatarURL.path) else {
            avatarImage = nil
            return
        }
        avatarImage = UIImage(contentsOfFile: avatarURL.path)
    }

    /// 保存自定义头像（自动缩到 512px、JPEG 压缩，避免占空间）
    @discardableResult
    func saveAvatar(_ image: UIImage) -> Bool {
        guard var existing = profile else { return false }

        let target = Self.downscale(image, maxSide: 512)
        guard let data = target.jpegData(compressionQuality: 0.85) else { return false }

        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            try data.write(to: avatarURL, options: .atomic)
        } catch {
            return false
        }

        existing.customAvatarFileName = avatarFileName
        profile = existing
        avatarImage = target
        return persist()
    }

    /// 删除自定义头像，回到 Google 头像 / 占位图标
    func removeAvatar() {
        guard var existing = profile else { return }
        existing.customAvatarFileName = nil
        profile = existing
        avatarImage = nil
        try? FileManager.default.removeItem(at: avatarURL)
        _ = persist()
    }

    private static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide else { return image }

        let scale = maxSide / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    // MARK: - P2 Google 绑定

    /// 绑定 Google：只写身份信息，不换任何学习数据
    func bindGoogle(_ identity: GoogleIdentity) {
        guard var existing = profile else { return }
        existing.google = identity
        profile = existing
        _ = persist()
    }

    /// 解除 Google 绑定，保留本机档案
    func unbindGoogle() {
        guard var existing = profile else { return }
        existing.google = nil
        profile = existing
        _ = persist()
    }

    var isSignedInWithGoogle: Bool {
        profile?.google != nil
    }
}
