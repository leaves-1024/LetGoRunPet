//
//  MistakeOCR.swift
//  LetGoRunPet
//
//  错题图片的文字识别。
//
//  用系统的 Vision 框架在本机跑：不联网、不上传照片、不引第三方 SDK
//  （符合 AGENTS.md §7：优先用系统框架 + 免费公开 API）。
//
//  只做「帮用户少打几个字」：印刷体中文/英文识别得不错，手写和数学公式很差，
//  所以 UI 上叫「识别文字」而不是「识题」，认到的字可以填进题目或备注，
//  认不到就明确提示，不假装认得。
//

import SwiftUI
import UIKit
import Vision

// MARK: - 识别

enum MistakeOCR {

    struct Result: Identifiable {
        let id = UUID()
        let lines: [String]

        var text: String { lines.joined(separator: "\n") }
        var isEmpty: Bool { lines.isEmpty }

        /// 最长的一行当题目候补：题目框放不下太多字，所以截到 60 个字。
        var titleCandidate: String {
            let best = lines
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .max { $0.count < $1.count } ?? ""
            return best.count > 60 ? String(best.prefix(60)) : best
        }
    }

    /// 识别一张图，回调固定回主线程。
    static func recognize(_ image: UIImage, completion: @escaping (Result) -> Void) {
        guard let cgImage = image.cgImage ?? renderCGImage(image) else {
            completion(Result(lines: []))
            return
        }

        let request = VNRecognizeTextRequest { request, _ in
            let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
            let lines = observations
                .compactMap { $0.topCandidates(1).first?.string }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            DispatchQueue.main.async { completion(Result(lines: lines)) }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        // 中英混排的题目很常见，三种都开着，Vision 自己挑。
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

        DispatchQueue.global(qos: .userInitiated).async {
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                DispatchQueue.main.async { completion(Result(lines: [])) }
            }
        }
    }

    /// 相机/相册拿到的 UIImage 一般都有 cgImage；没有就自己画一张。
    private static func renderCGImage(_ image: UIImage) -> CGImage? {
        let renderer = UIGraphicsImageRenderer(size: image.size)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }.cgImage
    }
}

// MARK: - 结果面板

/// 识别结果：原文给她看，下面三个动作——填题目、加备注、复制。
struct MistakeOCRSheet: View {
    let result: MistakeOCR.Result
    let onFillTitle: (String) -> Void
    let onFillNote: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                Text(result.text)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundColor(Color.themeText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(16)
            }
            .background(Color.themeCard)
            .cornerRadius(16)
            .padding(.horizontal, 16)

            actions
        }
        .padding(.bottom, 12)
        .background(Color.themeBg.ignoresSafeArea())
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.string("识别结果"))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)
                Text(result.titleCandidate)
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 24))
                    .foregroundColor(Color.themeText.opacity(0.35))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
    }

    private var actions: some View {
        VStack(spacing: 8) {
            primaryButton(L10n.string("填入题目"), systemName: "text.cursor") {
                onFillTitle(result.titleCandidate)
                dismiss()
            }

            HStack(spacing: 8) {
                secondaryButton(L10n.string("填入备注"), systemName: "note.text") {
                    onFillNote(result.text)
                    dismiss()
                }

                secondaryButton(copied ? L10n.string("已复制") : L10n.string("全部复制"),
                                systemName: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = result.text
                    copied = true
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    private func primaryButton(_ title: String, systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemName)
                Text(title)
            }
            .font(.system(.headline, design: .rounded).weight(.bold))
            .foregroundColor(Color.themeCard)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(Color.themeGreen)
            .cornerRadius(14)
        }
        .buttonStyle(.plain)
    }

    private func secondaryButton(_ title: String, systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemName)
                Text(title)
            }
            .font(.system(.subheadline, design: .rounded).weight(.bold))
            .foregroundColor(Color.themeText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.themeCard)
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.themeBorder.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
