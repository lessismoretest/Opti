import Foundation
import SwiftUI
import AppKit
import Combine

// 鼠标使用屏幕坐标；从正上方开始，按顺时针顺序划分扇区。
struct CircleRingSelection {
    static func index(
        at location: CGPoint,
        center: CGPoint,
        innerRadius: CGFloat,
        outerRadius: CGFloat,
        sectorCount: Int,
        isNearScreenEdge: Bool = false
    ) -> Int? {
        guard (1...12).contains(sectorCount), innerRadius.isFinite, outerRadius.isFinite,
              innerRadius >= 0, outerRadius > innerRadius else { return nil }

        let dx = location.x - center.x
        let dy = center.y - location.y
        let distanceSquared = dx * dx + dy * dy
        let minimumRadius = isNearScreenEdge ? innerRadius * 0.9 : innerRadius
        let maximumRadius = isNearScreenEdge ? outerRadius * 1.1 : outerRadius
        guard distanceSquared >= minimumRadius * minimumRadius,
              distanceSquared <= maximumRadius * maximumRadius else {
            return nil
        }

        let angle = (atan2(dy, dx) + .pi / 2 + 2 * .pi)
            .truncatingRemainder(dividingBy: 2 * .pi)
        return min(sectorCount - 1, Int(angle / (2 * .pi / CGFloat(sectorCount))))
    }
}

final class CircleRingController: ObservableObject {
    enum ContentMode {
        case apps
        case websites
    }

    static let shared = CircleRingController()
    let settings = AppSettings.shared
    private var window: NSPanel?
    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?
    private var settingsObserver: AnyCancellable?
    private var settingsUpdateQueued = false
    private var appliedLongPressThreshold: TimeInterval = 0
    private var pendingHold: DispatchWorkItem?
    private var optionHeld = false
    private var contentMode: ContentMode = .apps
    private var screenFrames: [(frame: CGRect, visible: CGRect)] = []
    private var center = CGPoint.zero

    @Published private(set) var isVisible = false
    @Published private(set) var presentationID = 0
    @Published private(set) var selectedAppIndex: Int?
    @Published private(set) var activeSessionContentMode: ContentMode = .apps

    private init() {
        appliedLongPressThreshold = settings.circleRingLongPressThreshold
        settingsObserver = settings.objectWillChange.sink { [weak self] _ in
            self?.scheduleSettingsUpdate()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    deinit {
        stopMouseMonitoring()
        pendingHold?.cancel()
    }

    // 应用和网站圆环共用同一个修饰键状态，只有最后一个有效 Option 松开时才提交。
    @discardableResult
    func updateModifiers(option: Bool, command: Bool, optionEvent: Bool) -> Bool {
        let wasHeld = optionHeld
        optionHeld = option
        guard settings.enableCircleRingMode else { return false }

        if option {
            contentMode = command ? .websites : .apps
            if isVisible, activeSessionContentMode != contentMode {
                activeSessionContentMode = contentMode
                selectedAppIndex = nil
                updateSelection()
            }
            if !wasHeld, optionEvent {
                let hold = DispatchWorkItem { [weak self] in
                    guard let self, self.optionHeld else { return }
                    self.pendingHold = nil
                    self.showCircleRing()
                }
                pendingHold = hold
                DispatchQueue.main.asyncAfter(deadline: .now() + settings.circleRingLongPressThreshold, execute: hold)
            }
            return false
        }

        guard wasHeld else { return false }
        pendingHold?.cancel()
        pendingHold = nil
        guard isVisible else { return false }
        guard optionEvent else {
            hideCircleRing()
            return false
        }
        return commitSelection()
    }

    func cancelGesture() {
        pendingHold?.cancel()
        pendingHold = nil
        hideCircleRing()
    }

    private func commitSelection() -> Bool {
        updateSelection()
        let index = selectedAppIndex
        let mode = activeSessionContentMode
        hideCircleRing()
        guard let index else { return false }

        if mode == .websites {
            let ids = settings.circleRingWebsites
            guard ids.indices.contains(index), let id = UUID(uuidString: ids[index]),
                  let url = WebsiteManager.shared.index.address(for: id) else { return false }
            if NSWorkspace.shared.open(url) { settings.incrementUsageCount() }
            return true
        }

        let ids = settings.circleRingApps
        let bundleID = ids.indices.contains(index) ? ids[index] : ""
        guard !bundleID.isEmpty, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            DispatchQueue.main.async { self.showUnavailableApplicationAlert(bundleIdentifier: bundleID.isEmpty ? nil : bundleID) }
            return true
        }

        if settings.clickCircleAppToToggle,
           NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID,
           HotKeyManager.shared.switchToLastApp() {
            return true
        }

        HotKeyManager.shared.openApplication(at: url)
        settings.incrementUsageCount()
        return true
    }

    private func showUnavailableApplicationAlert(bundleIdentifier: String?) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.addButton(withTitle: "知道了")
        if let bundleIdentifier {
            alert.messageText = "应用已失效"
            alert.informativeText = "无法找到 \(bundleIdentifier)。这个应用可能已被移动或卸载；圆环中的位置和配置不会被自动更改。"
        } else {
            alert.messageText = "这个位置没有配置应用"
            alert.informativeText = "请在 Opti 设置的“应用圆环设置”中为这个位置选择应用。"
        }
        alert.runModal()
    }

    private func showCircleRing() {
        guard settings.enableCircleRingMode, !isVisible else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        if settings.circleRingSafeZoneMargin > 0, let screen,
           Self.edgeDistance(from: mouse, in: screen.frame) < settings.circleRingSafeZoneMargin {
            return
        }

        if window == nil { window = makeWindow() }
        guard let window else { return }
        screenFrames = NSScreen.screens.map { ($0.frame, $0.visibleFrame) }
        positionWindow(around: mouse, in: screen?.visibleFrame)
        settings.incrementUsageCount()
        activeSessionContentMode = contentMode
        isVisible = true
        presentationID &+= 1
        window.orderFrontRegardless()
        startMouseMonitoring()
        updateSelection()
    }

    private func hideCircleRing() {
        guard isVisible else { return }
        stopMouseMonitoring()
        isVisible = false
        selectedAppIndex = nil
        presentationID &+= 1
        window?.orderOut(nil)
        contentMode = .apps
        activeSessionContentMode = .apps
    }

    private func makeWindow() -> NSPanel {
        let size = settings.circleRingDiameter + 2 * CircleRingView.outerPadding
        let window = NSPanel(contentRect: CGRect(x: 0, y: 0, width: size, height: size),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .popUpMenu + 2
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.animationBehavior = settings.useCircleRingAnimation ? .none : .utilityWindow
        window.contentView = NSHostingView(rootView: CircleRingView())
        return window
    }

    private func startMouseMonitoring() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseDown]
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handleMouse(event)
            return event
        }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] in
            self?.handleMouse($0)
        }
    }

    private func handleMouse(_ event: NSEvent) {
        if event.type == .leftMouseDown { cancelGesture() } else { updateSelection() }
    }

    private func stopMouseMonitoring() {
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        localMouseMonitor = nil
        globalMouseMonitor = nil
    }

    private func updateSelection() {
        guard isVisible else { return }
        let mouse = NSEvent.mouseLocation
        let radius = settings.circleRingDiameter / 2
        let visibleFrame = screenFrames.first { $0.frame.contains(mouse) }?.visible
        let nearEdge = visibleFrame.map { Self.edgeDistance(from: mouse, in: $0) < radius * 0.3 } ?? false
        let count = activeSessionContentMode == .apps ? settings.circleRingSectorCount : settings.circleRingWebsiteSectorCount
        let index = CircleRingSelection.index(at: mouse, center: center, innerRadius: settings.circleRingInnerDiameter / 2,
                                             outerRadius: radius, sectorCount: count, isNearScreenEdge: nearEdge)
        if selectedAppIndex != index { selectedAppIndex = index }
    }

    private static func edgeDistance(from point: CGPoint, in rect: CGRect) -> CGFloat {
        min(point.x - rect.minX, rect.maxX - point.x, point.y - rect.minY, rect.maxY - point.y)
    }

    private func positionWindow(around point: CGPoint, in frame: CGRect?) {
        guard let window else { return }
        let size = window.frame.size
        func origin(_ center: CGFloat, _ length: CGFloat, _ minEdge: CGFloat, _ maxEdge: CGFloat) -> CGFloat {
            if length > maxEdge - minEdge { return (minEdge + maxEdge - length) / 2 }
            return min(max(center - length / 2, minEdge), maxEdge - length)
        }
        let x = frame.map { origin(point.x, size.width, $0.minX, $0.maxX) } ?? (point.x - size.width / 2)
        let y = frame.map { origin(point.y, size.height, $0.minY, $0.maxY) } ?? (point.y - size.height / 2)
        center = CGPoint(x: x + size.width / 2, y: y + size.height / 2)
        window.setFrameOrigin(CGPoint(x: x, y: y))
    }

    @objc private func screenChanged() {
        screenFrames = NSScreen.screens.map { ($0.frame, $0.visibleFrame) }
        if isVisible {
            let frame = screenFrames.first { $0.frame.contains(center) }?.visible ?? NSScreen.main?.visibleFrame
            positionWindow(around: center, in: frame)
            updateSelection()
        }
    }

    // @Published 通知早于赋值，在下一轮读取设置。
    private func scheduleSettingsUpdate() {
        guard !settingsUpdateQueued else { return }
        settingsUpdateQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.settingsUpdateQueued = false
            self.applySettings()
        }
    }

    private func applySettings() {
        let threshold = settings.circleRingLongPressThreshold
        if !settings.enableCircleRingMode || appliedLongPressThreshold != threshold {
            cancelGesture()
            appliedLongPressThreshold = threshold
        }
        if let window {
            let size = settings.circleRingDiameter + 2 * CircleRingView.outerPadding
            if window.frame.size != CGSize(width: size, height: size) {
                window.setContentSize(CGSize(width: size, height: size))
                if isVisible { screenChanged() }
            }
            window.animationBehavior = settings.useCircleRingAnimation ? .none : .utilityWindow
        }
        updateSelection()
    }
}
