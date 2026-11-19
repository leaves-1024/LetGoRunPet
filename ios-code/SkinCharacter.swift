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

struct SkinCharacter: View {
    let skin: SkinDefinition
    let assets: SkinAssets
    let pressed: Bool

    var onHeadDown: () -> Void = {}
    var onHeadUp: () -> Void = {}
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
        // 常态 / 按压 / 眨眼三层常驻，只切透明度（避免图片销毁重建导致闪白）
        return ZStack {
            baseImage(assets.headNormal)
                .opacity(expressionIsNormal ? 1 : 0)

            baseImage(assets.headPressed)
                .opacity(pressed ? 1 : 0)

            if let blink = assets.headBlink {
                baseImage(blink)
                    .opacity(isBlinking && !pressed ? 1 : 0)
            }
        }
        .animation(.easeInOut(duration: 0.1), value: pressed)
        .animation(.easeInOut(duration: 0.08), value: isBlinking)
        .scaleEffect(skin.tuning.headScale)
        .offset(skin.tuning.headOffsetCG)
    }

    private var expressionIsNormal: Bool {
        !pressed && !isBlinking
    }

    private func accessoryLayer(_ item: LoadedLayer) -> some View {
        let isBody = (item.layer?.image == skin.bodyName)
        let motion = item.layer?.motionKind ?? "none"
        let amplitude = item.layer?.amplitudeValue ?? 5
        let pivot = item.layer?.pivotCG ?? .center
        let mirrored = item.layer?.mirrored ?? false

        return baseImage(accessoryImage(item))
            .scaleEffect(isBody ? skin.tuning.bodyScale : 1)
            .offset(isBody ? skin.tuning.bodyOffsetCG : .zero)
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
            .onChanged { _ in onHeadDown() }
            .onEnded { _ in onHeadUp() }
    }
}
