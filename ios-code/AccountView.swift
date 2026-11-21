//
//  AccountView.swift
//  LetGoRunPet
//
//  账号页：P1 本机档案 + P2 Google 身份绑定。
//  文案立场必须诚实：这里的"注册"是**本机档案**，不联网、不能找回、不参与云同步；
//  Google 只用来显示身份，学习数据始终留在这台设备上。
//

import SwiftUI
import UIKit
import PhotosUI

struct AccountView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var account = AccountStore.shared

    @State private var username: String = ""
    @State private var email: String = ""
    @State private var googleBusy = false
    @State private var message: String?
    @State private var showDeleteConfirm = false
    @State private var didPrefill = false
    @State private var avatarItem: PhotosPickerItem?

    private var isEditingExisting: Bool { account.profile != nil }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        identityCard
                        avatarCard
                        localProfileCard
                        googleCard
                        disclaimer
                        if isEditingExisting { deleteCard }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("账号")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Color.themeGreen)
                }
            }
            .onAppear(perform: prefill)
            .alert("提示", isPresented: messageBinding) {
                Button("好", role: .cancel) { message = nil }
            } message: {
                Text(message ?? "")
            }
            .confirmationDialog("删除本机档案？",
                                isPresented: $showDeleteConfirm,
                                titleVisibility: .visible) {
                Button("删除档案", role: .destructive) {
                    account.deleteProfile()
                    username = ""
                    email = ""
                }
                Button("取消", role: .cancel) { }
            } message: {
                Text("只会删除昵称与邮箱，学习数据请到「我的 → 清除数据」处理。")
            }
        }
    }

    private var messageBinding: Binding<Bool> {
        Binding(get: { message != nil }, set: { if !$0 { message = nil } })
    }

    private func prefill() {
        guard !didPrefill else { return }
        didPrefill = true
        username = account.profile?.username ?? ""
        email = account.profile?.email ?? ""
    }

    // MARK: - 当前身份

    private var identityCard: some View {
        HStack(spacing: 14) {
            AccountAvatarView(urlString: account.profile?.google?.pictureURL,
                              symbol: account.isSignedInWithGoogle ? "person.crop.circle.badge.checkmark" : "person.fill",
                              size: 58)

            VStack(alignment: .leading, spacing: 4) {
                Text(isEditingExisting ? (account.profile?.displayName ?? "本机档案") : "尚未创建档案")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Text(account.identitySummary)
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.themeCard)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    // MARK: - 头像

    private var avatarCard: some View {
        HStack(spacing: 14) {
            AccountAvatarView(localImage: account.avatarImage,
                              urlString: account.profile?.google?.pictureURL,
                              symbol: "person.fill",
                              size: 64)

            VStack(alignment: .leading, spacing: 4) {
                Text("头像")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Text(account.avatarImage == nil
                     ? "还没有上传，目前显示 Google 头像或占位图标"
                     : "已使用你上传的图片")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            VStack(spacing: 6) {
                PhotosPicker(selection: $avatarItem, matching: .images) {
                    Text("选择图片")
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeCard)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.themeGreen)
                        .cornerRadius(8)
                }

                if account.avatarImage != nil {
                    Button {
                        account.removeAvatar()
                    } label: {
                        Text("移除")
                            .font(.system(.caption2, design: .rounded))
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(Color.themeCard)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
        .onChange(of: avatarItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    _ = account.saveAvatar(image)
                    message = "头像已更新。"
                } else {
                    message = "这张图片读不出来，换一张试试。"
                }
                avatarItem = nil
            }
        }
    }

    // MARK: - 本机档案

    private var localProfileCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isEditingExisting ? "修改本机档案" : "创建本机档案")
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            field(title: "昵称", placeholder: "例如：小跑的主人", text: $username)
            field(title: "邮箱（可留空）", placeholder: "name@example.com", text: $email, keyboard: .emailAddress)

            Button {
                save()
            } label: {
                Text(isEditingExisting ? "保存修改" : "创建档案")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeCard)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.themeGreen)
                    .cornerRadius(12)
            }
            .buttonStyle(.plain)
            .disabled(username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
        }
        .padding(16)
        .background(Color.themeCard)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    private func field(title: String,
                       placeholder: String,
                       text: Binding<String>,
                       keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))

            TextField(placeholder, text: text)
                .font(.system(.subheadline, design: .rounded))
                .foregroundColor(Color.themeText)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(Color.themeBg)
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1.5)
                )
        }
    }

    private func save() {
        // 先記下「這次是新建還是編輯」——saveProfile 之後 account.profile 就非 nil，
        // 直接讀 isEditingExisting 會讓第一次建立也顯示「已保存。」
        let wasExisting = isEditingExisting
        if account.saveProfile(username: username, email: email) {
            message = wasExisting ? "已保存。" : "档案已创建，学习数据仍然只保存在这台设备上。"
            prefill()
        } else {
            message = "昵称不能为空。"
        }
    }

    // MARK: - Google

    private var googleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Google")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Spacer()

                if account.isSignedInWithGoogle {
                    Text("已绑定")
                        .font(.system(.caption2, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeGreen)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.themeGreen.opacity(0.15))
                        .cornerRadius(8)
                }
            }

            Text(GoogleAuthService.shared.isConfigured
                 ? "登录只用于绑定身份（头像、昵称、邮箱）；学习数据不会上传。"
                 : "还没有配置 Google 客户端 ID，暂时只能使用本机档案。")
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)

            if account.isSignedInWithGoogle {
                Button {
                    account.unbindGoogle()
                    message = "已解除绑定，本机档案仍然保留。"
                } label: {
                    googleButtonLabel("解除绑定", systemName: "link.badge.minus", filled: false)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    startGoogleSignIn()
                } label: {
                    googleButtonLabel(googleBusy ? "正在登录…" : "使用 Google 登录",
                                      systemName: "globe",
                                      filled: GoogleAuthService.shared.isConfigured)
                }
                .buttonStyle(.plain)
                .disabled(googleBusy || !GoogleAuthService.shared.isConfigured)
                .opacity(GoogleAuthService.shared.isConfigured ? 1 : 0.5)
            }
        }
        .padding(16)
        .background(Color.themeCard)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    private func googleButtonLabel(_ title: String, systemName: String, filled: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
            Text(title)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
        }
        .foregroundColor(filled ? Color.themeCard : Color.themeText)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(filled ? Color.themeGreen : Color.themeBg)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(filled ? Color.clear : Color.themeBorder, lineWidth: 1.5)
        )
    }

    private func startGoogleSignIn() {
        guard account.profile != nil else {
            message = "先创建本机档案，再绑定 Google。"
            return
        }

        googleBusy = true
        Task { @MainActor in
            defer { googleBusy = false }
            do {
                let identity = try await GoogleAuthService.shared.signIn()
                account.bindGoogle(identity)
                message = "已绑定 \(identity.email)。学习数据仍然只在这台设备上。"
            } catch {
                // 任何失败都降级到本机档案，不影响继续使用
                message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    // MARK: - 说明与删除

    private var disclaimer: some View {
        Text("说明：这是课程项目的「本机档案」，不联网注册、不可找回密码、也不跨设备同步。")
            .font(.system(.caption2, design: .rounded))
            .foregroundColor(Color.themeText.opacity(0.45))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }

    private var deleteCard: some View {
        Button {
            showDeleteConfirm = true
        } label: {
            Text("删除本机档案")
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundColor(.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.themeCard)
                .cornerRadius(20)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.themeBorder, lineWidth: 2)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 头像（绑定了 Google 就显示 Google 头像，否则用 SF Symbol 占位）

struct AccountAvatarView: View {
    /// 用户自己上传的头像（优先级最高）
    var localImage: UIImage? = nil
    /// Google 返回的头像地址；没有就显示占位图标
    var urlString: String?
    var symbol: String = "pawprint.fill"
    var size: CGFloat = 62

    var body: some View {
        ZStack {
            Circle().fill(Color.themeCard)
            Circle().stroke(Color.themeBorder, lineWidth: 2)

            if let localImage {
                Image(uiImage: localImage)
                    .resizable()
                    .scaledToFill()
                    .clipShape(Circle())
                    .padding(3)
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
                .padding(3)
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
    }

    private var placeholder: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundColor(Color.themeGreen)
    }
}
