//
//  SkinCharacter.swift
//  LetGoRunPet
//
//  唯一的内置皮肤渲染器。
//  S1：身体 + 常态头 + 按压头 三层写死。
//  S2a：改成按 character.json 的 layers[] 数据驱动（后发 / 尾巴 / 耳朵 / 侧发 / 头顶挂件）。
//  S2b：待机动画 —— 呼吸、眨眼、尾巴摆、耳朵抖、挂件浮动。
//
//  头部永远特殊处理：它要跟着表情换图，且是「常态 + 按压」双层淡入。
//  图层顺序：z 小的先画。命中区：身体铺满，头一个圆，互不抢事件。
//

import SwiftUI
import UIKit

/// 宠物的表情状态（S2d）。同一时刻只有一个，由 PetView 按优先级算出来。
enum PetExpression: Equatable {
    /// 常态
    case idle
    /// 手指按住
    case pressed
    /// 摸头（摩擦 / 长按）
    case petted
    /// 开心（连点、刚完成目标）
    case happy
    /// 难过（断签回归）
    case sad
    /// 困倦（当天没专注且已到深夜）
    case sleepy
}

struct SkinCharacter: View {
    let skin: SkinDefinition
    let assets: SkinAssets
    let expression: PetExpression

    /// 手指在头上移动（translation 是相对按下点的累计位移）
    var onHeadDragChange: (CGSize) -> Void = { _ in }
    /// 手指离开头部
    var onHeadDragEnd: (CGSize) -> Void = { _ in }
    var onBody: () -> Void = {}

    // MARK: 待机动画状态

    /// 呼吸（身体 1.0 ↔ 1.012）
    @State private var breathe = false
    /// 摆动类图层（尾巴）往复
    @State private var sway = false
    /// 浮动类图层（头顶挂件）上下
    @State private var bob = false
    /// 抖动类图层（耳朵）快速小幅
    @State private var twitch = false
    /// 眨眼瞬间
    @State private var isBlinking = false

    var body: some View {
        ZStack {
            // ---- 视觉层（点不到）----
            ZStack {
                ForEach(assets.layers.indices, id: \.self) { index in
                    layerView(assets.layers[index])
                }
            }
            .allowsHitTesting(false)

            // ---- 交互层 ----
            Color.clear
                .contentShape(Rectangle())
                .gesture(TapGesture().onEnded { onBody() })

            Color.clear
                .frame(width: skin.tuning.hitSize, height: skin.tuning.hitSize)
                .contentShape(Circle())
                .offset(skin.tuning.hitOffsetCG)
                .gesture(headGesture)
        }
        // 注意：这里不要再加 .drawingGroup()。
        // 它按「布局尺寸」开离屏缓冲区，而头部/身体是靠 offset 画到边界外的，
        // 一加就会被裁掉（橘猫耳朵、爪子被切就是这么来的）。
        .frame(width: 320, height: 340)
        .onAppear(perform: startIdleAnimations)
        .task { await runBlinkLoop() }
    }

    // MARK: - 待机动画

    private func startIdleAnimations() {
        // 呼吸：3.4 秒一个来回
        withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) {
            breathe = true
        }
        // 尾巴：2.7 秒一个来回
        withAnimation(.easeInOut(duration: 2.7).repeatForever(autoreverses: true)) {
            sway = true
        }
        // 挂件：2 秒一个来回
        withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
            bob = true
        }
        // 耳朵：0.9 秒一个来回
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            twitch = true
        }
    }

    /// 每 3–7 秒眨一次眼，持续 120ms；有眨眼帧才会播
    private func runBlinkLoop() async {
        guard assets.headBlink != nil else { return }
        // 只在常态下眨眼；其他表情期间不眨眼
        while !Task.isCancelled {
            let wait = UInt64(Double.random(in: 3...7) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: wait)
            await MainActor.run { isBlinking = true }
            try? await Task.sleep(nanoseconds: 120_000_000)
            await MainActor.run { isBlinking = false }
        }
    }

    // MARK: - 单层渲染

    @ViewBuilder
    private func layerView(_ item: LoadedLayer) -> some View {
        if item.isHead {
            headLayer
        } else {
            accessoryLayer(item)
        }
    }

    private var headLayer: some View {
        // 四层常驻，只切透明度，避免图片销毁重建导致闪白
        ZStack {
            baseImage(assets.headNormal)
                .opacity(opacity(for: .normal))

            baseImage(assets.headPressed)
                .opacity(opacity(for: .pressed))

            if let pet = assets.headPet {
                baseImage(pet)
                    .opacity(opacity(for: .pet))
            }

            if let blink = assets.headBlink {
                baseImage(blink)
                    .opacity(opacity(for: .blink))
            }
        }
        .animation(.easeInOut(duration: 0.12), value: expression)
        .animation(.easeInOut(duration: 0.08), value: isBlinking)
        .scaleEffect(skin.tuning.headScale)
        .offset(skin.tuning.headOffsetCG)
        // 按下时头往下沉一点，比只换图有反馈
        .offset(y: pressedSink)
    }

    /// 按下时头下沉的距离（画布高度的 3%）
    private var pressedSink: CGFloat {
        expression == .pressed ? skin.canvas * 0.03 : 0
    }

    /// 拼装皮肤（layers 非空）的身体素材已经和头画在同一张画布上，
    /// 身体再套调参的缩放/偏移会错位，所以只对非拼装皮肤生效。
    /// 头不受这条限制：头要按各套皮肤微调才能和后发贴齐。
    private var usesLayers: Bool { !(skin.layers ?? []).isEmpty }

    private enum HeadSlot { case normal, pressed, pet, blink }

    /// 每张头部图当前该不该亮
    private func opacity(for slot: HeadSlot) -> Double {
        switch expression {
        case .idle:
            if isBlinking, assets.headBlink != nil {
                return slot == .blink ? 1 : 0
            }
            return slot == .normal ? 1 : 0

        case .pressed, .happy:
            return slot == .pressed ? 1 : 0

        case .petted, .sad:
            if assets.headPet != nil { return slot == .pet ? 1 : 0 }
            return slot == .pressed ? 1 : 0

        case .sleepy:
            if assets.headBlink != nil { return slot == .blink ? 1 : 0 }
            return slot == .normal ? 1 : 0
        }
    }

    private func accessoryLayer(_ item: LoadedLayer) -> some View {
        let isBody = (item.layer?.image == skin.bodyName)
        let motion = item.layer?.motionKind ?? "none"
        let amplitude = item.layer?.amplitudeValue ?? 5
        let pivot = item.layer?.pivotCG ?? .center
        let mirrored = item.layer?.mirrored ?? false

        return baseImage(accessoryImage(item))
            .scaleEffect(isBody && !usesLayers ? skin.tuning.bodyScale : 1)
            .offset(isBody && !usesLayers ? skin.tuning.bodyOffsetCG : .zero)
            .scaleEffect(x: mirrored ? -1 : 1, y: 1)
            .rotationEffect(rotation(for: motion, amplitude: amplitude), anchor: pivot)
            .offset(y: bobOffset(for: motion))
            .scaleEffect(breatheScale(for: motion))
    }

    private func accessoryImage(_ item: LoadedLayer) -> UIImage {
        // 挂件眨眼帧（头顶螃蟹）
        if let blinkName = item.layer?.blinkImage,
           isBlinking,
           let blink = SkinCatalog.shared.image(named: blinkName, in: skin) {
            return blink
        }
        return item.image
    }

    private func rotation(for motion: String, amplitude: CGFloat) -> Angle {
        switch motion {
        case "sway":   return .degrees(sway ? amplitude : -amplitude)
        case "twitch": return .degrees(twitch ? amplitude : -amplitude)
        default:       return .zero
        }
    }

    private func bobOffset(for motion: String) -> CGFloat {
        motion == "bob" ? (bob ? -3 : 0) : 0
    }

    private func breatheScale(for motion: String) -> CGFloat {
        motion == "breathe" ? (breathe ? 1.012 : 1.0) : 1.0
    }

    /// 一张素材按该皮肤的 canvas 边长等比铺开（定位全靠素材本身的留白）
    private func baseImage(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(width: skin.canvas, height: skin.canvas)
    }

    private var headGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in onHeadDragChange(value.translation) }
            .onEnded { value in onHeadDragEnd(value.translation) }
    }
}
