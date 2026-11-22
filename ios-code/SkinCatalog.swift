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

// MARK: - 自定义皮肤的素材仓

/// 「自定义」皮肤和内置皮肤的唯一区别：图片不是随仓库来的，而是用户从相册选的。
/// 三张图（身体 / 常态头 / 点击头）都存在 Documents/PetCustom 下，路径写进 UserDefaults。
/// 画布按 320×320 处理，和灰模 / 金发 / 芙莉莲同一套尺寸，所以角色包素材能直接搬过来。
final class CustomSkinStore: ObservableObject {

    static let shared = CustomSkinStore()

    static let bodyKey = "customBodyPath"
    static let headNormalKey = "customHeadNormalPath"
    static let headClickKey = "customHeadClickPath"

    @Published private(set) var bodyPath: String
    @Published private(set) var headNormalPath: String
    @Published private(set) var headClickPath: String

    private init() {
        let defaults = UserDefaults.standard
        bodyPath = defaults.string(forKey: Self.bodyKey) ?? ""
        headNormalPath = defaults.string(forKey: Self.headNormalKey) ?? ""
        headClickPath = defaults.string(forKey: Self.headClickKey) ?? ""
    }

    /// 已经上传了哪几个部件（面板里打勾用）
    var uploadedKeys: Set<String> {
        var keys: Set<String> = []
        if Self.exists(bodyPath) { keys.insert(Self.bodyKey) }
        if Self.exists(headNormalPath) { keys.insert(Self.headNormalKey) }
        if Self.exists(headClickPath) { keys.insert(Self.headClickKey) }
        return keys
    }

    /// 身体 + 常态头齐了才算这套皮肤可用；点击头缺省时沿用常态头
    var isReady: Bool {
        Self.exists(bodyPath) && Self.exists(headNormalPath)
    }

    func path(for key: String) -> String {
        switch key {
        case Self.bodyKey:       return bodyPath
        case Self.headNormalKey: return headNormalPath
        case Self.headClickKey:  return headClickPath
        default:                 return ""
        }
    }

    /// 相册选完图 → 写文件 → 落路径。返回是否写成功。
    /// 存 PNG 不存 JPEG：JPEG 没有 alpha 通道，角色包那种透明背景的图会被刷成白底。
    @discardableResult
    func save(_ image: UIImage, key: String) -> Bool {
        guard let data = image.pngData() else { return false }

        let fileManager = FileManager.default
        let directory = fileManager
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PetCustom", isDirectory: true)

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("\(key).png")
            try data.write(to: url, options: .atomic)
            apply(path: url.path, for: key)
            return true
        } catch {
            return false
        }
    }

    /// 清空三张图：删文件 + 清路径，这套皮肤回到「未上传」
    func clear() {
        let fileManager = FileManager.default
        for path in [bodyPath, headNormalPath, headClickPath] where !path.isEmpty {
            try? fileManager.removeItem(atPath: path)
        }
        apply(path: "", for: Self.bodyKey)
        apply(path: "", for: Self.headNormalKey)
        apply(path: "", for: Self.headClickKey)
    }

    private func apply(path: String, for key: String) {
        UserDefaults.standard.set(path, forKey: key)
        switch key {
        case Self.bodyKey:       bodyPath = path
        case Self.headNormalKey: headNormalPath = path
        case Self.headClickKey:  headClickPath = path
        default:                 break
        }
    }

    private static func exists(_ path: String) -> Bool {
        !path.isEmpty && FileManager.default.fileExists(atPath: path)
    }

    #if DEBUG
    /// 截图用：把内置灰模的三张图拷成「自定义」皮肤，这样 CI 能拍到自定义皮肤真的在跑
    func seedFromDefaultPet() {
        let names = [(Self.bodyKey, "body.png"),
                     (Self.headNormalKey, "head1.png"),
                     (Self.headClickKey, "head2.png")]
        for (key, file) in names {
            guard let url = Bundle.main.url(forResource: file,
                                            withExtension: nil,
                                            subdirectory: "DefaultPet"),
                  let image = UIImage(contentsOfFile: url.path) else { continue }
            save(image, key: key)
        }
    }
    #endif
}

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
    /// 自定义皮肤固定排最后
    static let customID = "custom"

    /// 自定义皮肤的定义：图片来自沙盒，尺寸对齐灰模那套 320 画布
    static var customDefinition: SkinDefinition {
        SkinDefinition(id: customID,
                       displayName: "自定义",
                       canvas: 320,
                       source: "local",
                       dir: "",
                       bodyName: CustomSkinStore.bodyKey,
                       headNormalName: CustomSkinStore.headNormalKey,
                       headPressedName: CustomSkinStore.headClickKey,
                       headBlinkName: nil,
                       headPetName: nil,
                       thumbName: "",
                       tuning: SkinTuning(custom: true),
                       layers: nil)
    }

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

        // 自定义皮肤永远排在最后：没上传时显示「未上传」，点进去就能选图
        result.append(Self.customDefinition)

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

    /// 图片是否齐全。只做存在性检查，不解码，可在列表里对每套皮肤逐一调用。
    func isInstalled(_ skin: SkinDefinition) -> Bool {
        switch skin.source {
        case "asset":
            return UIImage(named: skin.bodyName) != nil
                && UIImage(named: skin.headNormalName) != nil
                && UIImage(named: skin.headPressedName) != nil
        case "local":
            // 自定义皮肤：身体 + 常态头齐了就能用，点击头缺省时沿用常态头
            return CustomSkinStore.shared.isReady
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
        if skin.source == "local" {
            return "还没上传自定义图。身体和常态头都选好，这套皮肤就能用了。"
        }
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
              let headNormal = loadImage(skin, name: skin.headNormalName) else {
            return nil
        }
        // 点击头可选：自定义皮肤经常只传两张头，缺了就用常态头顶着，不会闪白
        let headPressed = loadImage(skin, name: skin.headPressedName) ?? headNormal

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
        case "local":
            // 自定义皮肤：name 就是 UserDefaults 的键，真实路径从素材仓取
            let path = CustomSkinStore.shared.path(for: name)
            guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return nil }
            return UIImage(contentsOfFile: path)
        default:
            guard let url = Bundle.main.url(forResource: name,
                                            withExtension: nil,
                                            subdirectory: skin.bundleDir) else {
                return nil
            }
            return UIImage(contentsOfFile: url.path)
        }
    }

    /// 自定义图换过之后调用：丢掉缓存，下次取图重新读
    func invalidate(id: String) {
        if currentID == id {
            currentAssets = nil
            currentID = nil
        }
        thumbnailCache.removeValue(forKey: id)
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

    /// 选择器用的缩略图：内置皮肤读构建期生成的 thumb.png，自定义皮肤现拼一张
    func thumbnail(for skin: SkinDefinition) -> UIImage? {
        if let cached = thumbnailCache[skin.id] { return cached }

        if skin.source == "local" {
            guard let composed = customThumbnail() else { return nil }
            thumbnailCache[skin.id] = composed
            return composed
        }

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

    /// 自定义皮肤没有预生成的缩略图：把身体和头按同一张画布叠一张出来
    private func customThumbnail() -> UIImage? {
        let store = CustomSkinStore.shared
        guard let body = UIImage(contentsOfFile: store.bodyPath),
              let head = UIImage(contentsOfFile: store.headNormalPath) else {
            return nil
        }

        let side = Self.customDefinition.canvas
        let size = CGSize(width: side, height: side)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            body.draw(in: CGRect(origin: .zero, size: size))
            head.draw(in: CGRect(origin: .zero, size: size))
        }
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

    /// 自定义皮肤：画布 320，和灰模同一套位置，不做额外缩放
    init(custom: Bool) {
        self.bodyScale = 1
        self.bodyOffset = [0, 0]
        self.headScale = 1
        self.headOffset = [0, 0]
        self.hitSize = 230
        self.hitOffset = [0, -55]
    }
}
