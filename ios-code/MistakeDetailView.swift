//
//  MistakeDetailView.swift
//  LetGoRunPet
//
//  髞咎｢倩ｯｦ諠・ｼ壼､ｧ蝗ｾ縲・｢倡岼縲∫ｧ醍岼 / 譬・ｭｾ縲∝､・ｳｨ縲∝､堺ｹ迥ｶ諤√・//  荳榊ｼｹ sheet・檎峩謗･蝨ｨ髞咎｢俶悽驥・master-detail 蛻・困縲・//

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
            }
        }
        .confirmationDialog("蛻髯､霑咎％髞咎｢假ｼ・,
                            isPresented: $showDeleteConfirm,
                            titleVisibility: .visible) {
            Button("蛻髯､", role: .destructive) {
                store.delete(record)
                onBack()
            }
            Button("蜿匁ｶ・, role: .cancel) { }
        } message: {
            Text("蝗ｾ迚・柱螟・ｳｨ驛ｽ莨壻ｸ襍ｷ蛻髯､・梧裏豕墓△螟阪・)
        }
        .alert("螟堺ｹ隶｡蛻・, isPresented: $showPlanAlert) {
            Button("螂ｽ", role: .cancel) { }
        } message: {
            Text(planMessage)
        }
    }

    // MARK: - 鬘ｶ驛ｨ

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

            Text("髞咎｢倩ｯｦ諠・)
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
            .accessibilityLabel("郛冶ｾ鷹漠鬚・)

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
            .accessibilityLabel("蛻髯､髞咎｢・)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    // MARK: - 蝗ｾ迚・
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
                    Text("霓ｻ轤ｹ逵句､ｧ蝗ｾ")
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
        .accessibilityLabel("譟･逵句､ｧ蝗ｾ")
    }

    // MARK: - 譬・｢・/ 譬・ｭｾ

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

    // MARK: - 螟堺ｹ迥ｶ諤・
    private var reviewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: record.needsReview ? "clock.fill" : "checkmark.circle.fill")
                    .foregroundColor(record.needsReview ? Color.themeYellow : Color.themeGreen)

                Text(record.needsReview ? "蠕・､堺ｹ" : "蟾ｲ螟堺ｹ")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Spacer()

                if record.needsReview {
                    Text(reviewSubtitle)
                        .font(.system(.caption2, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.5))
                } else if let nextReviewAt = record.nextReviewAt {
                    Text("荳区ｬ｡螟堺ｹ \(Self.dateFormatter.string(from: nextReviewAt))")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.5))
                }
            }

            Text(record.needsReview
                 ? "荳咲畑荳谺｡蛛壼ｮ鯉ｼ帑ｻ雁､ｩ蜿ｪ逵玖ｿ吩ｸ驕難ｼ御ｹ溽ｮ苓ｿ帛ｺｦ縲・
                 : "荳区ｬ｡螟堺ｹ蝨ｨ \(record.daysUntilNextReview ?? 0) 螟ｩ蜷趣ｼ帶署蜑榊､堺ｹ荵滉ｼ壽峩譁ｰ髣ｴ髫斐・)
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)

            Button {
                // 蜈育ｮ苓ｿ吩ｸ霓ｮ譏ｯ隨ｬ蜃谺｡・悟・譬・ｮｰ・夊ｽｮ谺｡蜊戊ｰ・貞｢橸ｼ檎ｻ城ｪ梧潔霓ｮ谺｡蟷らｭ牙書謾ｾ
                let nextRound = (record.reviewCount ?? 0) + 1
                store.markReviewed(record)
                _ = appStore.exp.review(mistakeID: record.id, round: nextRound)
            } label: {
                Text(record.needsReview ? "譬・ｮｰ荳ｺ蟾ｲ螟堺ｹ" : "謠仙燕螟堺ｹ")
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
                    Text("驥肴眠蜉蜈･蠕・､堺ｹ")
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
            return record.waitingDays == 0 ? "莉雁､ｩ蛻ｰ譛・ : "蟾ｲ蛻ｰ譛・\(record.waitingDays) 螟ｩ"
        }
        return record.waitingDays == 0 ? "莉雁､ｩ蜉蜈･" : "蟾ｲ扈乗叛莠・\(record.waitingDays) 螟ｩ"
    }

    // MARK: - 蜿俶・莉雁､ｩ逧・ｻｻ蜉｡・磯漠鬚・竊・莉ｻ蜉｡蟒ｺ隶ｮ・・
    private var mistakeID: String { record.id.uuidString }

    private var reviewMinutes: Int { 15 }

    private var taskBridgeCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 5) {
                Image(systemName: "checklist")
                    .font(.system(size: 10, weight: .bold))
                Text("莉頑律莉ｻ蜉｡")
                    .font(.system(.caption, design: .rounded).weight(.bold))

                Spacer(minLength: 0)

                if linkedOpenTask {
                    Text("\(reviewMinutes) 蛻・帖 ﾂｷ 蠕・ｮ梧・")
                        .font(.system(size: 10, design: .rounded))
                }
            }
            .foregroundColor(Color.themeText.opacity(0.55))

            Text(linkedOpenTask
                 ? "蟾ｲ扈丞惠莉雁､ｩ逧・ｸ・黒驥御ｺ・ょ屓蛻ｰ Today 轤ｹ 笆ｶ 蟆ｱ閭ｽ逶ｴ謗･蠑蟋句､堺ｹ縲・
                 : "謚願ｿ咎％鬚俶叛霑帑ｻ雁､ｩ逧・ｸ・黒・圭(reviewMinutes) 蛻・帖蟆ｱ螟滂ｼ帑ｸ咲畑荳谺｡蛛壼ｮ後・)
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)

            Button {
                addReviewTask()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: linkedOpenTask ? "checkmark.circle.fill" : "plus.circle.fill")
                    Text(linkedOpenTask
                         ? "蟾ｲ蜉蜈･莉雁､ｩ"
                         : (linkedEverCreatedTask ? "蜀榊刈蜈･荳谺｡螟堺ｹ" : "隶ｩ螳・・荳ｺ莉雁､ｩ逧・ｻｻ蜉｡"))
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
                    GoalStorage.removeOpenTask(forMistakeID: mistakeID)
                    refreshTaskLink()
                } label: {
                    Text("莉惹ｻ雁､ｩ遘ｻ髯､")
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText.opacity(0.5))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
            }

            Button {
                let count = GoalStorage.scheduleReviewPlan(forMistakeID: mistakeID,
                                                           title: record.title,
                                                           subject: record.displaySubject,
                                                           minutes: reviewMinutes,
                                                           priority: record.needsReview ? .high : .medium)
                planMessage = count > 0
                    ? "蟾ｲ蜉蜈･ \(count) 蛟玖､・ｿ剃ｻｻ蜍呻ｼ・ / 3 / 7 / 14 螟ｩ・峨よ悴萓・ｻｻ蜍吝庄蝨ｨ Calendar 譟･逵九・
                    : "1 / 3 / 7 / 14 螟ｩ逧・､・ｿ剃ｻｻ蜍吝ｷｲ邯灘ｭ伜惠縲・
                showPlanAlert = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.plus")
                    Text("螳画賜 1/3/7/14 譌･隍・ｿ・)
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
        GoalStorage.addReviewTask(forMistakeID: mistakeID,
                                  title: record.title,
                                  subject: record.displaySubject,
                                  minutes: reviewMinutes,
                                  priority: record.needsReview ? .high : .medium)
        refreshTaskLink()
    }

    private func refreshTaskLink() {
        linkedOpenTask = GoalStorage.openTask(forMistakeID: mistakeID) != nil
        linkedEverCreatedTask = GoalStorage.hasEverCreatedTask(forMistakeID: mistakeID)
    }

    // MARK: - 螟・ｳｨ

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 10, weight: .bold))
                Text("螟・ｳｨ")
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

    // MARK: - 蠎暮Κ

    private var actionButtons: some View {
        Button(action: onEdit) {
            HStack(spacing: 6) {
                Image(systemName: "pencil")
                Text("郛冶ｾ題ｿ咎％髞咎｢・)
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

// MARK: - 螟ｧ蝗ｾ譟･逵具ｼ亥曙謖・叛螟ｧ / 蜿悟・郛ｩ謾ｾ / 荳区ｻ大・髣ｭ・・
/// 髞咎｢倡・迚・ｸｸ蟶ｸ譏ｯ謨ｴ蠑蜊ｷ蟄撰ｼ檎ｼｩ蝨ｨ隸ｦ諠・｡ｵ驥檎恚荳肴ｸ・ｭ暦ｼ梧園莉･扈吩ｸ荳ｪ蜈ｨ螻乗衍逵句勣縲・struct MistakeImageViewer: View {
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
                .accessibilityLabel("蜈ｳ髣ｭ螟ｧ蝗ｾ")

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
                    .accessibilityLabel("霑伜次螟ｧ蟆・)
                }
            }
            .padding(.top, 18)
            .padding(.trailing, 18)
        }
        .overlay(alignment: .bottom) {
            if scale <= 1.01 {
                Text("蜿梧欠謾ｾ螟ｧ ﾂｷ 蜿悟・郛ｩ謾ｾ ﾂｷ 荳区ｻ大・髣ｭ")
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
