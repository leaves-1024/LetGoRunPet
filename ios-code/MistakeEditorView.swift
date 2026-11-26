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
import AVFoundation
import CoreTransferable
import UniformTypeIdentifiers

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
    @State private var activeAlert: EditorAlert?
    @State private var showDiscardConfirm = false
    /// 文字识别：`isRecognizing` 撑转圈，`ocrResult` 有值就弹结果面板。
    @State private var isRecognizing = false
    @State private var ocrResult: MistakeOCR.Result?
    /// 存檔中：避免連點「保存」建立兩筆（dismiss 是動畫後才生效）
    @State private var isSaving = false

    /// 一个 alert 只能有一个来源，所以把「普通提示」和「要去设置开相机」合并成同一个 item。
    private struct EditorAlert: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        var showsSettingsAction = false
    }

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
        .sheet(item: $ocrResult) { result in
            MistakeOCRSheet(
                result: result,
                onFillTitle: { text in title = text },
                onFillNote: { text in
                    let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
                    note = trimmed.isEmpty ? text : trimmed + "\n" + text
                }
            )
        }
        .alert(item: $activeAlert) { alert in
            if alert.showsSettingsAction {
                return Alert(title: Text(alert.title),
                             message: Text(alert.message),
                             primaryButton: .default(Text(L10n.string("去设置"))) { openAppSettings() },
                             secondaryButton: .cancel(Text(L10n.string("取消"))))
            }
            return Alert(title: Text(alert.title),
                         message: Text(alert.message),
                         dismissButton: .default(Text(L10n.string("好"))))
        }
        .confirmationDialog(L10n.string("放弃这次的修改？"),
                            isPresented: $showDiscardConfirm,
                            titleVisibility: .visible) {
            Button(L10n.string("放弃修改"), role: .destructive) { dismiss() }
            Button(L10n.string("继续编辑"), role: .cancel) { }
        } message: {
            Text(L10n.string("关掉之后，这次填的题目、备注和标签都不会保存。"))
        }
        // 有未保存内容时，挡住下滑关闭，避免手滑丢数据。
        .interactiveDismissDisabled(hasUnsavedChanges)
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 10) {
            Button(L10n.string("取消")) {
                attemptCancel()
            }
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundColor(Color.themeText.opacity(0.65))
            .buttonStyle(.plain)

            Spacer()

            Text(existing == nil ? L10n.string("新增错题") : L10n.string("编辑错题"))
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Spacer()

            Button(L10n.string("保存")) {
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
            sectionHeader(L10n.string("题目图片"), subtitle: nil)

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
                        actionLabel(L10n.string("更换"), systemName: "photo.on.rectangle")
                    }

                    Button {
                        openCrop()
                    } label: {
                        actionLabel(L10n.string("裁剪"), systemName: "crop")
                    }
                    .buttonStyle(.plain)

                    Button {
                        newImage = nil
                        removeExistingImage = true
                    } label: {
                        actionLabel(L10n.string("移除"), systemName: "trash")
                    }
                    .buttonStyle(.plain)
                }

                ocrButton
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundColor(Color.themeGreen)

                    Text(L10n.string("加一张错题照片"))
                        .font(.system(.footnote, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText.opacity(0.7))

                    HStack(spacing: 8) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            actionLabel(L10n.string("从相册选择"), systemName: "photo.on.rectangle")
                        }

                        Button {
                            openCamera()
                        } label: {
                            actionLabel(L10n.string("拍照"), systemName: "camera")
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
                    Text(L10n.string("正在读取照片…"))
                        .font(.system(.caption, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.55))
                }
            }
        }
    }

    /// 文字识别入口：只对有图的错题显示（没图没什么可认的）。
    private var ocrButton: some View {
        Button {
            runOCR()
        } label: {
            HStack(spacing: 6) {
                if isRecognizing {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text(L10n.string("正在识别文字…"))
                } else {
                    Image(systemName: "text.viewfinder")
                    Text(L10n.string("识别文字"))
                }
            }
            .font(.system(.footnote, design: .rounded).weight(.bold))
            .foregroundColor(Color.themeGreen)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(Color.themeCard)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.themeBorder.opacity(0.4), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isRecognizing)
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
            sectionHeader(L10n.string("题目"), subtitle: nil)

            TextField(L10n.string("例如：定积分换元法这道题"), text: $title)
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
            sectionHeader(L10n.string("科目"), subtitle: nil)

            TextField(L10n.string("科目（例如：数学）"), text: $subject)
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
                            Text(L10n.subject(item))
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
            sectionHeader(L10n.string("标签"), subtitle: nil)

            HStack(spacing: 8) {
                TextField(L10n.string("例如：极限、粗心、公式记录"), text: $tagInput)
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
            sectionHeader(L10n.string("备注"), subtitle: nil)

            ZStack(alignment: .topLeading) {
                if note.isEmpty {
                    Text(L10n.string("写下错因、正确思路、容易再错的地方…"))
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

            Text(L10n.string("同一张图里有多道题，可以分开存成多条；之后可以再做框选裁剪。"))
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
        // 連點「保存」不要存成兩筆：dismiss() 是動畫後才生效，中間沒有閘門。
        guard !isSaving else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        isSaving = true

        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = existing {
            let saved = store.update(existing,
                                     title: trimmedTitle,
                                     subject: trimmedSubject,
                                     note: trimmedNote,
                                     tags: tags,
                                     image: newImage,
                                     removeImage: removeExistingImage)
            if saved {
                dismiss()
            } else {
                isSaving = false
                showAlert(L10n.string("保存失败"),
                          store.lastError ?? L10n.string("写入失败，内容还留在这一页，请重试一次。"))
            }
        } else {
            let newID = store.add(title: trimmedTitle,
                                  subject: trimmedSubject,
                                  note: trimmedNote,
                                  tags: tags,
                                  image: newImage)
            if newID != nil {
                dismiss()
            } else {
                isSaving = false
                showAlert(L10n.string("保存失败"),
                          store.lastError ?? L10n.string("写入失败，内容还留在这一页，请重试一次。"))
            }
        }
    }

    /// 有改动时不要直接关页，先问一句。
    private var hasUnsavedChanges: Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let existing = existing else {
            return !trimmedTitle.isEmpty
                || !trimmedSubject.isEmpty
                || !trimmedNote.isEmpty
                || !tags.isEmpty
                || newImage != nil
        }

        return trimmedTitle != existing.title
            || trimmedSubject != existing.subject
            || trimmedNote != existing.note
            || tags != existing.tags
            || newImage != nil
            || removeExistingImage
    }

    private func attemptCancel() {
        if hasUnsavedChanges {
            showDiscardConfirm = true
        } else {
            dismiss()
        }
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
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            showAlert(L10n.string("模拟器没有相机"),
                      L10n.string("请用「从相册选择」，或在真机上试。"))
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            fullScreenMode = .camera

        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        fullScreenMode = .camera
                    } else {
                        activeAlert = EditorAlert(
                            title: L10n.string("需要相机权限"),
                            message: L10n.string("没有相机权限就拍不了错题。可以到设置里打开「相机」，或改用「从相册选择」。"),
                            showsSettingsAction: true
                        )
                    }
                }
            }

        case .denied, .restricted:
            activeAlert = EditorAlert(
                title: L10n.string("相机权限被关闭了"),
                message: L10n.string("可以到设置里重新打开「相机」，或者直接用「从相册选择」加图。"),
                showsSettingsAction: true
            )

        @unknown default:
            fullScreenMode = .camera
        }
    }

    private func openCrop() {
        if let image = displayedImage {
            fullScreenMode = .crop(image)
        } else {
            showAlert(L10n.string("还没有图片"), L10n.string("先选一张图片，再裁剪。"))
        }
    }

    /// 识别当前图里的文字：认到就弹结果面板，认不到就说清楚，不要静默失败。
    private func runOCR() {
        guard let image = displayedImage, !isRecognizing else { return }
        isRecognizing = true
        MistakeOCR.recognize(image) { result in
            isRecognizing = false
            if result.isEmpty {
                activeAlert = EditorAlert(
                    title: L10n.string("识别文字"),
                    message: L10n.string("没识别到文字，换一张更清楚的图，或者手动输入。")
                )
            } else {
                ocrResult = result
            }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item = item else { return }
        isLoadingPhoto = true

        Task {
            // iOS 16 上 `loadTransferable(type: Data.self)` 对 HEIC / iCloud 图经常直接返回 nil
            // （模拟器自带的 IMG_0006.HEIC 就能复现），所以先用 FileRepresentation 拷文件出来读，
            // 不行再退回 Data。
            var image: UIImage?
            var firstError: Error?

            do {
                if let file = try await item.loadTransferable(type: PhotoFileTransfer.self) {
                    let data = try Data(contentsOf: file.url)
                    image = UIImage(data: data)
                    try? FileManager.default.removeItem(at: file.url)
                }
            } catch {
                firstError = error
            }

            if image == nil {
                do {
                    if let data = try await item.loadTransferable(type: Data.self) {
                        image = UIImage(data: data)
                    }
                } catch {
                    firstError = firstError ?? error
                }
            }

            #if DEBUG
            if image == nil {
                print("PHOTO-LOAD failed types=\(item.supportedContentTypes.map { $0.identifier }) error=\(firstError.map { "\($0)" } ?? "nil")")
            }
            #endif

            await MainActor.run {
                isLoadingPhoto = false
                if let image = image {
                    newImage = image
                    removeExistingImage = false
                } else {
                    showAlert(L10n.string("读取照片失败"), L10n.string("请换一张图试试。"))
                }
                selectedPhotoItem = nil
            }
        }
    }

    private func showAlert(_ title: String, _ message: String) {
        activeAlert = EditorAlert(title: title, message: message)
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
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
}

// MARK: - 从相册取图

/// PhotosPicker 的取图通道：先把原图文件拷到临时目录再读，避开 `loadTransferable(Data.self)` 返 nil 的老问题。
struct PhotoFileTransfer: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .image) { item in
            SentTransferredFile(item.url)
        } importing: { received in
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(received.file.pathExtension)
            try? FileManager.default.removeItem(at: copy)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PhotoFileTransfer(url: copy)
        }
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
