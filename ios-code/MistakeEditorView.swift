//
//  MistakeEditorView.swift
//  LetGoRunPet
//
//  新增 / 编辑错题。
//  相册用 PhotosPicker（iOS 16，不需要相册权限 key）；相机用 UIImagePickerController。
//

import SwiftUI
import PhotosUI
import UIKit

struct MistakeEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: MistakeStore

    let existing: MistakeRecord?

    @State private var title: String
    @State private var subject: String
    @State private var note: String
    @State private var tags: [String]
    @State private var existingImage: UIImage?
    @State private var newImage: UIImage?
    @State private var removeExistingImage = false

    @State private var tagInput = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isLoadingPhoto = false
    @State private var fullScreenMode: FullScreenMode?
    @State private var alertMessage: String?

    private enum FullScreenMode: Identifiable {
        case camera
        case crop(UIImage)

        var id: String {
            switch self {
            case .camera: return "camera"
            case .crop: return "crop"
            }
        }
    }

    private static let commonSubjects = ["数学", "英语", "计算机", "物理", "化学", "其他"]

    init(store: MistakeStore, existing: MistakeRecord?) {
        self.store = store
        self.existing = existing

        let initialImage = existing.flatMap { store.image(for: $0) }
        _title = State(initialValue: existing?.title ?? "")
        _subject = State(initialValue: existing?.subject ?? "")
        _note = State(initialValue: existing?.note ?? "")
        _tags = State(initialValue: existing?.tags ?? [])
        _existingImage = State(initialValue: initialImage)
    }

    var body: some View {
        ZStack {
            Color.themeBg.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                ScrollView(showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 16) {
                        photoSection
                        titleSection
                        subjectSection
                        tagSection
                        noteSection
                        tipCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
            }
        }
        .tint(Color.themeGreen)
        .onChange(of: selectedPhotoItem) { item in
            loadPhoto(item)
        }
        .fullScreenCover(item: $fullScreenMode) { mode in
            switch mode {
            case .camera:
                MistakeCameraPicker(onImage: { image in
                    newImage = image
                    removeExistingImage = false
                    fullScreenMode = nil
                }, onCancel: {
                    fullScreenMode = nil
                })
                .ignoresSafeArea()

            case .crop(let image):
                MistakeCropView(
                    image: image,
                    onCancel: {
                        fullScreenMode = nil
                    },
                    onCrop: { cropped in
                        newImage = cropped
                        removeExistingImage = false
                        fullScreenMode = nil
                    }
                )
            }
        }
        .alert("提示", isPresented: alertBinding) {
            Button("好", role: .cancel) {
                alertMessage = nil
            }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 10) {
            Button("取消") {
                dismiss()
            }
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundColor(Color.themeText.opacity(0.65))
            .buttonStyle(.plain)

            Spacer()

            Text(existing == nil ? "新增错题" : "编辑错题")
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Spacer()

            Button("保存") {
                save()
            }
            .font(.system(.subheadline, design: .rounded).weight(.bold))
            .foregroundColor(saveDisabled ? Color.themeText.opacity(0.3) : Color.themeGreen)
            .disabled(saveDisabled)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    // MARK: - 照片

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("题目图片", subtitle: nil)

            if let image = displayedImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 280)
                    .background(Color.themeCard)
                    .cornerRadius(14)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.themeBorder.opacity(0.4), lineWidth: 1)
                    )

                HStack(spacing: 8) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        actionLabel("更换", systemName: "photo.on.rectangle")
                    }

                    Button {
                        openCrop()
                    } label: {
                        actionLabel("裁剪", systemName: "crop")
                    }
                    .buttonStyle(.plain)

                    Button {
                        newImage = nil
                        removeExistingImage = true
                    } label: {
                        actionLabel("移除", systemName: "trash")
                    }
                    .buttonStyle(.plain)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundColor(Color.themeGreen)

                    Text("加一张错题照片")
                        .font(.system(.footnote, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText.opacity(0.7))

                    HStack(spacing: 8) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            actionLabel("从相册选择", systemName: "photo.on.rectangle")
                        }

                        Button {
                            openCamera()
                        } label: {
                            actionLabel("拍照", systemName: "camera")
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .background(Color.themeCard)
                .cornerRadius(14)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.themeBorder.opacity(0.55),
                                      style: StrokeStyle(lineWidth: 1.3, dash: [6, 4]))
                )
            }

            if isLoadingPhoto {
                HStack(spacing: 6) {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("正在读取照片…")
                        .font(.system(.caption, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.55))
                }
            }
        }
    }

    private var displayedImage: UIImage? {
        if let newImage = newImage {
            return newImage
        }
        if removeExistingImage {
            return nil
        }
        return existingImage
    }

    // MARK: - 题目 / 科目

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("题目", subtitle: nil)

            TextField("例如：定积分换元法这道题", text: $title)
                .font(.system(.subheadline, design: .rounded))
                .foregroundColor(Color.themeText)
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Color.themeCard)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.themeBorder.opacity(0.55), lineWidth: 1.3)
                )
        }
    }

    private var subjectSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("科目", subtitle: nil)

            TextField("科目（例如：数学）", text: $subject)
                .font(.system(.subheadline, design: .rounded))
                .foregroundColor(Color.themeText)
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Color.themeCard)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.themeBorder.opacity(0.55), lineWidth: 1.3)
                )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Self.commonSubjects, id: \.self) { item in
                        Button {
                            subject = item
                        } label: {
                            Text(item)
                                .font(.system(.caption, design: .rounded).weight(.bold))
                                .foregroundColor(subject == item ? Color.themeCard : Color.themeText.opacity(0.7))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(subject == item ? Color.themeGreen : Color.themeCard)
                                .cornerRadius(9)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9)
                                        .stroke(subject == item ? Color.clear : Color.themeBorder.opacity(0.4),
                                                lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - 标签

    private var tagSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("标签", subtitle: nil)

            HStack(spacing: 8) {
                TextField("例如：极限、粗心、公式记录", text: $tagInput)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundColor(Color.themeText)
                    .submitLabel(.done)
                    .onSubmit {
                        addTag()
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(Color.themeCard)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.themeBorder.opacity(0.55), lineWidth: 1.3)
                    )

                Button {
                    addTag()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Color.themeCard)
                        .frame(width: 40, height: 40)
                        .background(Color.themeGreen)
                        .cornerRadius(11)
                }
                .buttonStyle(.plain)
            }

            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(tags, id: \.self) { tag in
                            HStack(spacing: 4) {
                                Text("#\(tag)")
                                    .font(.system(.caption2, design: .rounded).weight(.semibold))
                                Button {
                                    tags.removeAll(where: { $0 == tag })
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8, weight: .bold))
                                }
                                .buttonStyle(.plain)
                            }
                            .foregroundColor(Color.themeGreen)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.themeCard)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.themeBorder.opacity(0.35), lineWidth: 1)
                            )
                        }
                    }
                }
            }
        }
    }

    // MARK: - 备注

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("备注", subtitle: nil)

            ZStack(alignment: .topLeading) {
                if note.isEmpty {
                    Text("写下错因、正确思路、容易再错的地方…")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.35))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 12)
                }

                TextEditor(text: $note)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundColor(Color.themeText)
                    .frame(minHeight: 140)
                    .padding(5)
                    .scrollContentBackground(.hidden)
            }
            .background(Color.themeCard)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.themeBorder.opacity(0.55), lineWidth: 1.3)
            )
        }
    }

    // MARK: - 小提示

    private var tipCard: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "lightbulb")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color.themeYellow)
                .padding(.top, 1)

            Text("同一张图里有多道题，可以分开存成多条；之后可以再做框选裁剪。")
                .font(.system(.caption2, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(11)
        .background(Color.themeCard.opacity(0.7))
        .cornerRadius(11)
    }

    // MARK: - 操作

    private var saveDisabled: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoadingPhoto
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = existing {
            store.update(existing,
                         title: trimmedTitle,
                         subject: trimmedSubject,
                         note: trimmedNote,
                         tags: tags,
                         image: newImage,
                         removeImage: removeExistingImage)
        } else {
            store.add(title: trimmedTitle,
                      subject: trimmedSubject,
                      note: trimmedNote,
                      tags: tags,
                      image: newImage)
        }

        dismiss()
    }

    private func addTag() {
        let cleaned = tagInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        if !tags.contains(cleaned) {
            tags.append(cleaned)
        }
        tagInput = ""
    }

    private func openCamera() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            fullScreenMode = .camera
        } else {
            alertMessage = "模拟器没有相机。请用「从相册选择」，或在真机上试。"
        }
    }

    private func openCrop() {
        if let image = displayedImage {
            fullScreenMode = .crop(image)
        } else {
            alertMessage = "先选一张图片，再裁剪。"
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item = item else { return }
        isLoadingPhoto = true

        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            await MainActor.run {
                isLoadingPhoto = false
                if let data = data, let image = UIImage(data: data) {
                    newImage = image
                    removeExistingImage = false
                } else {
                    alertMessage = "读取照片失败，请换一张图试试。"
                }
                selectedPhotoItem = nil
            }
        }
    }

    // MARK: - 小工具

    private func sectionHeader(_ title: String, subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText.opacity(0.75))

            if let subtitle = subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 10, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.4))
            }
        }
    }

    private func actionLabel(_ title: String, systemName: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
            Text(title)
                .font(.system(.caption, design: .rounded).weight(.bold))
        }
        .foregroundColor(Color.themeGreen)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(Color.themeCard)
        .cornerRadius(9)
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(Color.themeBorder.opacity(0.45), lineWidth: 1)
        )
    }

    private var alertBinding: Binding<Bool> {
        Binding(
            get: { alertMessage != nil },
            set: { newValue in
                if !newValue {
                    alertMessage = nil
                }
            }
        )
    }
}

// MARK: - 相机

struct MistakeCameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) { }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: MistakeCameraPicker

        init(_ parent: MistakeCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}

// MARK: - Preview

struct MistakeEditorView_Previews: PreviewProvider {
    static var previews: some View {
        MistakeEditorView(store: MistakeStore(), existing: nil)
    }
}
