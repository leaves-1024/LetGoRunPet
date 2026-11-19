//
//  SkinCharacter.swift
//  LetGoRunPet
//
//  唯一的内置皮肤渲染器。
//  S1：身体 + 常态头 + 按压头 三层写死。
//  S2：改成按 character.json 的 layers[] 数据驱动（后发 / 尾巴 / 耳朵 / 侧发 / 头顶挂件），
//      头部仍然特殊处理 —— 因为它要跟着表情换图，且必须是"常态头 + 按压头"双层淡入。
//
//  图层顺序：z 小的先画。
//  命中区：身体铺满，头部单独一个圆；点头只变脸，点身体只弹跳，互不触发。
//

import SwiftUI

struct SkinCharacter: View {
    let skin: SkinDefinition
    let assets: SkinAssets
    let pressed: Bool

    var onHeadDown: () -> Void = {}
    var onHeadUp: () -> Void = {}
    var onBody: () -> Void = {}

    var body: some View {
        ZStack {
            // ---- 视觉层（点不到，动画只有 opacity / scale）----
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
    }

    // MARK: - 单层渲染

    @ViewBuilder
    private func layerView(_ item: LoadedLayer) -> some View {
        let isHead = item.isHead
        let isBody = (item.layer?.image == skin.bodyName)

        if isHead {
            // 头部：常态 + 按压两层，只切透明度（和 S1 一致，避免闪白）
            ZStack {
                baseImage(assets.headNormal)
                    .opacity(1)

                baseImage(assets.headPressed)
                    .opacity(pressed ? 1 : 0)
                    .animation(.easeInOut(duration: 0.1), value: pressed)
            }
            .scaleEffect(skin.tuning.headScale)
            .offset(skin.tuning.headOffsetCG)
        } else {
            baseImage(item.image)
                .scaleEffect(isBody ? skin.tuning.bodyScale : 1)
                .offset(isBody ? skin.tuning.bodyOffsetCG : .zero)
                .scaleEffect(x: (item.layer?.mirrored ?? false) ? -1 : 1, y: 1)
        }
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
