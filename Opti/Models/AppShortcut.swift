import Combine
import Foundation
import ServiceManagement
import SwiftUI

struct AppShortcut: Identifiable, Codable, Equatable {
    let id: UUID
    var key: String
    var bundleIdentifier: String
    var appName: String

    init(id: UUID = UUID(), key: String, bundleIdentifier: String, appName: String) {
        self.id = id
        self.key = key
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? fields.decode(UUID.self, forKey: .id)) ?? UUID()
        key = try fields.decode(String.self, forKey: .key)
        bundleIdentifier = try fields.decode(String.self, forKey: .bundleIdentifier)
        appName = try fields.decode(String.self, forKey: .appName)
    }
}

// 一个损坏的旧条目不应挡住同一列表中仍可读取的配置。
func decodeStoredList<Element: Decodable>(_ type: Element.Type, from data: Data?) -> [Element]? {
    guard let data, let records = try? JSONDecoder().decode([StoredElement<Element>].self, from: data) else { return nil }
    return records.compactMap(\.value)
}

private struct StoredElement<Element: Decodable>: Decodable {
    let value: Element?
    init(from decoder: Decoder) { value = try? Element(from: decoder) }
}

enum Theme: String, Codable {
    case light
    case dark
    case system
}

enum LastAppSwitchTrigger: String, Codable, CaseIterable {
    case disabled
    case option
    case rightCommand
    
    var description: String {
        switch self {
        case .disabled: return "不启用"
        case .option: return "Option 键"
        case .rightCommand: return "右侧 Command 键（默认）"
        }
    }
}

enum OptionKeyActivationMode: String, Codable, CaseIterable {
    case leftOnly
    case rightOnly
    case both

    var description: String {
        switch self {
        case .leftOnly: return "只启用左侧 Option"
        case .rightOnly: return "只启用右侧 Option"
        case .both: return "两侧都启用"
        }
    }
}

enum CircleRingTheme: String, Codable {
    case system = "system"
    case light = "light"
    case dark = "dark"
    
    var description: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色模式"
        case .dark: return "深色模式"
        }
    }
}

enum CircleRingBackgroundEffect: String, Codable {
    case legacyBlur = "legacyBlur"
    case liquidGlass = "liquidGlass"
    case solid = "solid"
    
    var description: String {
        switch self {
        case .legacyBlur: return "传统毛玻璃"
        case .liquidGlass: return "官方 Liquid Glass"
        case .solid: return "纯色背景"
        }
    }
}

enum SectorHoverSoundType: String, Codable {
    case ping = "ping"
    case tink = "tink"
    case submarine = "submarine"
    case bottle = "bottle"
    case frog = "frog"
    case pop = "pop"
    case basso = "basso"
    case funk = "funk"
    case glass = "glass"
    case morse = "morse"
    case purr = "purr"
    case sosumi = "sosumi"
    // 轻快类音效
    case click = "click"
    
    var description: String {
        switch self {
        case .ping: return "Ping"
        case .tink: return "Tink"
        case .submarine: return "潜水艇"
        case .bottle: return "瓶子"
        case .frog: return "青蛙"
        case .pop: return "流行"
        case .basso: return "低音"
        case .funk: return "放克"
        case .glass: return "玻璃"
        case .morse: return "摩尔斯"
        case .purr: return "猫咪"
        case .sosumi: return "Sosumi"
        case .click: return "点击"
        }
    }
}

// 添加图标显示动效类型枚举
enum IconAppearAnimationType: String, Codable {
    case none = "none"
    case clockwise = "clockwise"
    case counterClockwise = "counterClockwise"
    
    var description: String {
        switch self {
        case .none: return "无动效"
        case .clockwise: return "顺时针"
        case .counterClockwise: return "逆时针"
        }
    }
}

// 添加扇区高亮颜色枚举
enum SectorHighlightColorType: String, Codable {
    case auto = "auto"
    case white = "white"
    case black = "black"
    case red = "red"
    case blue = "blue"
    case green = "green"
    case yellow = "yellow"
    case purple = "purple"
    case orange = "orange"
    
    var description: String {
        switch self {
        case .auto: return "自动(跟随主题)"
        case .white: return "白色"
        case .black: return "黑色"
        case .red: return "红色"
        case .blue: return "蓝色"
        case .green: return "绿色"
        case .yellow: return "黄色"
        case .purple: return "紫色"
        case .orange: return "橙色"
        }
    }
    
    var color: Color {
        switch self {
        case .auto: return Color.clear // 特殊标记，表示自动
        case .white: return Color.white
        case .black: return Color.black
        case .red: return Color.red
        case .blue: return Color.blue
        case .green: return Color.green
        case .yellow: return Color.yellow
        case .purple: return Color.purple
        case .orange: return Color.orange
        }
    }
}

// 添加震动强度枚举
enum HapticFeedbackStrength: String, Codable {
    case light = "light"
    case medium = "medium"
    case strong = "strong"
    
    var description: String {
        switch self {
        case .light: return "轻微"
        case .medium: return "中等"
        case .strong: return "强烈"
        }
    }
}

// 添加圆环启动音效类型枚举
enum CircleRingStartupSoundType: String, Codable {
    case none = "none"
    case hero = "hero"
    case magic = "magic"
    case sparkle = "sparkle"
    case chime = "chime"
    case bell = "bell"
    case crystal = "crystal"
    case cosmic = "cosmic"
    case fairy = "fairy"
    case mystic = "mystic"
    
    var description: String {
        switch self {
        case .none: return "无音效"
        case .hero: return "英雄登场"
        case .magic: return "魔法闪现"
        case .sparkle: return "星光闪耀"
        case .chime: return "风铃轻响"
        case .bell: return "钟声回荡"
        case .crystal: return "水晶共鸣"
        case .cosmic: return "宇宙之音"
        case .fairy: return "精灵低语"
        case .mystic: return "神秘召唤"
        }
    }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var shortcuts: [AppShortcut] = []
    @Published var theme: Theme = .system
    @Published var launchAtLogin = false
    @Published var lastAppSwitchTrigger: LastAppSwitchTrigger = .rightCommand
    @Published var optionKeyActivationMode: OptionKeyActivationMode = .both

    @Published var enableCircleRingMode = false
    @Published var circleRingSectorCount = 6
    @Published var circleRingWebsiteSectorCount = 6
    @Published var circleRingApps: [String] = []
    @Published var circleRingWebsites: [String] = []
    @Published var circleRingLongPressThreshold: CGFloat = 0
    @Published var circleRingSafeZoneMargin: CGFloat = 150

    @Published var circleRingDiameter: CGFloat = 280
    @Published var circleRingInnerDiameter: CGFloat = 60
    @Published var circleRingIconSize: CGFloat = 40
    @Published var circleRingIconCornerRadius: CGFloat = 8
    @Published var circleRingTheme: CircleRingTheme = .system
    @Published var circleRingBackgroundEffect: CircleRingBackgroundEffect = .legacyBlur
    @Published var circleRingOpacity: CGFloat = 0.8
    @Published var showAppNameInCircleRing = true
    @Published var useSectorHighlight = true
    @Published var sectorHighlightOpacity: CGFloat = 1
    @Published var sectorHighlightColor: SectorHighlightColorType = .blue
    @Published var clickCircleAppToToggle = true

    @Published var useCircleRingAnimation = true
    @Published var circleRingAnimationSpeed: CGFloat = 0.2
    @Published var iconAppearAnimationType: IconAppearAnimationType = .none
    @Published var iconAppearSpeed: CGFloat = 0.04
    @Published var useSectorHoverSound = true
    @Published var sectorHoverSoundType: SectorHoverSoundType = .frog
    @Published var useCircleRingStartupSound = false
    @Published var circleRingStartupSoundType: CircleRingStartupSoundType = .none
    @Published var useSectorHoverHaptic = true
    @Published var sectorHoverHapticStrength: HapticFeedbackStrength = .medium

    @Published var showCustomImageInCircle = false
    @Published var customCircleImagePath = ""
    @Published var customCircleImageScale: CGFloat = 0.7
    @Published var customCircleImageOpacity: CGFloat = 0.8
    @Published var showCustomImageInWebsiteCircle = false
    @Published var customWebsiteCircleImagePath = ""
    @Published var customWebsiteCircleImageScale: CGFloat = 0.7
    @Published var customWebsiteCircleImageOpacity: CGFloat = 0.8

    private let defaults: UserDefaults
    private var subscriptions: Set<AnyCancellable> = []
    private var pendingValues: [String: () -> Any?] = [:]
    private var pendingSave: DispatchWorkItem?
    private var totalUsageCount = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        totalUsageCount = max(0, defaults.integer(forKey: "UsageCount"))
        if defaults === UserDefaults.standard {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }

        // 旧键名和编码保持兼容，迁移读取发生在订阅之前。
        let legacyTrigger = "SwitchToLastAppWithOptionClick"
        if defaults.object(forKey: legacyTrigger) != nil {
            lastAppSwitchTrigger = defaults.bool(forKey: legacyTrigger) ? .option : .disabled
        }
        if defaults.object(forKey: "UseBlurEffectForCircleRing") != nil,
           !defaults.bool(forKey: "UseBlurEffectForCircleRing") {
            circleRingBackgroundEffect = .solid
        }
        if defaults.bool(forKey: "useIconAppearAnimation") {
            iconAppearAnimationType = .clockwise
        }

        bind("AppShortcuts", \.shortcuts, $shortcuts, decode: { data in
            decodeStoredList(AppShortcut.self, from: data as? Data)
        }, encode: { try? JSONEncoder().encode($0) })
        bindEnum("AppTheme", \.theme, $theme)
        bind("LastAppSwitchTrigger", \.lastAppSwitchTrigger, $lastAppSwitchTrigger,
             decode: { ($0 as? String).flatMap(LastAppSwitchTrigger.init(rawValue:)) },
             encode: { [defaults] trigger in
                 defaults.set(trigger == .option, forKey: legacyTrigger)
                 return trigger.rawValue
             })
        bindEnum("OptionKeyActivationMode", \.optionKeyActivationMode, $optionKeyActivationMode)

        bindBool("EnableCircleRingMode", \.enableCircleRingMode, $enableCircleRingMode)
        bind("CircleRingSectorCount", \.circleRingSectorCount, $circleRingSectorCount, decode: { raw in (raw as? Int).map { min(max($0, 4), 12) } })
        bind("CircleRingWebsiteSectorCount", \.circleRingWebsiteSectorCount, $circleRingWebsiteSectorCount, decode: { raw in (raw as? Int).map { min(max($0, 4), 12) } })
        bind("CircleRingApps", \.circleRingApps, $circleRingApps)
        bind("CircleRingWebsites", \.circleRingWebsites, $circleRingWebsites)
        bindNumber("CircleRingLongPressThreshold", \.circleRingLongPressThreshold, $circleRingLongPressThreshold, 0...1)
        bindNumber("CircleRingSafeZoneMargin", \.circleRingSafeZoneMargin, $circleRingSafeZoneMargin, 0...300)

        bindNumber("CircleRingDiameter", \.circleRingDiameter, $circleRingDiameter, 200...500)
        bindNumber("CircleRingInnerDiameter", \.circleRingInnerDiameter, $circleRingInnerDiameter, 60...min(480, circleRingDiameter - 40))
        bindNumber("CircleRingIconSize", \.circleRingIconSize, $circleRingIconSize, 24...64)
        bindNumber("CircleRingIconCornerRadius", \.circleRingIconCornerRadius, $circleRingIconCornerRadius, 0...20)
        bindEnum("CircleRingTheme", \.circleRingTheme, $circleRingTheme)
        bindEnum("CircleRingBackgroundEffect", \.circleRingBackgroundEffect, $circleRingBackgroundEffect)
        bindNumber("CircleRingOpacity", \.circleRingOpacity, $circleRingOpacity, 0.1...1)
        bindBool("ShowAppNameInCircleRing", \.showAppNameInCircleRing, $showAppNameInCircleRing)
        bindBool("UseSectorHighlight", \.useSectorHighlight, $useSectorHighlight)
        bindNumber("SectorHighlightOpacity", \.sectorHighlightOpacity, $sectorHighlightOpacity, 0.05...1)
        bindEnum("SectorHighlightColor", \.sectorHighlightColor, $sectorHighlightColor)
        bindBool("ClickCircleAppToToggle", \.clickCircleAppToToggle, $clickCircleAppToToggle)

        bindBool("UseCircleRingAnimation", \.useCircleRingAnimation, $useCircleRingAnimation)
        bindNumber("CircleRingAnimationSpeed", \.circleRingAnimationSpeed, $circleRingAnimationSpeed, 0.1...1)
        bindEnum("IconAppearAnimationType", \.iconAppearAnimationType, $iconAppearAnimationType)
        bindNumber("IconAppearSpeed", \.iconAppearSpeed, $iconAppearSpeed, 0.01...0.2)
        bindBool("UseSectorHoverSound", \.useSectorHoverSound, $useSectorHoverSound)
        bindEnum("SectorHoverSoundType", \.sectorHoverSoundType, $sectorHoverSoundType)
        bindBool("UseCircleRingStartupSound", \.useCircleRingStartupSound, $useCircleRingStartupSound)
        bindEnum("CircleRingStartupSoundType", \.circleRingStartupSoundType, $circleRingStartupSoundType)
        bindBool("UseSectorHoverHaptic", \.useSectorHoverHaptic, $useSectorHoverHaptic)
        bindEnum("SectorHoverHapticStrength", \.sectorHoverHapticStrength, $sectorHoverHapticStrength)

        bindBool("ShowCustomImageInCircle", \.showCustomImageInCircle, $showCustomImageInCircle)
        bind("CustomCircleImagePath", \.customCircleImagePath, $customCircleImagePath)
        bindNumber("CustomCircleImageScale", \.customCircleImageScale, $customCircleImageScale, 0.1...5)
        bindNumber("CustomCircleImageOpacity", \.customCircleImageOpacity, $customCircleImageOpacity, 0.1...1)
        bindBool("ShowCustomImageInWebsiteCircle", \.showCustomImageInWebsiteCircle, $showCustomImageInWebsiteCircle)
        bind("CustomWebsiteCircleImagePath", \.customWebsiteCircleImagePath, $customWebsiteCircleImagePath)
        bindNumber("CustomWebsiteCircleImageScale", \.customWebsiteCircleImageScale, $customWebsiteCircleImageScale, 0.1...5)
        bindNumber("CustomWebsiteCircleImageOpacity", \.customWebsiteCircleImageOpacity, $customWebsiteCircleImageOpacity, 0.1...1)
    }

    private func bind<Value: Equatable>(
        _ key: String,
        _ property: ReferenceWritableKeyPath<AppSettings, Value>,
        _ publisher: @autoclosure () -> Published<Value>.Publisher,
        decode: (Any) -> Value? = { $0 as? Value },
        encode: @escaping (Value) -> Any? = { $0 }
    ) {
        if let value = defaults.object(forKey: key).flatMap(decode) {
            self[keyPath: property] = value
        }
        publisher().removeDuplicates().dropFirst().sink { [weak self] value in
            guard let self else { return }
            self.pendingValues[key] = { encode(value) }
            self.scheduleSave()
        }.store(in: &subscriptions)
    }

    private func bindBool(
        _ key: String,
        _ property: ReferenceWritableKeyPath<AppSettings, Bool>,
        _ publisher: @autoclosure () -> Published<Bool>.Publisher
    ) {
        bind(key, property, publisher(), decode: { [defaults] _ in defaults.bool(forKey: key) })
    }

    private func bindEnum<Value: RawRepresentable & Equatable>(
        _ key: String,
        _ property: ReferenceWritableKeyPath<AppSettings, Value>,
        _ publisher: @autoclosure () -> Published<Value>.Publisher
    ) where Value.RawValue == String {
        bind(key, property, publisher(),
             decode: { ($0 as? String).flatMap(Value.init(rawValue:)) }, encode: { $0.rawValue })
    }

    private func bindNumber(
        _ key: String,
        _ property: ReferenceWritableKeyPath<AppSettings, CGFloat>,
        _ publisher: @autoclosure () -> Published<CGFloat>.Publisher,
        _ range: ClosedRange<CGFloat>
    ) {
        bind(key, property, publisher(), decode: { raw in
            guard let value = (raw as? NSNumber)?.doubleValue, value.isFinite else { return nil }
            let number = CGFloat(value)
            return min(max(number, range.lowerBound), range.upperBound)
        }, encode: { Double($0) })
    }

    private func scheduleSave() {
        guard pendingSave == nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.saveSettings() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func saveSettings() {
        pendingSave?.cancel()
        pendingSave = nil
        let values = pendingValues
        pendingValues.removeAll(keepingCapacity: true)
        for (key, encode) in values {
            if let value = encode() {
                defaults.set(value, forKey: key)
            }
        }
    }

    func incrementUsageCount() {
        guard totalUsageCount < Int.max else { return }
        totalUsageCount += 1
        pendingValues["UsageCount"] = { [totalUsageCount] in totalUsageCount }
        scheduleSave()
    }

    func toggleLaunchAtLogin() {
        do {
            if launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            optiDebugLog("Failed to toggle launch at login: \(error)")
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
