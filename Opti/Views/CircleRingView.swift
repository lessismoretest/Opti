import SwiftUI
import AppKit
import AudioToolbox
import IOKit

final class HapticFeedbackManager {
    static let shared = HapticFeedbackManager()
    private var lastFeedbackTime: TimeInterval = -.infinity

    // IOKit 只提供近似的硬件识别，实际反馈由 AppKit 负责。
    private(set) lazy var isHapticFeedbackSupported: Bool = {
        let device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleMultitouchDevice"))
        if device != 0 {
            IOObjectRelease(device)
            return true
        }
        let platform = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard platform != 0 else { return false }
        defer { IOObjectRelease(platform) }
        let model = IORegistryEntryCreateCFProperty(platform, "model" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data
        return model.map { String(decoding: $0, as: UTF8.self).contains("Book") } ?? false
    }()

    func playHapticFeedback(strength: HapticFeedbackStrength? = nil) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastFeedbackTime >= 0.15 else { return }
        lastFeedbackTime = now

        let feedback = strength ?? AppSettings.shared.sectorHoverHapticStrength
        let pattern: NSHapticFeedbackManager.FeedbackPattern
        let sound: SystemSoundID
        switch feedback {
        case .light: (pattern, sound) = (.alignment, 1104)
        case .medium: (pattern, sound) = (.levelChange, 1057)
        case .strong: (pattern, sound) = (.generic, 1107)
        }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .default)
        if !isHapticFeedbackSupported { AudioServicesPlaySystemSound(sound) }
    }
}

struct CircleRingView: View {
    // 为玻璃外沿、阴影和展开动画的回弹保留绘制空间。
    static let outerPadding: CGFloat = 32

    @StateObject private var settings = AppSettings.shared
    @StateObject private var circleController = CircleRingController.shared
    @ObservedObject private var webIconManager = WebIconManager.shared
    @ObservedObject private var websiteManager = WebsiteManager.shared
    @State private var websiteSlots: [CircleRingWebsiteSlot] = []
    private var hoveredIndex: Int? { circleController.selectedAppIndex }
    @State var apps: [AppInfo] = []
    @Environment(\.colorScheme) var systemColorScheme
    
    // 音效播放器
    private let soundPlayer = SoundPlayer.shared
    
    // 震动反馈管理器
    private let hapticFeedbackManager = HapticFeedbackManager.shared
    
    // 添加状态变量追踪动画
    @State private var showRingAnimation: Bool = false
    @State private var ringScale: CGFloat = 0.5
    
    // 添加图标显示动画状态
    @State private var showIcons: [Bool] = []
    @State private var iconScales: [CGFloat] = []
    
    private var circleRadius: CGFloat {
        settings.circleRingDiameter / 2
    }
    
    // 根据设置获取当前应该使用的颜色方案
    private var effectiveColorScheme: ColorScheme {
        switch settings.circleRingTheme {
        case .light:
            return .light
        case .dark:
            return .dark
        case .system:
            return systemColorScheme
        }
    }
    
    private var glassTintColor: Color {
        effectiveColorScheme == .dark ? Color.black.opacity(0.15) : Color.white.opacity(0.15)
    }

    private var backgroundColor: Color {
        effectiveColorScheme == .dark ? Color.black.opacity(settings.circleRingOpacity) : Color.white.opacity(settings.circleRingOpacity)
    }
    
    // 获取扇区高亮颜色
    private var sectorHighlightColor: Color {
        // 如果用户选择了自定义颜色（非auto），直接使用该颜色
        if settings.sectorHighlightColor != .auto {
            return settings.sectorHighlightColor.color.opacity(settings.sectorHighlightOpacity)
        }
        
        // 否则根据当前主题自动选择颜色
        if effectiveColorScheme == .dark {
            return Color.white.opacity(settings.sectorHighlightOpacity)
        } else {
            return Color.black.opacity(settings.sectorHighlightOpacity)
        }
    }
    
    // 获取文本颜色
    private var textColor: Color {
        effectiveColorScheme == .dark ? Color.white : Color.black
    }
    
    // 获取文本背景颜色
    private var textBackgroundColor: Color {
        effectiveColorScheme == .dark ? Color.black.opacity(0.6) : Color.white.opacity(0.7)
    }
    
    private var activeSectorCount: Int {
        activeContentMode == .websites
            ? settings.circleRingWebsiteSectorCount
            : settings.circleRingSectorCount
    }

    private var activeContentMode: CircleRingController.ContentMode {
        circleController.activeSessionContentMode
    }
    
    var body: some View {
        GeometryReader { _ in
            ZStack {
                // 创建一个完全透明的视图作为占位符
                Color.clear
                
                circleRingBackground
                .scaleEffect(settings.useCircleRingAnimation ? ringScale : 1)
                .opacity(settings.useCircleRingAnimation ? (showRingAnimation ? 1 : 0) : 1)
                
                // 当鼠标悬停时绘制扇区高亮
                if settings.useSectorHighlight, let hoveredIdx = hoveredIndex,
                   hoveredIdx < min(activeSectorCount, apps.count) {
                    // 使用一个ZStack包裹以确保id正确应用于整个扇区
                    ZStack {
                        sectorHighlightShape(for: hoveredIdx)
                            .fill(sectorHighlightColor)
                    }
                    .animation(.easeInOut(duration: 0.2), value: hoveredIdx)
                    .transition(.opacity)
                    .id("sector-\(hoveredIdx)")  // 确保使用唯一id
                }
                
                // 显示自定义图片 - 应用圆环和网站圆环分别使用各自配置
                let showingWebsites = activeContentMode == .websites
                let activeShowCustomImage = showingWebsites
                    ? settings.showCustomImageInWebsiteCircle
                    : settings.showCustomImageInCircle
                let activeCustomImagePath = showingWebsites
                    ? settings.customWebsiteCircleImagePath
                    : settings.customCircleImagePath
                let activeCustomImageScale = showingWebsites
                    ? settings.customWebsiteCircleImageScale
                    : settings.customCircleImageScale
                let activeCustomImageOpacity = showingWebsites
                    ? settings.customWebsiteCircleImageOpacity
                    : settings.customCircleImageOpacity

                if circleController.isVisible && activeShowCustomImage && !activeCustomImagePath.isEmpty {
                    CustomCircleImage(imagePath: activeCustomImagePath,
                                    diameter: settings.circleRingInnerDiameter,
                                    scale: activeCustomImageScale,
                                    opacity: activeCustomImageOpacity)
                        .id("\(showingWebsites ? "websites" : "apps")-\(activeCustomImagePath)")
                        .scaleEffect(settings.useCircleRingAnimation ? ringScale : 1)
                        .opacity(settings.useCircleRingAnimation ? (showRingAnimation ? 1 : 0) : 1)
                }
                
                // 应用图标
                ForEach(0..<min(activeSectorCount, apps.count), id: \.self) { index in
                    appIconView(for: index)
                        .zIndex(hoveredIndex == index ? 1 : 0)
                        .opacity(settings.useCircleRingAnimation ? 
                                (settings.iconAppearAnimationType != .none ? 
                                 (index < showIcons.count && showIcons[index] ? 1 : 0) : 
                                 (showRingAnimation ? 1 : 0)) : 
                                1)
                }
                
            }
            .frame(width: settings.circleRingDiameter, height: settings.circleRingDiameter)
        }
        .frame(width: settings.circleRingDiameter, height: settings.circleRingDiameter)
        .padding(Self.outerPadding)
        .task(id: circleController.presentationID) {
            guard circleController.isVisible else { return }
            loadApps()
            await animateAppearance(presentationID: circleController.presentationID)
        }
        .onChange(of: activeContentMode) { _ in
            loadApps()
        }
        .onChange(of: hoveredIndex) { index in
            guard index != nil, circleController.isVisible else { return }
            if settings.useSectorHoverSound {
                soundPlayer.playRadarSound()
            }
            if settings.useSectorHoverHaptic {
                hapticFeedbackManager.playHapticFeedback()
            }
        }
        .onChange(of: settings.circleRingSectorCount) { _ in
            if activeContentMode == .apps {
                loadApps()
            }
        }
        .onChange(of: settings.circleRingApps) { _ in
            if activeContentMode == .apps {
                loadApps()
            }
        }
        .onChange(of: settings.circleRingWebsites) { _ in
            if activeContentMode == .websites {
                loadApps()
            }
        }
        .onChange(of: websiteManager.websites) { _ in
            if activeContentMode == .websites {
                loadApps()
            }
        }
        .onChange(of: settings.circleRingWebsiteSectorCount) { _ in
            if activeContentMode == .websites {
                loadApps()
            }
        }
    }

    @ViewBuilder
    private var circleRingBackground: some View {
        let shape = RingShape(
            innerRadius: settings.circleRingInnerDiameter / 2,
            outerRadius: settings.circleRingDiameter / 2
        )

        switch settings.circleRingBackgroundEffect {
        case .liquidGlass:
            if #available(macOS 26.0, *) {
                shape
                    .fill(Color.clear)
                    .glassEffect(.regular.tint(glassTintColor).interactive(), in: shape)
            } else {
                legacyBlurBackground(shape: shape)
            }
        case .legacyBlur:
            legacyBlurBackground(shape: shape)
        case .solid:
            shape.fill(backgroundColor)
        }
    }

    private func legacyBlurBackground(shape: RingShape) -> some View {
        shape
            .fill(.ultraThinMaterial)
            .overlay(shape.fill(backgroundColor.opacity(0.35)))
    }
    
    // SwiftUI 管理任务生命周期；隐藏圆环时自动取消未完成的动画延时。
    @MainActor
    private func animateAppearance(presentationID: Int) async {
        let iconCount = min(activeSectorCount, apps.count)
        let animatesIcons = settings.iconAppearAnimationType != .none
        ringScale = settings.useCircleRingAnimation ? 0.5 : 1
        showRingAnimation = !settings.useCircleRingAnimation
        showIcons = Array(repeating: !animatesIcons || !settings.useCircleRingAnimation, count: iconCount)
        iconScales = Array(repeating: 0.5, count: iconCount)
        if settings.useCircleRingStartupSound {
            soundPlayer.playStartupSound()
        }
        guard settings.useCircleRingAnimation else { return }

        do {
            try await Task.sleep(nanoseconds: 50_000_000)
            guard circleController.isVisible, circleController.presentationID == presentationID else { return }
            withAnimation(.spring(response: settings.circleRingAnimationSpeed, dampingFraction: 0.7)) {
                showRingAnimation = true
                ringScale = 1
            }
            guard animatesIcons else { return }
            try await Task.sleep(nanoseconds: 150_000_000)
            let indices = settings.iconAppearAnimationType == .counterClockwise
                ? Array((0..<iconCount).reversed()) : Array(0..<iconCount)
            for (order, index) in indices.enumerated() {
                try Task.checkCancellation()
                guard circleController.isVisible, circleController.presentationID == presentationID else { return }
                withAnimation(.spring(response: 0.2, dampingFraction: 0.5, blendDuration: 0.2)) {
                    if index < showIcons.count && index < iconScales.count {
                        showIcons[index] = true
                        iconScales[index] = 1
                    }
                }
                if order < iconCount - 1 {
                    try await Task.sleep(nanoseconds: UInt64(max(0, settings.iconAppearSpeed) * 0.5 * 1_000_000_000))
                }
            }
        } catch is CancellationError {
            // 圆环已隐藏，丢弃本次展示的后续动画。
        } catch {
            optiDebugLog("[CircleRingView] 动画任务失败: \(error)")
        }
    }

    // 加载应用列表
    func loadApps() {
        defer {
            let count = min(activeSectorCount, apps.count)
            if showIcons.count != count {
                showIcons = Array(repeating: true, count: count)
                iconScales = Array(repeating: 1, count: count)
            }
        }
        if activeContentMode == .websites {
            loadWebsites()
            optiDebugLog("[CircleRingView] 最终加载了 \(apps.count) 个网站")
            return
        }

        apps = AppInfo.ringApps(bundleIDs: settings.circleRingApps, count: settings.circleRingSectorCount)
        websiteSlots = []
    }

    private func loadWebsites() {
        websiteSlots = CircleRingWebsiteSlot.resolve(
            configuredIDs: settings.circleRingWebsites,
            sectorCount: settings.circleRingWebsiteSectorCount,
            index: websiteManager.index
        )
        apps = websiteSlots.map { $0.displayInfo() }
        webIconManager.preloadIcons(for: websiteSlots.compactMap(\.website))
    }

    // 计算每个应用图标的位置
    private func positionForIndex(_ index: Int, totalCount: Int) -> CGPoint {
        // 计算每个扇区的角度
        let angleSlice = 2 * CGFloat.pi / CGFloat(totalCount)
        let innerRadius = settings.circleRingInnerDiameter / 2
        let outerRadius = circleRadius
        
        // 计算图标应该放置的半径位置 - 内圈和外圈之间的中点
        let iconRadius = (innerRadius + outerRadius) / 2
        
        // 扇区中心角度 - 第一个扇区(index=0)从正上方开始，顺时针旋转
        let angle = (.pi / 2) - angleSlice * CGFloat(index) - (angleSlice / 2)
        
        // 计算位置 (注意SwiftUI中Y轴是向下为正，所以y坐标需要取反)
        let x = iconRadius * cos(angle)
        let y = -iconRadius * sin(angle)
        
        return CGPoint(x: x, y: y)
    }
    
    // 创建单个应用图标视图
    private func appIconView(for index: Int) -> some View {
        let totalCount = min(activeSectorCount, apps.count)
        let app = apps[index]
        let position = positionForIndex(index, totalCount: totalCount)
        let iconSize = settings.circleRingIconSize
        let displayIconSize = app.bundleId.hasPrefix("website.") ? iconSize * 0.86 : iconSize
        let isHovered = hoveredIndex == index
        let website = activeContentMode == .websites && index < websiteSlots.count ? websiteSlots[index].website : nil
        let icon = website.flatMap { webIconManager.icon(for: $0) } ?? app.icon
        
        return ZStack {
            // 应用图标
            Image(nsImage: icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: displayIconSize, height: displayIconSize)
                .cornerRadius(settings.circleRingIconCornerRadius)
                .shadow(color: .black.opacity(0.3), radius: isHovered ? 4 : 2, x: 0, y: 2)
                .scaleEffect(settings.iconAppearAnimationType != .none && settings.useCircleRingAnimation ?
                            (index < min(iconScales.count, showIcons.count) ? (showIcons[index] ? 1.0 : iconScales[index]) : 1.0) :
                            (isHovered ? 1.1 : 1.0))
                .animation(.spring(response: 0.2), value: isHovered)
            
            // 显示应用名称
            if isHovered && settings.showAppNameInCircleRing {
                Text(app.name)
                    .font(.caption)
                    .foregroundColor(textColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(textBackgroundColor)
                    .cornerRadius(4)
                    .offset(y: iconSize / 2 + 16)
                    .transition(.opacity)
            }
        }
        .position(x: position.x + circleRadius, y: position.y + circleRadius)
    }
    
    private func sectorHighlightShape(for index: Int) -> some Shape {
        let slice = 2 * CGFloat.pi / CGFloat(min(activeSectorCount, apps.count))
        let start = slice * CGFloat(index) - .pi / 2
        return SectorShape(center: CGPoint(x: circleRadius, y: circleRadius), radius: circleRadius,
                           innerRadius: settings.circleRingInnerDiameter / 2,
                           startAngle: start, endAngle: start + slice)
    }
}

struct SectorShape: Shape {
    let center: CGPoint
    let radius: CGFloat
    let innerRadius: CGFloat
    let startAngle: CGFloat  // 原始角度（atan2计算得到的角度）
    let endAngle: CGFloat    // 原始角度（atan2计算得到的角度）
    var cornerRadius: CGFloat = 3
    
    func path(in rect: CGRect) -> Path {
        guard radius > innerRadius, innerRadius >= 0 else { return Path() }
        let inset = min(cornerRadius / (radius * 1.5), (endAngle - startAngle) / 3)
        let start = Angle(radians: startAngle + inset)
        let end = Angle(radians: endAngle - inset)
        func point(radius: CGFloat, angle: Double) -> CGPoint {
            CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
        func control(radius: CGFloat, angle: Double, turn: Double) -> CGPoint {
            let base = point(radius: radius, angle: angle)
            return CGPoint(x: base.x + cornerRadius * cos(angle + turn), y: base.y + cornerRadius * sin(angle + turn))
        }
        var path = Path()
        path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
        path.addQuadCurve(to: point(radius: innerRadius, angle: end.radians),
                          control: control(radius: radius, angle: end.radians, turn: .pi / 2))
        path.addArc(center: center, radius: innerRadius, startAngle: end, endAngle: start, clockwise: true)
        path.addQuadCurve(to: point(radius: radius, angle: start.radians),
                          control: control(radius: innerRadius, angle: start.radians, turn: -.pi / 2))
        path.closeSubpath()
        return path
    }
}

final class SoundPlayer {
    static let shared = SoundPlayer()

    private var sounds: [String: NSSound] = [:]
    private var lastHoverTime: TimeInterval = -.infinity

    func playStartupSound() {
        let name: String
        switch AppSettings.shared.circleRingStartupSoundType {
        case .none: return
        case .hero: name = "Hero"
        case .magic: name = "Glass"
        case .sparkle: name = "Pop"
        case .chime: name = "Tink"
        case .bell: name = "Bottle"
        case .crystal: name = "Ping"
        case .cosmic: name = "Submarine"
        case .fairy: name = "Purr"
        case .mystic: name = "Morse"
        }
        play(name, fallback: "Hero")
    }

    func playRadarSound() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastHoverTime >= 0.15 else { return }
        lastHoverTime = now
        let type = AppSettings.shared.sectorHoverSoundType
        play(type == .click ? "Tink" : type.rawValue.capitalized, fallback: "Tink")
    }

    private func play(_ name: String, fallback: String) {
        guard let sound = sounds[name] ?? NSSound(named: name) ?? NSSound(named: fallback) else { return }
        sounds[name] = sound
        if sound.isPlaying { sound.stop() }
        sound.volume = 0.7
        sound.currentTime = 0
        sound.play()
    }
}

struct RingShape: Shape {
    var innerRadius: CGFloat
    var outerRadius: CGFloat
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        
        // 计算圆心
        let center = CGPoint(x: rect.midX, y: rect.midY)
        
        // 创建外圆路径
        path.addArc(center: center, 
                   radius: outerRadius, 
                   startAngle: Angle(degrees: 0), 
                   endAngle: Angle(degrees: 360), 
                   clockwise: false)
        
        // 创建内圆路径(逆时针方向，这样可以挖空内部)
        path.addArc(center: center, 
                   radius: innerRadius, 
                   startAngle: Angle(degrees: 360), 
                   endAngle: Angle(degrees: 0), 
                   clockwise: true)
        
        // 闭合路径
        path.closeSubpath()
        
        return path
    }
}

private struct CustomCircleImage: View {
    let imagePath: String
    let diameter: CGFloat
    let scale: CGFloat
    let opacity: CGFloat
    @State private var image: NSImage?

    private static let images: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 6
        return cache
    }()

    private var url: URL {
        if let url = URL(string: imagePath), url.scheme != nil { return url }
        return URL(fileURLWithPath: imagePath)
    }

    var body: some View {
        Group {
            if let image {
                if url.pathExtension.lowercased() == "gif" {
                    AnimatedGIFView(image: image)
                } else {
                    Image(nsImage: image).resizable().scaledToFit()
                }
            } else {
                Circle().stroke(.gray.opacity(0.3), lineWidth: 1)
            }
        }
        .frame(width: diameter * scale, height: diameter * scale)
        .clipShape(Circle())
        .opacity(opacity)
        .task(id: url) { await load() }
    }

    private func load() async {
        let url = url
        image = Self.images.object(forKey: url as NSURL)
        guard image == nil else { return }
        let loaded: NSImage?
        if url.isFileURL {
            let data = await Task.detached(priority: .userInitiated) {
                try? Data(contentsOf: url, options: .mappedIfSafe)
            }.value
            loaded = data.flatMap(NSImage.init(data:))
        } else if let scheme = url.scheme, ["http", "https"].contains(scheme.lowercased()),
                  let data = try? await URLSession.shared.boundedImageData(from: url, limit: 32 * 1_048_576) {
            loaded = NSImage(data: data)
        } else {
            loaded = nil
        }

        guard !Task.isCancelled, let loaded else { return }
        Self.images.setObject(loaded, forKey: url as NSURL)
        image = loaded
    }
}

private struct AnimatedGIFView: NSViewRepresentable {
    let image: NSImage

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        view.animates = true
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        if view.image !== image { view.image = image }
    }

    static func dismantleNSView(_ view: NSImageView, coordinator: ()) {
        view.animates = false
    }
}
