import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct CircleRingSettingsView: View {
    private struct SectorSelection: Identifiable {
        let index: Int
        var id: Int { index }
    }

    @StateObject private var settings = AppSettings.shared
    @StateObject private var websiteManager = WebsiteManager.shared
    @State private var appSelectorSector: SectorSelection? = nil
    @State private var websiteSelectorSector: SectorSelection? = nil
    @State private var predefinedImages: [PredefinedImage] = []
    @ObservedObject private var webIconManager = WebIconManager.shared
    
    var body: some View {
        Form {
            // 基础设置组
            Section {
                Toggle("启用圆环模式", isOn: $settings.enableCircleRingMode)
                
                Text("在系统中按住 Option 键会在鼠标周围显示圆环快捷应用面板")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
            } header: {
                Text("基础设置")
            }
            
            if settings.enableCircleRingMode {
                // 长按时间间隔设置
                Section {
                    CircleRingSliderRow(
                        title: "长按时间间隔",
                        value: $settings.circleRingLongPressThreshold,
                        range: 0...1.0,
                        step: 0.1,
                        valueFormatter: { String(format: "%.1f秒", $0) }
                    )
                    Text("按住Option键多长时间后显示圆环")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.vertical, 4)

                    CircleRingSliderRow(
                        title: "边缘安全区域",
                        value: $settings.circleRingSafeZoneMargin,
                        range: 0...300,
                        step: 10,
                        valueFormatter: { $0 == 0 ? "关闭" : String(format: "%.0fpx", $0) }
                    )
                    Text("鼠标距屏幕边缘小于此距离时不触发圆环，避免在点击 Dock 或边角时误触")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.vertical, 4)
                } header: {
                    Text("触发设置")
                }
                
                // 应用选择器
                Section {
                    // 移动扇区数量设置到这里
                    Picker("扇区数量", selection: $settings.circleRingSectorCount) {
                        ForEach(4...12, id: \.self) { count in
                            Text("\(count)").tag(count)
                        }
                    }
                    
                    // 圆环扇区可视化
                    CircleRingSectorVisualizer(
                        sectorCount: settings.circleRingSectorCount,
                        apps: AppInfo.ringApps(bundleIDs: settings.circleRingApps, count: settings.circleRingSectorCount),
                        selectionHint: "拖拽图标调整位置 • 点击扇区选择应用",
                        onSelectSector: { appSelectorSector = SectorSelection(index: $0) },
                        onSwapSectors: { swap($0, $1, in: $settings.circleRingApps, count: settings.circleRingSectorCount) },
                        settings: settings
                    )
                    .frame(height: 250)
                    .padding(.vertical, 10)
                    
                    if settings.circleRingApps.isEmpty {
                        Text("尚未配置应用，点击扇区选择应用")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.vertical, 4)
                    }
                } header: {
                    Text("应用圆环设置")
                } footer: {
                    Text("未配置的扇区显示“未配置”，无法找到的应用显示“应用已失效”，不会自动填充系统应用。")
                        .font(.caption)
                }

                Section {
                    Picker("网站扇区数量", selection: $settings.circleRingWebsiteSectorCount) {
                        ForEach(4...12, id: \.self) { count in
                            Text("\(count)").tag(count)
                        }
                    }

                    CircleRingSectorVisualizer(
                        sectorCount: settings.circleRingWebsiteSectorCount,
                        apps: configuredWebsiteSlots.map { $0.displayInfo(icon: $0.website.flatMap(webIconManager.icon)) },
                        selectionHint: "拖拽图标调整位置 • 点击扇区配置网站",
                        onSelectSector: { websiteSelectorSector = SectorSelection(index: $0) },
                        onSwapSectors: { swap($0, $1, in: $settings.circleRingWebsites, count: settings.circleRingWebsiteSectorCount) },
                        settings: settings
                    )
                    .onAppear { preloadWebsiteIcons() }
                    .onChange(of: settings.circleRingWebsites) { _ in preloadWebsiteIcons() }
                    .onChange(of: settings.circleRingWebsiteSectorCount) { _ in preloadWebsiteIcons() }
                    .onChange(of: websiteManager.websites) { _ in preloadWebsiteIcons() }
                    .frame(height: 250)
                    .padding(.vertical, 10)
                } header: {
                    Text("网站圆环设置")
                } footer: {
                    Text("按住 Option + Command 时显示网站圆环；点击扇区可编辑网址，拖拽图标可调整顺序。")
                        .font(.caption)
                }
                
                // 圆环外观
                Section {
                    // 基础外观设置
                    Group {
                        Text("基础外观")
                            .font(.headline)
                            .padding(.bottom, 4)
                            
                        Picker("主题模式", selection: $settings.circleRingTheme) {
                            Text("跟随系统").tag(CircleRingTheme.system)
                            Text("浅色模式").tag(CircleRingTheme.light)
                            Text("深色模式").tag(CircleRingTheme.dark)
                        }

                        Picker("背景效果", selection: $settings.circleRingBackgroundEffect) {
                            Text(CircleRingBackgroundEffect.legacyBlur.description).tag(CircleRingBackgroundEffect.legacyBlur)
                            Text(CircleRingBackgroundEffect.liquidGlass.description).tag(CircleRingBackgroundEffect.liquidGlass)
                            Text(CircleRingBackgroundEffect.solid.description).tag(CircleRingBackgroundEffect.solid)
                        }
                        .help("Liquid Glass 仅在 macOS 26 或更高版本启用，较低系统会回退到传统毛玻璃")

                        if settings.circleRingBackgroundEffect == .solid {
                            CircleRingSliderRow(
                                title: "圆环透明度",
                                value: $settings.circleRingOpacity,
                                range: 0.1...1.0,
                                step: 0.1,
                                valueFormatter: { String(format: "%.1f", $0) }
                            )
                        }
                        
                        CircleRingSliderRow(
                            title: "圆环直径",
                            value: $settings.circleRingDiameter,
                            range: 200...500,
                            step: 10,
                            valueFormatter: { "\(Int($0))px" },
                            onChange: {
                                settings.circleRingInnerDiameter = min(settings.circleRingInnerDiameter, settings.circleRingDiameter - 40)
                            }
                        )
                        
                        CircleRingSliderRow(
                            title: "内圆直径",
                            value: $settings.circleRingInnerDiameter,
                            range: 60...min(480, max(60, settings.circleRingDiameter - 40)),
                            step: 10,
                            valueFormatter: { "\(Int($0))px" }
                        )
                    }
                    
                    Divider()
                        .padding(.vertical, 6)
                        
                    // 图标设置
                    Group {
                        Text("图标外观")
                            .font(.headline)
                            .padding(.bottom, 4)
                            
                        CircleRingSliderRow(
                            title: "应用图标大小",
                            value: $settings.circleRingIconSize,
                            range: 24...64,
                            step: 4,
                            valueFormatter: { "\(Int($0))px" }
                        )
                        
                        CircleRingSliderRow(
                            title: "图标圆角",
                            value: $settings.circleRingIconCornerRadius,
                            range: 0...20,
                            step: 2,
                            valueFormatter: { "\(Int($0))px" }
                        )
                        
                        Toggle("显示应用名称", isOn: $settings.showAppNameInCircleRing)
                            .help("悬停图标时显示应用名称")
                    }
                    
                    Divider()
                        .padding(.vertical, 6)
                        
                    Group {
                        Text("自定义图片").font(.headline).padding(.bottom, 4)
                        customImageSettings("应用圆环", enabled: $settings.showCustomImageInCircle,
                                            path: $settings.customCircleImagePath, scale: $settings.customCircleImageScale,
                                            opacity: $settings.customCircleImageOpacity)
                        Divider().padding(.vertical, 4)
                        customImageSettings("网站圆环", enabled: $settings.showCustomImageInWebsiteCircle,
                                            path: $settings.customWebsiteCircleImagePath,
                                            scale: $settings.customWebsiteCircleImageScale,
                                            opacity: $settings.customWebsiteCircleImageOpacity)
                    }

                    Divider()
                        .padding(.vertical, 6)
                    
                    // 听觉反馈分组
                    Group {
                        Text("听觉反馈")
                            .font(.headline)
                            .padding(.bottom, 4)
                        
                        Toggle("启用扇区悬停音效", isOn: $settings.useSectorHoverSound)
                            .help("切换扇区时播放雷达扫描音效")
                        
                        if settings.useSectorHoverSound {
                            Picker("音效类型", selection: $settings.sectorHoverSoundType) {
                                soundOptions("基础音效", [SectorHoverSoundType.ping, .tink, .submarine, .bottle], name: \.description)
                                soundOptions("轻快音效", [SectorHoverSoundType.click, .pop], name: \.description)
                                soundOptions("动物音效", [SectorHoverSoundType.frog, .purr], name: \.description)
                                soundOptions("其他音效", [SectorHoverSoundType.basso, .funk, .glass, .morse, .sosumi], name: \.description)
                            }
                            .onChange(of: settings.sectorHoverSoundType) { newValue in
                                // 播放示例音效
                                SoundPlayer.shared.playRadarSound()
                            }
                            .pickerStyle(.menu)
                            .help("选择扇区切换时播放的音效类型")
                        }
                        
                        Divider()
                            .padding(.vertical, 4)
                        
                        Toggle("启用圆环启动音效", isOn: $settings.useCircleRingStartupSound)
                            .help("显示圆环时播放启动音效")
                        
                        if settings.useCircleRingStartupSound {
                            Picker("启动音效", selection: $settings.circleRingStartupSoundType) {
                                Text(CircleRingStartupSoundType.none.description).tag(CircleRingStartupSoundType.none)
                                soundOptions("基础音效", [CircleRingStartupSoundType.hero, .magic, .sparkle], name: \.description)
                                soundOptions("自然音效", [CircleRingStartupSoundType.chime, .bell, .crystal], name: \.description)
                                soundOptions("奇幻音效", [CircleRingStartupSoundType.cosmic, .fairy, .mystic], name: \.description)
                            }
                            .onChange(of: settings.circleRingStartupSoundType) { newValue in
                                // 播放示例音效
                                SoundPlayer.shared.playStartupSound()
                            }
                            .pickerStyle(.menu)
                            .help("选择圆环启动时播放的音效类型")
                        }
                    }
                    
                    Divider()
                        .padding(.vertical, 6)
                    
                    // 触觉反馈分组
                    Group {
                        Text("触觉反馈")
                            .font(.headline)
                            .padding(.bottom, 4)
                        
                        // 添加震动反馈设置
                        Toggle("启用扇区悬停触控板震动", isOn: $settings.useSectorHoverHaptic)
                            .help("切换扇区时触发触控板震动反馈(需要Force Touch触控板)")
                        
                        if settings.useSectorHoverHaptic {
                            Picker("震动强度", selection: $settings.sectorHoverHapticStrength) {
                                Text(HapticFeedbackStrength.light.description).tag(HapticFeedbackStrength.light)
                                Text(HapticFeedbackStrength.medium.description).tag(HapticFeedbackStrength.medium)
                                Text(HapticFeedbackStrength.strong.description).tag(HapticFeedbackStrength.strong)
                            }
                            .onChange(of: settings.sectorHoverHapticStrength) { newValue in
                                // 播放示例震动
                                HapticFeedbackManager.shared.playHapticFeedback(strength: newValue)
                            }
                            .pickerStyle(.menu)
                            .help("选择扇区切换时的触控板震动强度，需要Force Touch触控板支持")
                            
                            if HapticFeedbackManager.shared.isHapticFeedbackSupported {
                                Text("您的设备支持触控板震动")
                                    .font(.caption)
                                    .foregroundColor(.green)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                            } else {
                                Text("注意：您的设备可能不支持Force Touch触控板震动")
                                    .font(.caption)
                                    .foregroundColor(.orange)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                        }
                    }
                    
                    Divider()
                        .padding(.vertical, 6)
                    
                    // 动画效果分组
                    Group {
                        Text("动画效果")
                            .font(.headline)
                            .padding(.bottom, 4)
                        
                        Toggle("启用圆环展开动效", isOn: $settings.useCircleRingAnimation)
                            .help("显示圆环时播放展开动画效果")
                        
                        if settings.useCircleRingAnimation {
                            CircleRingSliderRow(
                                title: "展开动效速度",
                                value: $settings.circleRingAnimationSpeed,
                                range: 0.1...1.0,
                                step: 0.1,
                                valueFormatter: { value in
                                    let speed = 1 / value
                                    if speed >= 8 {
                                        return "快 (\(String(format: "%.1f", speed))x)"
                                    } else if speed >= 4 {
                                        return "中等 (\(String(format: "%.1f", speed))x)"
                                    } else {
                                        return "慢 (\(String(format: "%.1f", speed))x)"
                                    }
                                }
                            )
                            .help("调整圆环展开的速度，值越小展开越快")
                            
                            Picker("图标载入动效", selection: $settings.iconAppearAnimationType) {
                                Text(IconAppearAnimationType.none.description).tag(IconAppearAnimationType.none)
                                Text(IconAppearAnimationType.clockwise.description).tag(IconAppearAnimationType.clockwise)
                                Text(IconAppearAnimationType.counterClockwise.description).tag(IconAppearAnimationType.counterClockwise)
                            }
                            .help("图标显示时的动画效果")
                            
                            if settings.iconAppearAnimationType != .none {
                                CircleRingSliderRow(
                                    title: "图标显示速度",
                                    value: $settings.iconAppearSpeed,
                                    range: 0.01...0.2,
                                    step: 0.01,
                                    valueFormatter: { value in
                                        let speed = 1 / value
                                        if speed >= 10 {
                                            return "快 (\(Int(speed))图标/秒)"
                                        } else {
                                            return "中等 (\(String(format: "%.1f", speed))图标/秒)"
                                        }
                                    }
                                )
                                .help("调整图标显示的速度，值越小显示越快")
                            }
                        }
                    }
                } header: {
                    Text("交互效果")
                }
                
                // 交互行为设置
                Group {
                    Text("交互行为")
                        .font(.headline)
                        .padding(.bottom, 4)
                        
                    Toggle("点击当前运行应用切换到上一个应用", isOn: $settings.clickCircleAppToToggle)
                        .help("启用后，点击圆环中已在运行的当前应用时会切换回上一个使用的应用")
                        
                    Text("类似于 Command+Tab 的功能，可快速在两个应用之间切换")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.bottom, 4)
                }
                
                Divider()
                    .padding(.vertical, 6)
                
                // 使用说明
                Section {
                    Text("1. 在任意位置按住 Option 键，圆环会出现在鼠标周围")
                    Text("2. 将鼠标移动到想要打开的应用图标上")
                    Text("3. 松开 Option 键即可打开对应的应用")
                    Text("4. 按住 Option + Command 时，会显示网站圆环并在松开后打开网站")
                } header: {
                    Text("使用说明")
                }
            }
        }
        .formStyle(.grouped)
        .sheet(item: $appSelectorSector) { selection in
            AppSelectionView(
                title: "选择扇区 \(selection.index + 1) 应用",
                selectedBundleId: currentBundleId(for: selection.index)
            ) { bundleId, _ in
                updateAppForSector(selection.index, bundleId: bundleId)
            }
        }
        .sheet(item: $websiteSelectorSector) { selection in
            WebsiteBindingView(title: "配置网站扇区", detail: "扇区 \(selection.index + 1)", action: "保存",
                               current: currentWebsite(for: selection.index),
                               onClear: { clearWebsiteForSector(selection.index) }) { url in
                updateWebsiteForSector(selection.index, website: websiteManager.website(for: url))
            }
        }
        .task(id: settings.enableCircleRingMode && (settings.showCustomImageInCircle || settings.showCustomImageInWebsiteCircle)) {
            guard settings.enableCircleRingMode, settings.showCustomImageInCircle || settings.showCustomImageInWebsiteCircle,
                  predefinedImages.isEmpty else { return }
            let images = await Task.detached(priority: .utility) { PredefinedImage.load() }.value
            if !Task.isCancelled { predefinedImages = images }
        }
        .padding(.vertical, 8)
    }

    private func soundOptions<Value: Hashable>(_ title: String, _ values: [Value],
                                                name: KeyPath<Value, String>) -> some View {
        Section(title) {
            ForEach(values, id: \.self) { Text($0[keyPath: name]).tag($0) }
        }
    }

    private func currentBundleId(for index: Int) -> String? {
        let apps = settings.circleRingApps
        guard apps.indices.contains(index), !apps[index].isEmpty else { return nil }
        return apps[index]
    }

    private func updateAppForSector(_ index: Int, bundleId: String) {
        assign(bundleId, at: index, in: $settings.circleRingApps, count: settings.circleRingSectorCount)
        appSelectorSector = nil
    }

    private func currentWebsite(for index: Int) -> Website? {
        let websites = settings.circleRingWebsites
        guard websites.indices.contains(index), let id = UUID(uuidString: websites[index]) else { return nil }
        return websiteManager.index.byID[id]
    }

    private var configuredWebsiteSlots: [CircleRingWebsiteSlot] {
        CircleRingWebsiteSlot.resolve(configuredIDs: settings.circleRingWebsites,
                                      sectorCount: settings.circleRingWebsiteSectorCount,
                                      index: websiteManager.index)
    }

    private func preloadWebsiteIcons() {
        webIconManager.preloadIcons(for: configuredWebsiteSlots.compactMap(\.website))
    }

    private func updateWebsiteForSector(_ index: Int, website: Website) {
        assign(website.id.uuidString, at: index, in: $settings.circleRingWebsites, count: settings.circleRingWebsiteSectorCount)
        websiteSelectorSector = nil
    }

    private func clearWebsiteForSector(_ index: Int) {
        assign("", at: index, in: $settings.circleRingWebsites, count: settings.circleRingWebsiteSectorCount)
    }

    private func assign(_ value: String, at index: Int, in binding: Binding<[String]>, count: Int) {
        guard (0..<count).contains(index) else { return }
        var items = binding.wrappedValue
        while items.count <= index { items.append("") }
        items[index] = value
        saveSlots(items, to: binding)
    }

    private func swap(_ first: Int, _ second: Int, in binding: Binding<[String]>, count: Int) {
        guard (0..<count).contains(first), (0..<count).contains(second), first != second else { return }
        var items = binding.wrappedValue
        while items.count <= max(first, second) { items.append("") }
        items.swapAt(first, second)
        saveSlots(items, to: binding)
    }

    private func saveSlots(_ slots: [String], to binding: Binding<[String]>) {
        var slots = slots
        while slots.last == "" { slots.removeLast() }
        binding.wrappedValue = slots
        settings.saveSettings()
    }

    @ViewBuilder
    private func customImageSettings(_ title: String, enabled: Binding<Bool>, path: Binding<String>,
                                     scale: Binding<CGFloat>, opacity: Binding<CGFloat>) -> some View {
        Text(title).font(.subheadline).foregroundStyle(.secondary)
        Toggle("显示自定义图片", isOn: enabled)
            .help("在\(title)内圆中显示自定义图片")

        if enabled.wrappedValue {
            HStack {
                Text("自定义图片")
                Spacer()
                if !path.wrappedValue.isEmpty {
                    Text("已选择图片").font(.caption).foregroundStyle(.secondary)
                }
                Button("选择图片") { selectImage(for: title, path: path) }
                if !path.wrappedValue.isEmpty {
                    Button("清除") { path.wrappedValue = "" }.foregroundStyle(.red)
                }
            }

            VStack(alignment: .leading) {
                Text("预定义图片").font(.subheadline).padding(.top, 8)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 15) {
                        ForEach(predefinedImages) { image in
                            Button {
                                if let installed = image.installedPath() { path.wrappedValue = installed }
                            } label: {
                                VStack {
                                    Image(nsImage: image.thumbnail)
                                        .resizable().scaledToFit().frame(width: 60, height: 60)
                                        .clipShape(Circle())
                                        .overlay(Circle().stroke(image.matches(path.wrappedValue) ? .blue : .clear, lineWidth: 2))
                                    Text(image.name).font(.caption).lineLimit(1).truncationMode(.middle).frame(width: 70)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Text("所有素材来自网络，侵权请联系开发者删除。")
                    .font(.caption).foregroundStyle(.secondary)
            }

            CircleRingSliderRow(title: "图片大小", value: scale, range: 0.1...5, step: 0.05,
                                valueFormatter: { String(format: "%.2f", $0) })
            CircleRingSliderRow(title: "图片透明度", value: opacity, range: 0.1...1, step: 0.1,
                                valueFormatter: { String(format: "%.1f", $0) })
        }
    }

    private func selectImage(for title: String, path: Binding<String>) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["jpg", "jpeg", "png", "gif", "webp", "tiff", "heic"].compactMap { UTType(filenameExtension: $0) }
        panel.title = "选择\(title)显示图片"
        panel.begin { response in
            if response == .OK, let url = panel.url { path.wrappedValue = url.path }
        }
    }
}

private struct CircleRingSectorVisualizer: View {
    let sectorCount: Int
    let apps: [AppInfo]
    let selectionHint: String
    let onSelectSector: (Int) -> Void
    let onSwapSectors: (Int, Int) -> Void
    @ObservedObject var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovered: Int?
    @State private var drag: DragState?
    @State private var showHint = false
    @GestureState private var gestureActive = false

    private struct DragState {
        let index: Int
        let point: CGPoint
        let target: Int?
    }

    var body: some View {
        GeometryReader { geometry in
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let radius = min(center.x, center.y) * 0.9
            let scale = radius * 2 / settings.circleRingDiameter
            let inner = settings.circleRingInnerDiameter * scale / 2
            let iconSize = settings.circleRingIconSize * scale
            let angle = 2 * CGFloat.pi / CGFloat(sectorCount)
            let points = (0..<sectorCount).map {
                Self.point(from: center, angle: angle * (CGFloat($0) + 0.5) - .pi / 2, radius: (inner + radius) / 2)
            }
            let highlight = colorScheme == .dark ? Color.white.opacity(0.2) : Color.black.opacity(0.1)

            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Circle().fill(highlight.opacity(0.6)).frame(width: radius * 2, height: radius * 2)
                    ForEach(points.indices, id: \.self) { index in
                        let start = angle * CGFloat(index) - .pi / 2
                        let shape = SectorShape(center: center, radius: radius, innerRadius: inner,
                                                startAngle: start, endAngle: start + angle, cornerRadius: 0)
                        Button { onSelectSector(index) } label: {
                            shape.fill(hovered == index ? highlight : .clear).contentShape(shape)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("扇区 \(index + 1)")
                        .allowsHitTesting(drag == nil)
                        .onHover { inside in
                            if inside { hovered = index }
                            else if hovered == index { hovered = nil }
                        }

                        Text("\(index + 1)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                            .position(Self.point(from: center, angle: start + angle / 2,
                                                 radius: max(0, radius - max(8, 12 * scale))))
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)

                        if apps.indices.contains(index) {
                            icon(at: index, size: iconSize, scale: scale)
                                .background(Circle().fill(hovered == index ? highlight : .clear).padding(-4 * scale))
                                .help(apps[index].name)
                                .contentShape(Rectangle())
                                .onTapGesture { onSelectSector(index) }
                                .gesture(dragGesture(from: index, points: points, iconSize: iconSize))
                                .position(points[index])
                                .opacity(drag?.index == index ? 0.3 : 1)
                        }
                    }
                    if let drag, apps.indices.contains(drag.index) {
                        if let target = drag.target, points.indices.contains(target) {
                            Circle().stroke(.blue, lineWidth: 2)
                                .frame(width: iconSize + 16 * scale, height: iconSize + 16 * scale)
                                .position(points[target])
                                .allowsHitTesting(false)
                        }
                        icon(at: drag.index, size: iconSize + 6 * scale, scale: scale)
                            .scaleEffect(1.15)
                            .shadow(color: .blue.opacity(0.3), radius: 6)
                            .position(drag.point)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)

                if showHint {
                    Text(selectionHint).font(.caption).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
                        .padding(10).allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .task {
                do {
                    try await Task.sleep(for: .seconds(1))
                    withAnimation { showHint = true }
                    try await Task.sleep(for: .seconds(5))
                    withAnimation { showHint = false }
                } catch { showHint = false }
            }
            .onChange(of: gestureActive) { active in if !active { drag = nil } }
        }
    }

    private func icon(at index: Int, size: CGFloat, scale: CGFloat) -> some View {
        let app = apps[index]
        let size = app.bundleId.hasPrefix("website.") ? size * 0.86 : size
        return Image(nsImage: app.icon)
            .resizable().scaledToFit().frame(width: size, height: size)
            .cornerRadius(settings.circleRingIconCornerRadius * scale)
            .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
    }

    private func dragGesture(from index: Int, points: [CGPoint], iconSize: CGFloat) -> some Gesture {
        func movedPoint(_ translation: CGSize) -> CGPoint {
            CGPoint(x: points[index].x + translation.width, y: points[index].y + translation.height)
        }
        return DragGesture(minimumDistance: 5, coordinateSpace: .global)
            .updating($gestureActive) { _, active, _ in active = true }
            .onChanged { gesture in
                let point = movedPoint(gesture.translation)
                let target = nearest(to: point, in: points, excluding: index, limit: iconSize * 1.5)
                if drag == nil || (target != nil && drag?.target != target) {
                    HapticFeedbackManager.shared.playHapticFeedback(strength: .light)
                }
                drag = DragState(index: index, point: point, target: target)
            }
            .onEnded { gesture in
                defer { drag = nil }
                let point = movedPoint(gesture.translation)
                if let target = nearest(to: point, in: points, excluding: index, limit: iconSize * 2) {
                    onSwapSectors(index, target)
                    HapticFeedbackManager.shared.playHapticFeedback(strength: .medium)
                }
            }
    }

    private func nearest(to point: CGPoint, in points: [CGPoint], excluding index: Int, limit: CGFloat) -> Int? {
        var closest: Int?
        var best = limit * limit
        for candidate in points.indices where candidate != index {
            let x = points[candidate].x - point.x
            let y = points[candidate].y - point.y
            let distance = x * x + y * y
            if distance < best {
                best = distance
                closest = candidate
            }
        }
        return closest
    }

    private static func point(from center: CGPoint, angle: CGFloat, radius: CGFloat) -> CGPoint {
        CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }
}

struct CircleRingSliderRow: View {
    let title: String
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>
    let step: CGFloat
    var valueFormatter: ((CGFloat) -> String)?
    var onChange: (() -> Void)?
    
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text(valueFormatter?(value) ?? "\(Int(value))")
                    .foregroundColor(.secondary)
            }
            
            Slider(value: $value, in: range, step: step)
                .onChange(of: value) { _ in
                    onChange?()
                }
        }
    }
}

private struct PredefinedImage: Identifiable {
    let url: URL
    let name: String
    let thumbnail: NSImage

    var id: String { url.lastPathComponent }

    private static var supportDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Opti/circlepictures")
    }

    func matches(_ path: String) -> Bool {
        path == url.path || path == Self.supportDirectory.appendingPathComponent(id).path
    }

    func installedPath() -> String? {
        let target = Self.supportDirectory.appendingPathComponent(id)
        let files = FileManager.default
        if files.fileExists(atPath: target.path) { return target.path }
        do {
            try files.createDirectory(at: Self.supportDirectory, withIntermediateDirectories: true)
            try files.copyItem(at: url, to: target)
            return target.path
        } catch {
            optiDebugLog("[CircleRingSettingsView] 无法保存预定义图片: \(error)")
            return nil
        }
    }

    static func load() -> [Self] {
        let folders = [supportDirectory, Bundle.main.resourceURL].compactMap { $0 }
        let urls = folders.flatMap { folder in
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        }
        var seen = Set<String>()
        var result: [Self] = []
        for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard ["png", "jpg", "gif"].contains(url.pathExtension.lowercased()),
                  seen.insert(url.lastPathComponent).inserted,
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 120,
                    kCGImageSourceCreateThumbnailWithTransform: true
                  ] as CFDictionary) else { continue }
            let stem = url.deletingPathExtension().lastPathComponent
            let hashed = stem.count > 20 && stem.allSatisfy { $0.isHexDigit }
            let kind = url.pathExtension.lowercased() == "gif" ? "动态GIF" : "图片"
            let name = hashed ? "\(kind)_\(result.count + 1)" : stem
            result.append(Self(url: url, name: name, thumbnail: NSImage(cgImage: image, size: .zero)))
        }
        return result
    }
}
