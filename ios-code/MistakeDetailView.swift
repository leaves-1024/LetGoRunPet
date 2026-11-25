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
    @EnvironmentObject var appStore: AppStore

    @ObservedObject var store: MistakeStore
    let record: MistakeRecord
    let onBack: () -> Void
    let onEdit: () -> Void

    @State private var showDeleteConfirm = false
    @State private var showImageViewer = false
    @State private var linkedOpenTask = false
    @State private var linkedEverCreatedTask = false
    @State private var planMessage = ""
    @State private var showPlanAlert = false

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
                    taskBridgeCard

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
        .onAppear {
            refreshTaskLink()
        }
        .fullScreenCover(isPresented: $showImageViewer) {
            if let image = store.image(for: record) {
                MistakeImageViewer(image: image)
            } else {
                // 圖檔遺失時不要推一個空白全螢幕（沒有下滑關閉，等於卡死）
                ZStack {
                    Color.themeBg.ignoresSafeArea()
                    VStack(spacing: 14) {
                        Image(systemName: "photo")
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundColor(Color.themeText.opacity(0.35))
                        Text(L10n.string("这张图已经不存在了"))
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(Color.themeText.opacity(0.6))
                        Button(L10n.string("关闭")) { showImageViewer = false }
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundColor(Color.themeGreen)
                    }
                }
            }
        }
        .confirmationDialog(L10n.string("删除这道错题？"),
                            isPresented: $showDeleteConfirm,
                            titleVisibility: .visible) {
            Button(L10n.string("删除"), role: .destructive) {
                // 刪檔失敗就不要離開這一頁，否則使用者以為刪掉了、其實還在。
                if store.delete(record) {
                    onBack()
                } else {
                    planMessage = store.lastError ?? L10n.string("删除失败，请稍后再试。")
                    showPlanAlert = true
                }
            }
            Button(L10n.string("取消"), role: .cancel) { }
        } message: {
            Text(L10n.string("图片和备注都会一起删除，无法恢复。"))
        }
        .alert(L10n.string("复习计划"), isPresented: $showPlanAlert) {
            Button(L10n.string("好"), role: .cancel) { }
        } message: {
            Text(planMessage)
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

            Text(L10n.string("错题详情"))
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
            .accessibilityLabel(L10n.string("编辑错题"))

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
            .accessibilityLabel(L10n.string("删除错题"))
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    // MARK: - 图片

    private func imageView(_ image: UIImage) -> some View {
        Button {
            showImageViewer = true
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 330)
                    .background(Color.themeCard)

                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 9, weight: .bold))
                    Text(L10n.string("轻点看大图"))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                }
                .foregroundColor(Color.themeCard)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.themeText.opacity(0.55))
                .cornerRadius(8)
                .padding(10)
            }
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.themeBorder.opacity(0.4), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.string("查看大图"))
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

                Text(record.needsReview ? L10n.string("待复习") : L10n.string("已复习"))
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Spacer()

                if record.needsReview {
                    Text(reviewSubtitle)
                        .font(.system(.caption2, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.5))
                } else if let nextReviewAt = record.nextReviewAt {
                    Text(L10n.format("下次复习 %@", "\(Self.dateFormatter.string(from: nextReviewAt))"))
                        .font(.system(.caption2, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.5))
                }
            }

            Text(record.needsReview
                 ? L10n.string("不用一次做完；今天只看这一道，也算进度。")
                 : L10n.format("下次复习在 %@ 天后；提前复习也会更新间隔。", "\(record.daysUntilNextReview ?? 0)"))
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)

            Button {
                // 先算这一轮是第几次，再标记：轮次单调递增，经验按轮次幂等发放
                let nextRound = (record.reviewCount ?? 0) + 1
                store.markReviewed(record)
                _ = appStore.exp.review(mistakeID: record.id, round: nextRound)
            } label: {
                Text(record.needsReview ? L10n.string("标记为已复习") : L10n.string("提前复习"))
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
                    Text(L10n.string("重新加入待复习"))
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
            return record.waitingDays == 0 ? L10n.string("今天到期") : L10n.format("已到期 %@ 天", "\(record.waitingDays)")
        }
        return record.waitingDays == 0 ? L10n.string("今天加入") : L10n.format("已经放了 %@ 天", "\(record.waitingDays)")
    }

    // MARK: - 变成今天的任务（错题 → 任务建议）

    private var mistakeID: String { record.id.uuidString }

    private var reviewMinutes: Int { 15 }

    private var taskBridgeCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 5) {
                Image(systemName: "checklist")
                    .font(.system(size: 10, weight: .bold))
                Text(L10n.string("今日任务"))
                    .font(.system(.caption, design: .rounded).weight(.bold))

                Spacer(minLength: 0)

                if linkedOpenTask {
                    Text(L10n.format("%@ 分钟 · 待完成", "\(reviewMinutes)"))
                        .font(.system(size: 10, design: .rounded))
                }
            }
            .foregroundColor(Color.themeText.opacity(0.55))

            Text(linkedOpenTask
                 ? L10n.string("已经在今天的清单里了。回到 Today 点 ▶ 就能直接开始复习。")
                 : L10n.format("把这道题放进今天的清单，%@ 分钟就够；不用一次做完。", "\(reviewMinutes)"))
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)

            Button {
                addReviewTask()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: linkedOpenTask ? "checkmark.circle.fill" : "plus.circle.fill")
                    Text(linkedOpenTask
                         ? L10n.string("已加入今天")
                         : (linkedEverCreatedTask ? L10n.string("再加入一次复习") : L10n.string("让它成为今天的任务")))
                }
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundColor(linkedOpenTask ? Color.themeGreen : Color.themeCard)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(linkedOpenTask ? Color.themeGreen.opacity(0.12) : Color.themeGreen)
                .cornerRadius(10)
            }
            .buttonStyle(.plain)
            .disabled(linkedOpenTask)

            if linkedOpenTask {
                Button {
                    GoalStorage.removeTodayReviewTask(forMistakeID: mistakeID)
                    refreshTaskLink()
                } label: {
                    Text(L10n.string("从今天移除"))
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText.opacity(0.5))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
            }

            Button {
                let count = GoalStorage.scheduleReviewPlanOnce(forMistakeID: mistakeID,
                                                           title: record.title,
                                                           subject: record.displaySubject,
                                                           minutes: reviewMinutes,
                                                           priority: record.needsReview ? .high : .medium)
                refreshTaskLink()
                planMessage = count > 0
                    ? L10n.format("已加入 %@ 個複習任務（1 / 3 / 7 / 14 天）。未來任務可在 Calendar 查看。", "\(count)")
                    : L10n.string("1 / 3 / 7 / 14 天的複習任務已經存在。")
                showPlanAlert = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.plus")
                    Text(L10n.string("安排 1/3/7/14 日複習"))
                }
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeGreen)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Color.themeGreen.opacity(0.1))
                .cornerRadius(10)
            }
            .buttonStyle(.plain)
        }
        .padding(13)
        .background(Color.themeCard)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(linkedOpenTask ? Color.themeGreen.opacity(0.45) : Color.themeBorder.opacity(0.4),
                        lineWidth: 1)
        )
    }

    private func addReviewTask() {
        GoalStorage.addTodayReviewTask(forMistakeID: mistakeID,
                                  title: record.title,
                                  subject: record.displaySubject,
                                  minutes: reviewMinutes,
                                  priority: record.needsReview ? .high : .medium)
        refreshTaskLink()
    }

    private func refreshTaskLink() {
        linkedOpenTask = GoalStorage.todayReviewTask(forMistakeID: mistakeID) != nil
        linkedEverCreatedTask = GoalStorage.hasEverCreatedTask(forMistakeID: mistakeID)
    }

    // MARK: - 备注

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 10, weight: .bold))
                Text(L10n.string("备注"))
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
                Text(L10n.string("编辑这道错题"))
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

// MARK: - 大图查看（双指放大 / 双击缩放 / 下滑关闭）

/// 错题照片常常是整张卷子，缩在详情页里看不清字，所以给一个全屏查看器。
struct MistakeImageViewer: View {
    let image: UIImage

    @Environment(\.dismiss) private var dismiss

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black
                .ignoresSafeArea()

            GeometryReader { geo in
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(magnificationGesture)
                    .simultaneousGesture(panGesture)
                    .onTapGesture(count: 2) { toggleZoom() }
            }
            .ignoresSafeArea()

            VStack(alignment: .trailing, spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Color.white.opacity(0.18))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.string("关闭大图"))

                if scale > 1.01 {
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { reset() }
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.white.opacity(0.18))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.string("还原大小"))
                }
            }
            .padding(.top, 18)
            .padding(.trailing, 18)
        }
        .overlay(alignment: .bottom) {
            if scale <= 1.01 {
                Text(L10n.string("双指放大 · 双击缩放 · 下滑关闭"))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.bottom, 26)
                    .allowsHitTesting(false)
            }
        }
    }

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = min(max(lastScale * value, 1), 6)
            }
            .onEnded { _ in
                lastScale = scale
                if scale <= 1.01 {
                    withAnimation(.easeOut(duration: 0.2)) { reset() }
                }
            }
    }

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                if scale > 1.01 {
                    offset = CGSize(width: lastOffset.width + value.translation.width,
                                    height: lastOffset.height + value.translation.height)
                } else if value.translation.height > 0 {
                    offset = CGSize(width: 0, height: value.translation.height)
                }
            }
            .onEnded { value in
                if scale > 1.01 {
                    lastOffset = offset
                } else {
                    if value.translation.height > 120 {
                        dismiss()
                    } else {
                        withAnimation(.easeOut(duration: 0.2)) { offset = .zero }
                    }
                }
            }
    }

    private func toggleZoom() {
        withAnimation(.easeInOut(duration: 0.22)) {
            if scale > 1.01 {
                reset()
            } else {
                scale = 2.5
                lastScale = 2.5
            }
        }
    }

    private func reset() {
        scale = 1
        lastScale = 1
        offset = .zero
        lastOffset = .zero
    }
}
