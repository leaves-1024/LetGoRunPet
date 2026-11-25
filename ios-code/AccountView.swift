//
//  AccountView.swift
//  LetGoRunPet
//
//  账号页：本机档案 + Google 身份绑定。
//
//  设计约束（2026-11 文案减法）：
//  - 这一页**不写常驻说明文字**。「这是本机档案」由徽章表达；
//    不可逆的后果只在「我的 → 删除我的数据」那一页说一次。
//  - 头像能点、字段有占位符、按钮自己说清动作，就不再加旁白。
//
//  交互约定：
//  - 点头像 → 底部动作条（选择图片 / 移除头像）
//  - 昵称、邮箱就地输入，点「保存 / 创建档案」落盘
//  - Google 一行显示状态，右侧一个按钮做登录或解除
//

import SwiftUI
import UIKit
import PhotosUI

struct AccountView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var account = AccountStore.shared

    @State private var username = ""
    @State private var email = ""
    @State private var googleBusy = false
    @State private var errorMessage: String?

    @State private var showAvatarMenu = false
    @State private var showPicker = false
    @State private var avatarItem: PhotosPickerItem?

    @State private var didPrefill = false

    private var isEditingExisting: Bool { account.profile != nil }

    private var canSave: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var googleConfigured: Bool { GoogleAuthService.shared.isConfigured }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        identityCard
                        profileCard
                        googleCard
                    }
                    .padding(20)
                }
            }
            .navigationTitle(L10n.string("账号"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("完成")) { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Color.themeGreen)
                }
            }
            .onAppear(perform: prefill)
            .photosPicker(isPresented: $showPicker, selection: $avatarItem, matching: .images)
            .onChange(of: avatarItem) { newItem in
                loadAvatar(newItem)
            }
            .confirmationDialog(L10n.string("头像"),
                                isPresented: $showAvatarMenu,
                                titleVisibility: .hidden) {
                Button(L10n.string("选择图片")) { showPicker = true }
                if account.avatarImage != nil {
                    Button(L10n.string("移除头像"), role: .destructive) { account.removeAvatar() }
                }
                Button(L10n.string("取消"), role: .cancel) { }
            }
            .alert(L10n.string("提示"), isPresented: errorBinding) {
                Button(L10n.string("好"), role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func prefill() {
        guard !didPrefill else { return }
        didPrefill = true
        username = account.profile?.username ?? ""
        email = account.profile?.email ?? ""
    }

    // MARK: - 身份

    private var identityCard: some View {
        HStack(spacing: 16) {
            Button {
                showAvatarMenu = true
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    AccountAvatarView(localImage: account.avatarImage,
                                      urlString: account.profile?.google?.pictureURL,
                                      symbol: "person.fill",
                                      size: 84)

                    Image(systemName: "camera.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color.themeCard)
                        .frame(width: 26, height: 26)
                        .background(Color.themeGreen)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.themeCard, lineWidth: 2))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("修改头像"))
            .accessibilityHint(L10n.string("选择图片或移除头像"))

            VStack(alignment: .leading, spacing: 7) {
                Text(account.profile?.displayName ?? L10n.string("未创建档案"))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    badge(L10n.string("本机档案"), color: Color.themeText.opacity(0.5))
                    if account.isSignedInWithGoogle {
                        badge("Google", color: Color.themeGreen)
                    }
                }

                if let mail = account.profile?.email, !mail.isEmpty {
                    Text(mail)
                        .font(.system(.caption, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.5))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .cardSurface()
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(.caption2, design: .rounded).weight(.bold))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.14))
            .cornerRadius(7)
    }

    // MARK: - 昵称 / 邮箱

    private var profileCard: some View {
        VStack(spacing: 10) {
            field(L10n.string("昵称"), text: $username)
            field(L10n.string("邮箱（可留空）"), text: $email, keyboard: .emailAddress)

            Button {
                save()
            } label: {
                Text(isEditingExisting ? L10n.string("保存") : L10n.string("创建档案"))
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeCard)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.themeGreen)
                    .cornerRadius(12)
            }
            .buttonStyle(.plain)
            .disabled(!canSave)
            .opacity(canSave ? 1 : 0.45)
            .accessibilityLabel(isEditingExisting ? L10n.string("保存") : L10n.string("创建档案"))
            .accessibilityHint(L10n.string("保存昵称和邮箱"))
        }
        .cardSurface()
    }

    private func field(_ placeholder: String,
                       text: Binding<String>,
                       keyboard: UIKeyboardType = .default) -> some View {
        TextField(placeholder, text: text)
            .font(.system(.subheadline, design: .rounded))
            .foregroundColor(Color.themeText)
            .keyboardType(keyboard)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(12)
            .background(Color.themeBg)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1.5)
            )
            .accessibilityLabel(placeholder)
    }

    private func save() {
        guard canSave else { return }
        if account.saveProfile(username: username, email: email) {
            prefill()
        } else {
            errorMessage = L10n.string("保存失败，请再试一次。")
        }
    }

    // MARK: - Google

    private var googleCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "globe")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color.themeText.opacity(0.65))
                .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text("Google")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeText)

                Text(googleState)
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.5))
                    .lineLimit(1)
                    .accessibilityLabel(L10n.string("Google 状态"))
                    .accessibilityValue(googleState)
            }

            Spacer(minLength: 8)

            googleButton
        }
        .cardSurface()
    }

    private var googleState: String {
        if !googleConfigured { return L10n.string("未配置") }
        if let google = account.profile?.google { return google.email }
        return L10n.string("未绑定")
    }

    @ViewBuilder
    private var googleButton: some View {
        if account.isSignedInWithGoogle {
            Button {
                account.unbindGoogle()
            } label: {
                googleButtonLabel(L10n.string("解除"))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("解除 Google 绑定"))
        } else {
            Button {
                startGoogleSignIn()
            } label: {
                googleButtonLabel(googleBusy ? L10n.string("登录中") : L10n.string("登录"))
            }
            .buttonStyle(.plain)
            .disabled(googleBusy || !googleConfigured || account.profile == nil)
            .opacity(googleBusy || !googleConfigured || account.profile == nil ? 0.45 : 1)
            .accessibilityLabel(googleBusy ? L10n.string("正在登录 Google") : L10n.string("登录 Google"))
        }
    }

    private func googleButtonLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(.caption, design: .rounded).weight(.bold))
            .foregroundColor(Color.themeCard)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Color.themeGreen)
            .cornerRadius(9)
    }

    private func startGoogleSignIn() {
        guard account.profile != nil else {
            errorMessage = L10n.string("先保存昵称，再登录 Google。")
            return
        }

        googleBusy = true
        Task { @MainActor in
            defer { googleBusy = false }
            do {
                let identity = try await GoogleAuthService.shared.signIn()
                account.bindGoogle(identity)
            } catch {
                // 任何失败都降级到本机档案，不影响继续使用
                errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    // MARK: - 头像

    private func loadAvatar(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task { @MainActor in
            defer { avatarItem = nil }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                errorMessage = L10n.string("这张图片读不出来，换一张试试。")
                return
            }
            if !account.saveAvatar(image) {
                errorMessage = L10n.string("头像保存失败，请再试一次。")
            }
        }
    }
}

// MARK: - 头像（自己上传 > Google 头像 > 占位图标）

struct AccountAvatarView: View {
    /// 用户自己上传的头像（优先级最高）
    var localImage: UIImage? = nil
    /// Google 返回的头像地址；没有就显示占位图标
    var urlString: String?
    var symbol: String = "pawprint.fill"
    var size: CGFloat = 62
    /// 圆环线宽（0 = 不画环）
    var ringWidth: CGFloat = 2
    /// 圆环颜色
    var ringColor: Color = Color.themeBorder
    /// 圆底填充色（透传 .clear 就只剩一个细环）
    var fillColor: Color = Color.themeCard
    /// 圆环与内容之间的留白：越小，头像/图标越饱满
    var contentInset: CGFloat = 3
    /// 占位图标相对直径的比例
    var symbolScale: CGFloat = 0.42

    var body: some View {
        ZStack {
            Circle().fill(fillColor)
            if ringWidth > 0 {
                Circle().stroke(ringColor, lineWidth: ringWidth)
            }

            if let localImage {
                Image(uiImage: localImage)
                    .resizable()
                    .scaledToFill()
                    .clipShape(Circle())
                    .padding(contentInset)
            } else if let urlString, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        placeholder
                    }
                }
                .clipShape(Circle())
                .padding(contentInset)
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
    }

    private var placeholder: some View {
        Image(systemName: symbol)
            .font(.system(size: size * symbolScale, weight: .semibold))
            .foregroundColor(Color.themeGreen)
    }
}
