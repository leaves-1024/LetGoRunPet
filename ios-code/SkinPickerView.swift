//
//  SkinPickerView.swift
//  LetGoRunPet
//
//  皮肤选择器（Sheet）。以前是「点一下循环切」，4 套之后点不中，改成网格。
//  没有素材的皮肤显示为灰色「未安装」，点了给一句放素材的提示，不崩、不卡。
//  自定义皮肤可以有好几套：网格里排在最后，末尾留一个「新建」格子。
//

import SwiftUI
import UIKit

struct SkinPickerView: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var selectedID: String

    @ObservedObject private var catalog = SkinCatalog.shared
    /// 观察素材仓：新建 / 删除 / 传图之后网格要跟着变
    @ObservedObject private var library = CustomSkinLibrary.shared

    /// 非空时弹出「未安装」提示
    @State private var installHint: String?
    /// 正在编辑哪一套自定义皮肤
    @State private var editingID = ""
    @State private var showCustomize = false
    /// 非空时弹删除确认
    @State private var pendingDeleteID: String?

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
                        newSkinCell
                    }
                    .padding(20)
                }
            }
            .navigationTitle(L10n.string("选择皮肤"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("完成")) { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Color.themeGreen)
                }
            }
            .alert(L10n.string("这套皮肤还没有素材"), isPresented: hintBinding) {
                Button(L10n.string("好"), role: .cancel) { installHint = nil }
            } message: {
                Text(installHint ?? "")
            }
            .confirmationDialog(deleteTitle,
                                isPresented: deleteBinding,
                                titleVisibility: .visible) {
                Button(L10n.string("删除"), role: .destructive) {
                    if let id = pendingDeleteID {
                        library.delete(id)
                        if selectedID == SkinCatalog.customSkinID(recordID: id) {
                            selectedID = ""
                        }
                    }
                    pendingDeleteID = nil
                }
                Button(L10n.string("取消"), role: .cancel) { pendingDeleteID = nil }
            } message: {
                Text(L10n.string("三张图和这套的微调会一起删掉，删了不能恢复。"))
            }
            .sheet(isPresented: $showCustomize) {
                PetCustomizeSheet(library: library, recordID: editingID) { recordID in
                    guard let record = library.record(id: recordID), record.isReady else { return }
                    library.setActive(recordID)
                    selectedID = SkinCatalog.customSkinID(recordID: recordID)
                }
            }
        }
    }

    private var hintBinding: Binding<Bool> {
        Binding(get: { installHint != nil },
                set: { if !$0 { installHint = nil } })
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { pendingDeleteID != nil },
                set: { if !$0 { pendingDeleteID = nil } })
    }

    private var deleteTitle: String {
        let name = pendingDeleteID
            .flatMap { library.record(id: $0)?.name } ?? L10n.string("这套皮肤")
        return L10n.format("删除「%@」？", "\(name)")
    }

    // MARK: - 内置皮肤 / 已建的自定义皮肤

    private func skinCell(_ skin: SkinDefinition) -> some View {
        let installed = catalog.isInstalled(skin)
        let selected = skin.id == selectedID
        let isCustom = SkinCatalog.isCustomSkin(skin.id)

        return Button {
            // 自定义皮肤还没图时，点了直接进面板传图，而不是弹一句「未安装」
            if isCustom, !installed {
                openEditor(skin.localID)
                return
            }
            guard installed else {
                installHint = catalog.installHint(for: skin)
                return
            }
            selectedID = skin.id
            library.setActive(skin.localID ?? "")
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
                    .lineLimit(1)

                Text(statusText(installed: installed, isCustom: isCustom))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(installed ? Color.themeText.opacity(0.55) : Color.themeText.opacity(0.35))
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let localID = skin.localID {
                Button {
                    openEditor(localID)
                } label: {
                    Label(L10n.string("编辑这套"), systemImage: "slider.horizontal.3")
                }
                Button(role: .destructive) {
                    pendingDeleteID = localID
                } label: {
                    Label(L10n.string("删除这套"), systemImage: "trash")
                }
            }
        }
        .accessibilityLabel(installed ? L10n.format("%@，已安装", "\(skin.displayName)") : L10n.format("%@，未安装", "\(skin.displayName)"))
    }

    // MARK: - 新建格子

    private var newSkinCell: some View {
        Button {
            let record = library.create()
            openEditor(record.id)
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.themeCard.opacity(0.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                                .foregroundColor(Color.themeBorder)
                        )

                    Image(systemName: "plus")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundColor(Color.themeGreen.opacity(0.8))
                }
                .frame(height: 116)

                Text(L10n.string("新建"))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeTextSecondary)

                Text(L10n.string("自己的一套"))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.35))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.string("新建一套自定义皮肤"))
    }

    // MARK: - 工具

    private func openEditor(_ recordID: String?) {
        guard let recordID = recordID else { return }
        editingID = recordID
        showCustomize = true
    }

    /// 自定义皮肤的「未安装」其实是「还没上传」，说法要跟着变
    private func statusText(installed: Bool, isCustom: Bool) -> String {
        if installed { return isCustom ? L10n.string("自己的图") : L10n.string("已安装") }
        return isCustom ? L10n.string("点这里上传") : L10n.string("未安装")
    }
}
