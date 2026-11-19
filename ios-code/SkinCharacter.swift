//
//  SkinCharacter.swift
//  LetGoRunPet
//
//  唯一的内置皮肤渲染器。以前是 CatPetCharacter / DefaultPetCharacter 各写一份，
//  现在统一走 SkinDefinition 的调参（每套皮肤自带 bodyScale / headOffset 等）。
//
//  图层顺序：身体 → 常态头 → 按压头（只动透明度，不销毁重建）。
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
                layer(assets.body)
                    .scaleEffect(skin.tuning.bodyScale)
                    .offset(skin.tuning.bodyOffsetCG)

                // 底层：常态头，一直亮着
                layer(assets.headNormal)
                    .scaleEffect(skin.tuning.headScale)
                    .offset(skin.tuning.headOffsetCG)

                // 上层：按压头常驻，只切透明度，不会有销毁重建的空档
                layer(assets.headPressed)
                    .scaleEffect(skin.tuning.headScale)
                    .offset(skin.tuning.headOffsetCG)
                    .opacity(pressed ? 1 : 0)
                    .animation(.easeInOut(duration: 0.1), value: pressed)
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

    /// 一张素材按该皮肤的 canvas 边长等比铺开，再由外部 scale / offset 定位。
    private func layer(_ image: UIImage) -> some View {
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
