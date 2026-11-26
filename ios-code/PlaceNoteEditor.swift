//
//  PlaceNoteEditor.swift
//  LetGoRunPet
//
//  收藏地点的个人笔记 / 标签。只存在本机，不上报、不做实时 crowd。
//  兼容 iOS 16 / Xcode 14。
//

import SwiftUI
import Foundation

struct PlaceNoteEditor: View {
    let place: MapPlace
    @ObservedObject var store: MapFavouritesStore

    @Environment(\.dismiss) private var dismiss

    @State private var note: String
    @State private var selectedTags: Set<String>
    @State private var customTags: [String]
    @State private var customTagInput = ""

    private static let suggestedTags = [
        "有插座", "安静", "WiFi 稳", "适合久坐", "近地铁", "可通宵"
    ]

    init(place: MapPlace, store: MapFavouritesStore) {
        self.place = place
        _store = ObservedObject(wrappedValue: store)

        let saved = store.place(withID: place.id) ?? place
        let savedTags = saved.tags ?? []
        _note = State(initialValue: saved.note ?? "")
        _selectedTags = State(initialValue: Set(savedTags))
        _customTags = State(initialValue: savedTags.filter { !Self.suggestedTags.contains($0) })
    }

    var body: some View {
        ZStack {
            Color.themeBg
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        placeHeader
                        tagsSection
                        noteSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
            }
        }
        .tint(Color.themeGreen)
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Text(L10n.string("取消"))
                    .font(.system(.footnote, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeText.opacity(0.65))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)

            Spacer()

            Text(L10n.string("我的笔记"))
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Spacer()

            Button {
                save()
            } label: {
                Text(L10n.string("保存"))
                    .font(.system(.footnote, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeCard)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 8)
                    .background(Color.themeGreen)
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    // MARK: - 地点

    private var placeHeader: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(place.kind == .study
                          ? Color.themeGreen.opacity(0.14)
                          : Color.themeYellow.opacity(0.22))
                    .frame(width: 48, height: 48)

                Image(systemName: place.kind.symbolName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(place.kind == .study ? Color.themeGreen : Color.themeText)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(place.name)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)
                    .fixedSize(horizontal: false, vertical: true)

                Text(place.kind.title + (place.address.map { " · " + $0 } ?? ""))
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.55))
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - 标签

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle(L10n.string("标签"), subtitle: L10n.string("给未来的自己一个提示；只存在这台手机。"))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8)],
                      alignment: .leading,
                      spacing: 8) {
                ForEach(allTags, id: \.self) { tag in
                    tagChip(tag)
                }
            }

            HStack(spacing: 8) {
                TextField(L10n.string("添加标签，例如：插座多"), text: $customTagInput)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .background(Color.themeCard)
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.themeBorder.opacity(0.45), lineWidth: 1)
                    )
                    .submitLabel(.done)
                    .onSubmit {
                        addCustomTag()
                    }

                Button(action: addCustomTag) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color.themeCard)
                        .frame(width: 36, height: 36)
                        .background(customTagInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ? Color.themeBorder.opacity(0.5)
                                    : Color.themeGreen)
                        .cornerRadius(10)
                }
                .buttonStyle(.plain)
                .disabled(customTagInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var allTags: [String] {
        var result = Self.suggestedTags
        for tag in customTags where !result.contains(tag) {
            result.append(tag)
        }
        return result
    }

    private func tagChip(_ tag: String) -> some View {
        let selected = selectedTags.contains(tag)
        return Button {
            toggleTag(tag)
        } label: {
            HStack(spacing: 4) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                }
                Text(L10n.string(tag))
                    .lineLimit(1)
            }
            .font(.system(.caption, design: .rounded).weight(.semibold))
            .foregroundColor(selected ? Color.themeCard : Color.themeText.opacity(0.75))
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background(selected ? Color.themeGreen : Color.themeCard)
            .cornerRadius(9)
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(selected ? Color.clear : Color.themeBorder.opacity(0.4),
                            lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 笔记

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle(L10n.string("笔记"), subtitle: L10n.string("例如：下午比较安静、插座在墙边、低消一杯饮料。"))

            ZStack(alignment: .topLeading) {
                if note.isEmpty {
                    Text(L10n.string("写一点下次来这里会用到的东西…"))
                        .font(.system(.footnote, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.35))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 14)
                }

                TextEditor(text: $note)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 120)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
            }
            .background(Color.themeCard)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.themeBorder.opacity(0.45), lineWidth: 1)
            )
        }
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)
            Text(subtitle)
                .font(.system(.caption2, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.45))
        }
    }

    // MARK: - 动作

    private func toggleTag(_ tag: String) {
        if selectedTags.contains(tag) {
            selectedTags.remove(tag)
        } else {
            selectedTags.insert(tag)
        }
    }

    private func addCustomTag() {
        let tag = customTagInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty else { return }

        if !Self.suggestedTags.contains(tag) && !customTags.contains(tag) {
            customTags.append(tag)
        }
        selectedTags.insert(tag)
        customTagInput = ""
    }

    private var orderedSelectedTags: [String] {
        var result = Self.suggestedTags.filter { selectedTags.contains($0) }
        for tag in customTags where selectedTags.contains(tag) && !result.contains(tag) {
            result.append(tag)
        }
        for tag in selectedTags.sorted() where !result.contains(tag) {
            result.append(tag)
        }
        return result
    }

    private func save() {
        store.updatePersonalInfo(for: place, note: note, tags: orderedSelectedTags)
        dismiss()
    }
}

#if DEBUG
struct PlaceNoteEditor_Previews: PreviewProvider {
    static var previews: some View {
        PlaceNoteEditor(
            place: MapPlace(id: "preview",
                            name: "香港中央图书馆",
                            kind: .study,
                            latitude: 22.2897,
                            longitude: 114.1877,
                            address: "香港铜锣湾高士威道 66 号"),
            store: MapFavouritesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard)
        )
    }
}
#endif
