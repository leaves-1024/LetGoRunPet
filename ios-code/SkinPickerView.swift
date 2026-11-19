//
//  SkinPickerView.swift
//  LetGoRunPet
//
//  皮肤选择器（Sheet）。以前是「点一下循环切」，4 套之后点不中，改成网格。
//  没有素材的皮肤显示为灰色「未安装」，点了给一句放素材的提示，不崩、不卡。
//

import SwiftUI
import UIKit

struct SkinPickerView: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var selectedID: String

    @ObservedObject private var catalog = SkinCatalog.shared

    /// 非空时弹出「未安装」提示
    @State private var installHint: String?

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(catalog.skins) { skin in
                            skinCell(skin)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("选择皮肤")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Color.themeGreen)
                }
            }
            .alert("这套皮肤还没有素材", isPresented: hintBinding) {
                Button("好", role: .cancel) { installHint = nil }
            } message: {
                Text(installHint ?? "")
            }
        }
    }

    private var hintBinding: Binding<Bool> {
        Binding(get: { installHint != nil },
                set: { if !$0 { installHint = nil } })
    }

    // MARK: - 单个格子

    private func skinCell(_ skin: SkinDefinition) -> some View {
        let installed = catalog.isInstalled(skin)
        let selected = skin.id == selectedID

        return Button {
            guard installed else {
                installHint = catalog.installHint(for: skin)
                return
            }
            selectedID = skin.id
            dismiss()
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.themeCard)

                    if let thumb = catalog.thumbnail(for: skin) {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                            .opacity(installed ? 1 : 0.22)
                    } else {
                        Image(systemName: installed ? "pawprint.fill" : "questionmark.square.dashed")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundColor(Color.themeText.opacity(0.35))
                    }
                }
                .frame(height: 116)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(selected ? Color.themeGreen : Color.themeBorder,
                                lineWidth: selected ? 3 : 2)
                )
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(Color.themeGreen)
                            .background(Circle().fill(Color.themeCard))
                            .offset(x: 4, y: -4)
                    }
                }

                Text(skin.displayName)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundColor(installed ? Color.themeText : Color.themeText.opacity(0.45))

                Text(installed ? "已安装" : "未安装")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(installed ? Color.themeText.opacity(0.55) : Color.themeText.opacity(0.35))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(installed ? "\(skin.displayName)，已安装" : "\(skin.displayName)，未安装")
    }
}
