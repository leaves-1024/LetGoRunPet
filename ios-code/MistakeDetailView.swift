//
//  MistakeDetailView.swift
//  LetGoRunPet
//
//  错题详情：大图、题目、科目 / 标签、备注、复习状态。
//  不弹 sheet，直接在错题本里 master-detail 切换。
//

import SwiftUI
import UIKit

struct MistakeDetailView: View {
    @ObservedObject var store: MistakeStore
    let record: MistakeRecord
    let onBack: () -> Void
    let onEdit: () -> Void

    @State private var showDeleteConfirm = false

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_HK")
        formatter.dateFormat = "yyyy/M/d"
        return formatter
    }()

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    if let image = store.image(for: record) {
                        imageView(image)
                    }

                    titleBlock
                    metaBlock
                    reviewCard

                    if !record.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        noteCard
                    }

                    actionButtons
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
        .background(Color.themeBg)
        .tint(Color.themeGreen)
        .confirmationDialog("删除这道错题？",
                            isPresented: $showDeleteConfirm,
                            titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                store.delete(record)
                onBack()
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("图片和备注都会一起删除，无法恢复。")
        }
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color.themeText)
                    .frame(width: 34, height: 34)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            Text("错题详情")
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Spacer()

            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color.themeText)
                    .frame(width: 34, height: 34)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("编辑错题")

            Button {
                showDeleteConfirm = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color.themeText.opacity(0.7))
                    .frame(width: 34, height: 34)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除错题")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    // MARK: - 图片

    private func imageView(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity)
            .frame(maxHeight: 330)
            .background(Color.themeCard)
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.themeBorder.opacity(0.4), lineWidth: 1)
            )
    }

    // MARK: - 标题 / 标签

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(record.title)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Text(record.displaySubject)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(Color.themeCard)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.themeGreen)
                    .cornerRadius(6)

                Text(Self.dateFormatter.string(from: record.createdAt))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.5))

                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var metaBlock: some View {
        if !record.tags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(record.tags, id: \.self) { tag in
                        Text("#\(tag)")
                            .font(.system(.caption2, design: .rounded).weight(.semibold))
                            .foregroundColor(Color.themeGreen)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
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

    // MARK: - 复习状态

    private var reviewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: record.needsReview ? "clock.fill" : "checkmark.circle.fill")
                    .foregroundColor(record.needsReview ? Color.themeYellow : Color.themeGreen)

                Text(record.needsReview ? "待复习" : "已复习")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Spacer()

                if record.needsReview {
                    Text(reviewSubtitle)
                        .font(.system(.caption2, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.5))
                } else if let nextReviewAt = record.nextReviewAt {
                    Text("下次复习 \(Self.dateFormatter.string(from: nextReviewAt))")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.5))
                }
            }

            Text(record.needsReview
                 ? "不用一次做完；今天只看这一道，也算进度。"
                 : "下次复习在 \(record.daysUntilNextReview ?? 0) 天后；提前复习也会更新间隔。")
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)

            Button {
                store.markReviewed(record)
            } label: {
                Text(record.needsReview ? "标记为已复习" : "提前复习")
                    .font(.system(.footnote, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeCard)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.themeGreen)
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)

            if !record.needsReview {
                Button {
                    store.markNeedsReview(record)
                } label: {
                    Text("重新加入待复习")
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeGreen)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(13)
        .background(Color.themeCard)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(record.needsReview
                        ? Color.themeYellow.opacity(0.6)
                        : Color.themeBorder.opacity(0.4),
                        lineWidth: 1)
        )
    }

    private var reviewSubtitle: String {
        if record.reviewedAt != nil {
            return record.waitingDays == 0 ? "今天到期" : "已到期 \(record.waitingDays) 天"
        }
        return record.waitingDays == 0 ? "今天加入" : "已经放了 \(record.waitingDays) 天"
    }

    // MARK: - 备注

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 10, weight: .bold))
                Text("备注")
                    .font(.system(.caption, design: .rounded).weight(.bold))
            }
            .foregroundColor(Color.themeText.opacity(0.5))

            Text(record.note)
                .font(.system(.subheadline, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.85))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.themeBorder.opacity(0.4), lineWidth: 1)
        )
    }

    // MARK: - 底部

    private var actionButtons: some View {
        Button(action: onEdit) {
            HStack(spacing: 6) {
                Image(systemName: "pencil")
                Text("编辑这道错题")
            }
            .font(.system(.footnote, design: .rounded).weight(.bold))
            .foregroundColor(Color.themeText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.themeCard)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1.2)
            )
        }
        .buttonStyle(.plain)
    }
}
