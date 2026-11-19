//
//  SkinCatalog.swift
//  LetGoRunPet
//
//  皮肤的统一加载入口。
//  皮肤定义来自 Resources/Skins/<id>/character.json（入库），
//  图片可以来自 Assets.xcassets（橘猫）或 Bundle 目录（灰模 / 新皮肤）。
//  图片不入库：缺失时该皮肤显示为「未安装」，加载失败自动回落到默认皮肤。
//

import SwiftUI
import UIKit

// MARK: - 调参

/// 每套皮肤自己的对齐参数（画师比例不同，不做全局归一化）。
struct SkinTuning: Decodable {
    var bodyScale: CGFloat = 1
    var bodyOffset: [CGFloat] = [0, 0]
    var headScale: CGFloat = 1
    var headOffset: [CGFloat] = [0, 0]
    var hitSize: CGFloat = 220
    var hitOffset: [CGFloat] = [0, 0]

    var bodyOffsetCG: CGSize { Self.size(bodyOffset) }
    var headOffsetCG: CGSize { Self.size(headOffset) }
    var hitOffsetCG: CGSize { Self.size(hitOffset) }

    private static func size(_ pair: [CGFloat]) -> CGSize {
        CGSize(width: pair.first ?? 0, height: pair.count > 1 ? pair[1] : 0)
    }

    enum CodingKeys: String, CodingKey {
        case bodyScale, bodyOffset, headScale, headOffset, hitSize, hitOffset
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bodyScale = try c.decodeIfPresent(CGFloat.self, forKey: .bodyScale) ?? 1
        bodyOffset = try c.decodeIfPresent([CGFloat].self, forKey: .bodyOffset) ?? [0, 0]
        headScale = try c.decodeIfPresent(CGFloat.self, forKey: .headScale) ?? 1
        headOffset = try c.decodeIfPresent([CGFloat].self, forKey: .headOffset) ?? [0, 0]
        hitSize = try c.decodeIfPresent(CGFloat.self, forKey: .hitSize) ?? 220
        hitOffset = try c.decodeIfPresent([CGFloat].self, forKey: .hitOffset) ?? [0, 0]
    }
}

// MARK: - 图层（S2）

/// 一层图层。z 小的先画（在后面）。motion 决定待机时怎么动，S2a 先只做静态合成。
struct SkinLayer: Decodable {
    let image: String
    let z: Int
    /// none / breathe / sway / bob / twitch / headFollow
    let motion: String?
    /// 旋转锚点，归一化坐标（0…1），默认中心
    let pivot: [CGFloat]?
    /// 摆动幅度（度）
    let amplitude: CGFloat?
    /// 左右镜像（耳朵等单边素材）
    let mirrored: Bool?
    /// 眨眼帧（挂件用）
    let blinkImage: String?

    init(image: String,
         z: Int,
         motion: String? = nil,
         pivot: [CGFloat]? = nil,
         amplitude: CGFloat? = nil,
         mirrored: Bool? = nil,
         blinkImage: String? = nil) {
        self.image = image
        self.z = z
        self.motion = motion
        self.pivot = pivot
        self.amplitude = amplitude
        self.mirrored = mirrored
        self.blinkImage = blinkImage
    }

    var motionKind: String { motion ?? "none" }
    var pivotCG: UnitPoint {
        guard let pivot, pivot.count >= 2 else { return .center }
        return UnitPoint(x: pivot[0], y: pivot[1])
    }
    var amplitudeValue: CGFloat { amplitude ?? 5 }
}

// MARK: - 皮肤定义

/// 一套皮肤的声明。字段与 Resources/Skins/<id>/character.json 一一对应。
struct SkinDefinition: Identifiable {
    let id: String
    let displayName: String
    /// 三张图渲染的边长（等同于素材画布的逻辑尺寸）
    let canvas: CGFloat
    /// "asset" = Assets.xcassets，按名字取；"bundle" = Bundle 目录里的文件
    let source: String
    /// bundle 模式下的子目录，例如 "Skins/frieren" 或 "DefaultPet"；asset 模式为空
    let dir: String?
    /// 真实使用的子目录（nil 当空串处理）
    var bundleDir: String { dir ?? "" }
    let bodyName: String
    let headNormalName: String
    let headPressedName: String
    /// 眨眼帧（可选）
    let headBlinkName: String?
    /// 摸头 / 难过表情（可选，缺省时退回按压头）
    let headPetName: String?
    let thumbName: String
    let tuning: SkinTuning
    /// 图层顺序（S2）。为空时退化成 S1 的三层结构。
    let layers: [SkinLayer]?

    enum CodingKeys: String, CodingKey {
        case id, displayName, canvas, source, dir
        case bodyName = "body"
        case headNormalName = "headNormal"
        case headPressedName = "headPressed"
        case headBlinkName = "headBlink"
        case headPetName = "headPet"
        case thumbName = "thumb"
        case tuning
        case layers
    }
}

extension SkinDefinition: Decodable {}

// MARK: - 已加载的图片

struct LoadedLayer {
    let image: UIImage
    let layer: SkinLayer?
    let isHead: Bool
}

struct SkinAssets {
    let body: UIImage
    let headNormal: UIImage
    let headPressed: UIImage
    /// 眨眼帧（没有则为 nil，待机不眨眼）
    let headBlink: UIImage?
    /// 摸头 / 难过表情（没有则为 nil）
    let headPet: UIImage?
    /// 按 z 升序排好（小的先画）
    let layers: [LoadedLayer]
}

// MARK: - 皮肤目录

/// 全 App 唯一的皮肤目录。
/// - 启动时扫描 Resources/Skins 下的 character.json；
/// - 只在需要时加载图片，且**只常驻当前皮肤**（800×800 每张约 2.5MB）；
/// - 图片缺失 → 该皮肤判为「未安装」，不参与渲染，不影响其他皮肤。
final class SkinCatalog: ObservableObject {

    static let shared = SkinCatalog()

    /// 展示顺序（也是兜底顺序：第一项是出厂默认）
    static let orderedIDs = ["cat", "official", "frieren", "blonde"]
    static let defaultID = "cat"

    @Published private(set) var skins: [SkinDefinition] = []

    private var currentID: String?
    private var currentAssets: SkinAssets?
    private var thumbnailCache: [String: UIImage] = [:]
    /// 图层附加帧（挂件眨眼等）的缓存
    private var layerImageCache: [String: UIImage] = [:]

    private init() {
        loadDefinitions()
    }

    // MARK: 定义

    private func loadDefinitions() {
        var result: [SkinDefinition] = []

        for id in Self.orderedIDs {
            guard let url = Bundle.main.url(forResource: "character",
                                            withExtension: "json",
                                            subdirectory: "Skins/\(id)"),
                  let data = try? Data(contentsOf: url),
                  let def = try? JSONDecoder().decode(SkinDefinition.self, from: data) else {
                continue
            }
            result.append(def)
        }

        // 一套都没读到（例如目录引用忘了加）时，退化成只读内置橘猫
        if result.isEmpty {
            result = [Self.fallbackDefinition]
        }

        skins = result
    }

    /// 兜底定义：橘猫，直接走 Assets.xcassets，不依赖任何 json。
    private static let fallbackDefinition = SkinDefinition(
        id: "cat",
        displayName: "橘猫",
        canvas: 230,
        source: "asset",
        dir: "",
        bodyName: "pet_cat_body",
        headNormalName: "pet_cat_head_normal",
        headPressedName: "pet_cat_head_click",
        headBlinkName: nil,
        headPetName: nil,
        thumbName: "",
        tuning: SkinTuning(fallback: true),
        layers: nil
    )

    func definition(id: String) -> SkinDefinition? {
        skins.first { $0.id == id } ?? skins.first
    }

    /// 出厂默认皮肤（列表第一项；列表为空时用内置兜底）
    var defaultDefinition: SkinDefinition {
        skins.first ?? Self.fallbackDefinition
    }

    // MARK: 安装状态

    /// 图片是否齐全。只做存在性检查，不解码，可在列表里对 4 套皮肤逐一调用。
    func isInstalled(_ skin: SkinDefinition) -> Bool {
        switch skin.source {
        case "asset":
            return UIImage(named: skin.bodyName) != nil
                && UIImage(named: skin.headNormalName) != nil
                && UIImage(named: skin.headPressedName) != nil
        default:
            guard !skin.bundleDir.isEmpty else { return false }
            let files = [skin.bodyName, skin.headNormalName, skin.headPressedName]
            return files.allSatisfy { file in
                Bundle.main.url(forResource: file,
                                withExtension: nil,
                                subdirectory: skin.bundleDir) != nil
            }
        }
    }

    /// 素材放在哪、缺什么，给「未安装」提示用。
    func installHint(for skin: SkinDefinition) -> String {
        if skin.source == "asset" {
            return "这套皮肤依赖工程内置资源，请检查 Assets.xcassets 是否完整。"
        }
        let dir = skin.bundleDir.isEmpty ? "Skins/\(skin.id)" : skin.bundleDir
        return "把素材放进 \(dir)，或在 Xcode 里确认 \(dir) 已作为目录引用加入工程。"
    }

    // MARK: 图片加载

    /// 取某套皮肤的图片。同一时间只保留一套，切换时释放上一套。
    func assets(for skin: SkinDefinition) -> SkinAssets? {
        if currentID == skin.id, let cached = currentAssets {
            return cached
        }

        guard let loaded = loadAssets(skin) else {
            return nil
        }

        currentAssets = loaded
        currentID = skin.id
        return loaded
    }

    private func loadAssets(_ skin: SkinDefinition) -> SkinAssets? {
        guard let body = loadImage(skin, name: skin.bodyName),
              let headNormal = loadImage(skin, name: skin.headNormalName),
              let headPressed = loadImage(skin, name: skin.headPressedName) else {
            return nil
        }

        var loaded: [LoadedLayer] = []
        var hasHeadLayer = false

        if let defs = skin.layers, !defs.isEmpty {
            for def in defs {
                let isHead = (def.image == skin.headNormalName || def.image == skin.headPressedName)
                if isHead {
                    // 头部不固定图片：渲染时按表情换 headNormal / headPressed / headBlink
                    hasHeadLayer = true
                    loaded.append(LoadedLayer(image: headNormal, layer: def, isHead: true))
                } else if let image = loadImage(skin, name: def.image) {
                    loaded.append(LoadedLayer(image: image, layer: def, isHead: false))
                }
            }
        } else {
            // S1 兜底：body → head
            loaded = [
                LoadedLayer(image: body, layer: SkinLayer(image: skin.bodyName, z: 0), isHead: false),
                LoadedLayer(image: headNormal, layer: SkinLayer(image: skin.headNormalName, z: 1), isHead: true)
            ]
            hasHeadLayer = true
        }

        // 配置里忘了写头部时补一层，避免整只宠物没头
        if !hasHeadLayer {
            let z = (loaded.map { $0.layer?.z ?? 0 }.max() ?? 0) + 1
            loaded.append(LoadedLayer(image: headNormal,
                                      layer: SkinLayer(image: skin.headNormalName, z: z),
                                      isHead: true))
        }

        loaded.sort { ($0.layer?.z ?? 0) < ($1.layer?.z ?? 0) }

        let headBlink = skin.headBlinkName.flatMap { loadImage(skin, name: $0) }
        let headPet = skin.headPetName.flatMap { loadImage(skin, name: $0) }

        return SkinAssets(body: body,
                          headNormal: headNormal,
                          headPressed: headPressed,
                          headBlink: headBlink,
                          headPet: headPet,
                          layers: loaded)
    }

    private func loadImage(_ skin: SkinDefinition, name: String) -> UIImage? {
        switch skin.source {
        case "asset":
            return UIImage(named: name)
        default:
            guard let url = Bundle.main.url(forResource: name,
                                            withExtension: nil,
                                            subdirectory: skin.bundleDir) else {
                return nil
            }
            return UIImage(contentsOfFile: url.path)
        }
    }

    /// 切换后调用，交给系统回收上一套皮肤的位图。
    func releaseAssets(except id: String?) {
        guard currentID != id else { return }
        currentAssets = nil
        currentID = nil
    }

    // MARK: 附加帧

    /// 读某套皮肤目录下的任意一张图（如图层眨眼帧），带缓存
    func image(named name: String, in skin: SkinDefinition) -> UIImage? {
        let key = "\(skin.id)|\(name)"
        if let cached = layerImageCache[key] { return cached }
        guard let image = loadImage(skin, name: name) else { return nil }
        layerImageCache[key] = image
        return image
    }

    // MARK: 缩略图

    /// 选择器用的 160×160 缩略图（构建期生成，存在皮肤目录里）。
    func thumbnail(for skin: SkinDefinition) -> UIImage? {
        if let cached = thumbnailCache[skin.id] { return cached }
        // 缩略图永远放在 Skins/<id>/ 下（与图片目录无关）
        guard !skin.thumbName.isEmpty,
              let url = Bundle.main.url(forResource: skin.thumbName,
                                        withExtension: nil,
                                        subdirectory: "Skins/\(skin.id)"),
              let image = UIImage(contentsOfFile: url.path) else {
            return nil
        }
        thumbnailCache[skin.id] = image
        return image
    }
}

// MARK: - 兜底用的默认调参

extension SkinTuning {
    /// 给兜底定义用（Decodable 的 init 不走这里）。
    init(fallback: Bool) {
        self.bodyScale = 1
        self.bodyOffset = [0, 55]
        self.headScale = 1
        self.headOffset = [0, -81]
        self.hitSize = 210
        self.hitOffset = [0, -81]
    }
}
