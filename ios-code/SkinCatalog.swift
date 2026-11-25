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

// MARK: - 自定义皮肤：一个部件

/// 自定义皮肤只有三个部件，用户可以只传前两个。
/// 原始值同时当 SkinDefinition 里的图片名用（`body` / `headNormal` / `headClick`），
/// 所以改名要连 character.json 那一侧一起改。
enum CustomSkinPart: String, CaseIterable {
    case body
    case headNormal
    case headClick

    var title: String {
        switch self {
        case .body:       return L10n.string("身体")
        case .headNormal: return L10n.string("常态头")
        case .headClick:  return L10n.string("点击头")
        }
    }

    var subtitle: String {
        switch self {
        case .body:       return L10n.string("整只宠物的底部")
        case .headNormal: return L10n.string("平时显示的头部")
        case .headClick:  return L10n.string("按住时替换的头部；不传就沿用常态头")
        }
    }

    var icon: String {
        switch self {
        case .body:       return "figure.stand"
        case .headNormal: return "face.smiling"
        case .headClick:  return "hand.tap"
        }
    }
}

// MARK: - 自定义皮肤：一套记录

/// 一套用户自己传的皮肤：三张图的沙盒路径 + 两个对齐参数。
/// 画布按 320×320 处理，和灰模 / 金发 / 芙莉莲同一套尺寸。
struct CustomSkinRecord: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var bodyPath: String
    var headNormalPath: String
    var headClickPath: String
    /// 整体缩放 0.7…1.3。AI 出的三张图留白不一样多，靠这个把大小对齐
    var scale: CGFloat
    /// 整体上下偏移 -80…80（负值往上）。头和身体一起挪，所以不会错位
    var offsetY: CGFloat

    static let minScale: CGFloat = 0.7
    static let maxScale: CGFloat = 1.3
    static let maxOffsetY: CGFloat = 80

    init(id: String = UUID().uuidString,
         name: String,
         bodyPath: String = "",
         headNormalPath: String = "",
         headClickPath: String = "",
         scale: CGFloat = 1,
         offsetY: CGFloat = 0) {
        self.id = id
        self.name = name
        self.bodyPath = bodyPath
        self.headNormalPath = headNormalPath
        self.headClickPath = headClickPath
        self.scale = scale
        self.offsetY = offsetY
    }

    func path(for part: CustomSkinPart) -> String {
        switch part {
        case .body:       return bodyPath
        case .headNormal: return headNormalPath
        case .headClick:  return headClickPath
        }
    }

    func hasImage(for part: CustomSkinPart) -> Bool {
        Self.exists(path(for: part))
    }

    /// 已经传了哪几个部件（面板里打勾用）
    var uploadedParts: Set<CustomSkinPart> {
        Set(CustomSkinPart.allCases.filter { hasImage(for: $0) })
    }

    /// 身体 + 常态头齐了才算这套皮肤可用；点击头缺省时沿用常态头
    var isReady: Bool {
        Self.exists(bodyPath) && Self.exists(headNormalPath)
    }

    static func exists(_ path: String) -> Bool {
        !path.isEmpty && FileManager.default.fileExists(atPath: path)
    }
}

// MARK: - 自定义皮肤：素材仓

/// 自定义皮肤的仓库，管 N 套，不再只有一个槽位。
/// - 记录（名字 + 三个路径 + 微调）编码成一份 JSON 存 UserDefaults；
/// - 图片照旧放 `Documents/PetCustom/`，文件名 `<记录 id>-<部件>.png`；
/// - 老版本只有一套、三条路径分开存，首次启动自动迁移成第一条记录。
final class CustomSkinLibrary: ObservableObject {

    static let shared = CustomSkinLibrary()

    static let storageKey = "customSkinLibrary"
    static let activeKey = "customSkinActiveID"

    /// 老版本的三条路径键，只用于迁移，迁完就删
    static let legacyBodyKey = "customBodyPath"
    static let legacyHeadNormalKey = "customHeadNormalPath"
    static let legacyHeadClickKey = "customHeadClickPath"

    @Published private(set) var items: [CustomSkinRecord]
    /// 最近用过的一套：进面板时默认编辑它
    @Published private(set) var activeID: String

    private init() {
        let defaults = UserDefaults.standard
        let loaded = Self.load(defaults: defaults)
        items = loaded

        let storedActive = defaults.string(forKey: Self.activeKey) ?? ""
        if loaded.contains(where: { $0.id == storedActive }) {
            activeID = storedActive
        } else {
            activeID = loaded.first?.id ?? ""
        }

        // 老版本把「当前皮肤」写成字面量 "custom"，换成第一套自定义皮肤的 id
        if defaults.string(forKey: "selectedSkinID") == "custom", !activeID.isEmpty {
            defaults.set(SkinCatalog.customSkinID(recordID: activeID), forKey: "selectedSkinID")
        }
    }

    // MARK: 读

    func record(id: String) -> CustomSkinRecord? {
        items.first { $0.id == id }
    }

    /// 进面板时默认编辑哪一套：最近用过的，没有就第一套
    var activeRecord: CustomSkinRecord? {
        record(id: activeID) ?? items.first
    }

    // MARK: 写

    /// 新建一套空皮肤，并设为当前编辑对象
    @discardableResult
    func create(name: String? = nil) -> CustomSkinRecord {
        let record = CustomSkinRecord(name: name ?? L10n.format("我的皮肤 %@", "\(items.count + 1)"))
        items.append(record)
        activeID = record.id
        persist()
        return record
    }

    func rename(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = items.firstIndex(where: { $0.id == id }) else { return }
        guard trimmed != items[index].name else { return }
        items[index].name = trimmed
        persist()
    }

    /// 缩放 / 上下位置。面板里是连续拖的，这里只管夹到区间再落盘。
    func adjust(_ id: String, scale: CGFloat? = nil, offsetY: CGFloat? = nil) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        if let scale = scale {
            items[index].scale = min(max(scale, CustomSkinRecord.minScale), CustomSkinRecord.maxScale)
        }
        if let offsetY = offsetY {
            items[index].offsetY = min(max(offsetY, -CustomSkinRecord.maxOffsetY), CustomSkinRecord.maxOffsetY)
        }
        persist()
    }

    func setActive(_ id: String) {
        guard items.contains(where: { $0.id == id }) else { return }
        activeID = id
        UserDefaults.standard.set(id, forKey: Self.activeKey)
    }

    func delete(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        removeFiles(of: items[index])
        items.remove(at: index)
        if activeID == id { activeID = items.first?.id ?? "" }
        persist()
    }

    /// 相册选完图 → 写文件 → 落路径。返回是否写成功。
    /// 存 PNG 不存 JPEG：JPEG 没有 alpha 通道，透明背景的角色图会被刷成白底。
    @discardableResult
    func save(_ image: UIImage, part: CustomSkinPart, recordID: String) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == recordID }),
              let data = Self.normalized(image).pngData() else { return false }

        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: Self.directory, withIntermediateDirectories: true)
            let url = Self.directory.appendingPathComponent("\(recordID)-\(part.rawValue).png")
            try data.write(to: url, options: .atomic)

            // 换图会把文件名撞成同一个，旧的其实已经被覆盖；这里只处理和旧路径不同名的情况
            let oldPath = items[index].path(for: part)
            if !oldPath.isEmpty, oldPath != url.path {
                try? fileManager.removeItem(atPath: oldPath)
            }

            switch part {
            case .body:       items[index].bodyPath = url.path
            case .headNormal: items[index].headNormalPath = url.path
            case .headClick:  items[index].headClickPath = url.path
            }
            persist()
            return true
        } catch {
            return false
        }
    }

    /// 「删除我的数据」用：连记录、图片、两份 UserDefaults 键一起清。
    /// 只清路径不清记录会留下「有记录但没图」的空壳，列表里全变成「点这里上传」。
    func deleteAll() {
        try? FileManager.default.removeItem(at: Self.directory)
        items = []
        activeID = ""
        UserDefaults.standard.removeObject(forKey: Self.storageKey)
        UserDefaults.standard.removeObject(forKey: Self.activeKey)
    }

    /// 清空这一套的三张图：删文件 + 清路径，回到「未上传」，记录本身留着
    func clear(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        removeFiles(of: items[index])
        items[index].bodyPath = ""
        items[index].headNormalPath = ""
        items[index].headClickPath = ""
        persist()
    }

    // MARK: 落盘

    private static var directory: URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PetCustom", isDirectory: true)
    }

    private func persist() {
        UserDefaults.standard.set(activeID, forKey: Self.activeKey)
        Self.saveToDefaults(items)
    }

    private static func saveToDefaults(_ items: [CustomSkinRecord]) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    private static func load(defaults: UserDefaults) -> [CustomSkinRecord] {
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([CustomSkinRecord].self, from: data) {
            return decoded
        }

        // 迁移：老版本只有一个槽位，三条路径分开存
        let body = defaults.string(forKey: legacyBodyKey) ?? ""
        let headNormal = defaults.string(forKey: legacyHeadNormalKey) ?? ""
        let headClick = defaults.string(forKey: legacyHeadClickKey) ?? ""
        guard !body.isEmpty || !headNormal.isEmpty || !headClick.isEmpty else { return [] }

        let migrated = [CustomSkinRecord(id: "default",
                                         name: L10n.string("我的皮肤 1"),
                                         bodyPath: body,
                                         headNormalPath: headNormal,
                                         headClickPath: headClick)]
        defaults.removeObject(forKey: legacyBodyKey)
        defaults.removeObject(forKey: legacyHeadNormalKey)
        defaults.removeObject(forKey: legacyHeadClickKey)
        saveToDefaults(migrated)
        defaults.set("default", forKey: activeKey)
        return migrated
    }

    /// 相册里动辄几千万像素，原图存成 PNG 能到几十 MB，读一次卡一下。
    /// 存之前把长边压到 1024（画布只有 320，留三倍余量够用）。
    private static func normalized(_ image: UIImage, maxSide: CGFloat = 1024) -> UIImage {
        let side = max(image.size.width, image.size.height)
        guard side > maxSide, side > 0 else { return image }

        let ratio = maxSide / side
        let size = CGSize(width: (image.size.width * ratio).rounded(),
                          height: (image.size.height * ratio).rounded())

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        // 必须保 alpha：透明背景被填成白底，自定义皮肤就变成白方块了
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private func removeFiles(of record: CustomSkinRecord) {
        for part in CustomSkinPart.allCases {
            let path = record.path(for: part)
            if !path.isEmpty {
                try? FileManager.default.removeItem(atPath: path)
            }
        }
    }

    #if DEBUG
    /// 截图用：把内置灰模的三张图写成一套自定义皮肤，
    /// 这样 CI 不用真的去相册选图，也能拍到自定义皮肤在跑。
    func seedFromDefaultPet() {
        let record = items.first ?? create(name: L10n.string("我的皮肤 1"))
        let parts: [(CustomSkinPart, String)] = [(.body, "body.png"),
                                                 (.headNormal, "head1.png"),
                                                 (.headClick, "head2.png")]
        for (part, file) in parts {
            guard let url = Bundle.main.url(forResource: file,
                                            withExtension: nil,
                                            subdirectory: "DefaultPet"),
                  let image = UIImage(contentsOfFile: url.path) else { continue }
            save(image, part: part, recordID: record.id)
        }
        setActive(record.id)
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
    /// 只有 source == "local" 才有：指向 CustomSkinLibrary 里的记录 id。
    /// 图片名在 local 模式下是 CustomSkinPart 的原始值，真实路径要拿这个 id 去查。
    let localID: String?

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
        case localID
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
    /// 自定义皮肤的 id 前缀。老版本只有一个槽位时用的是字面量 "custom"，
    /// 现在每套自带记录 id，写成 `custom:<recordID>`，迁移在 CustomSkinLibrary 里做。
    static let customPrefix = "custom:"

    static func customSkinID(recordID: String) -> String {
        customPrefix + recordID
    }

    /// 从皮肤 id 反查记录 id；内置皮肤返回 nil
    static func customRecordID(from skinID: String) -> String? {
        guard skinID.hasPrefix(customPrefix) else { return nil }
        return String(skinID.dropFirst(customPrefix.count))
    }

    static func isCustomSkin(_ skinID: String) -> Bool {
        skinID.hasPrefix(customPrefix)
    }

    /// 一套自定义皮肤的定义：图片来自沙盒，尺寸对齐灰模那套 320 画布，
    /// 缩放 / 上下偏移来自这条记录自己的微调（内置皮肤走 character.json）。
    static func customDefinition(for record: CustomSkinRecord) -> SkinDefinition {
        SkinDefinition(id: customSkinID(recordID: record.id),
                       displayName: record.name,
                       canvas: 320,
                       source: "local",
                       dir: "",
                       bodyName: CustomSkinPart.body.rawValue,
                       headNormalName: CustomSkinPart.headNormal.rawValue,
                       headPressedName: CustomSkinPart.headClick.rawValue,
                       headBlinkName: nil,
                       headPetName: nil,
                       thumbName: "",
                       tuning: SkinTuning(custom: record),
                       layers: nil,
                       localID: record.id)
    }

    /// 内置皮肤（启动时扫一遍，之后不变）
    private var builtinSkins: [SkinDefinition] = []

    /// 内置 + 每套自定义皮肤。自定义永远排在后面，顺序就是记录的创建顺序。
    var skins: [SkinDefinition] {
        builtinSkins + CustomSkinLibrary.shared.items.map { Self.customDefinition(for: $0) }
    }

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

        // 自定义皮肤不进 builtinSkins：它们由 CustomSkinLibrary 现算，增删立刻反映到 skins
        builtinSkins = result
    }

    /// 兜底定义：橘猫，直接走 Assets.xcassets，不依赖任何 json。
    private static let fallbackDefinition = SkinDefinition(
        id: "cat",
        displayName: L10n.string("橘猫"),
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
        layers: nil,
        localID: nil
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
            guard let localID = skin.localID,
                  let record = CustomSkinLibrary.shared.record(id: localID) else {
                return false
            }
            return record.isReady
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
            return L10n.string("还没上传自定义图。身体和常态头都选好，这套皮肤就能用了。")
        }
        if skin.source == "asset" {
            return L10n.string("这套皮肤依赖工程内置资源，请检查 Assets.xcassets 是否完整。")
        }
        let dir = skin.bundleDir.isEmpty ? "Skins/\(skin.id)" : skin.bundleDir
        return L10n.format("把素材放进 %@，或在 Xcode 里确认 %@ 已作为目录引用加入工程。", "\(dir)", "\(dir)")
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
            // 自定义皮肤：name 是 CustomSkinPart 的原始值，真实路径从素材仓按记录 id 查
            guard let localID = skin.localID,
                  let record = CustomSkinLibrary.shared.record(id: localID),
                  let part = CustomSkinPart(rawValue: name) else { return nil }
            let path = record.path(for: part)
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
        layerImageCache = layerImageCache.filter { !$0.key.hasPrefix("\(id)|") }
    }

    /// 自定义皮肤被改名 / 微调 / 增删之后调用：整套记录都重新算，缩略图缓存也清掉。
    /// 改名只影响标题，但缩略图和微调的缓存是同一套机制，一起清省得漏。
    func invalidateCustomSkins() {
        currentAssets = nil
        currentID = nil
        thumbnailCache = thumbnailCache.filter { !Self.isCustomSkin($0.key) }
        layerImageCache = layerImageCache.filter { !Self.isCustomSkin($0.key) }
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
            guard let composed = customThumbnail(for: skin) else { return nil }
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

    /// 自定义皮肤没有预生成的缩略图：把身体和头按同一张画布叠一张出来。
    /// 缩放 / 偏移要一起算进去，否则面板里调完位置，列表里看不出来。
    private func customThumbnail(for skin: SkinDefinition) -> UIImage? {
        guard let localID = skin.localID,
              let record = CustomSkinLibrary.shared.record(id: localID),
              let body = UIImage(contentsOfFile: record.bodyPath),
              let head = UIImage(contentsOfFile: record.headNormalPath) else {
            return nil
        }

        let side = skin.canvas
        let size = CGSize(width: side, height: side)
        let inset = side * (1 - record.scale) / 2
        let rect = CGRect(origin: .zero, size: size)
            .insetBy(dx: inset, dy: inset)
            .offsetBy(dx: 0, dy: record.offsetY)

        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            body.draw(in: rect)
            head.draw(in: rect)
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

    /// 自定义皮肤：画布 320，基准位置和灰模一致，再叠上这套记录自己的缩放与上下偏移。
    /// 头和身体用同一个缩放和偏移，所以调整不会让两层错位；命中区跟着一起挪。
    init(custom record: CustomSkinRecord) {
        self.bodyScale = record.scale
        self.bodyOffset = [0, record.offsetY]
        self.headScale = record.scale
        self.headOffset = [0, record.offsetY]
        self.hitSize = 230 * record.scale
        self.hitOffset = [0, -55 + record.offsetY]
    }
}
