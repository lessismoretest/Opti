import AppKit
import Carbon
import Combine
import IOKit.hidsystem

struct ModifierKeys {
    var leftOption = false
    var rightOption = false
    var rightCommand = false

    mutating func update(flags: NSEvent.ModifierFlags, keyCode: UInt16) {
        let bits = flags.rawValue
        let left = bits & UInt(NX_DEVICELALTKEYMASK) != 0
        let right = bits & UInt(NX_DEVICERALTKEYMASK) != 0
        if !flags.contains(.option) || left || right {
            leftOption = flags.contains(.option) && left
            rightOption = flags.contains(.option) && right
        } else {
            // 模拟事件可能只有设备无关的总标记。用触发该事件的物理键补齐状态。
            if keyCode == 58 { leftOption.toggle() }
            if keyCode == 61 { rightOption.toggle() }
        }

        let rightCommandFlag = bits & UInt(NX_DEVICERCMDKEYMASK) != 0
        let leftCommandFlag = bits & UInt(NX_DEVICELCMDKEYMASK) != 0
        if !flags.contains(.command) || rightCommandFlag || leftCommandFlag {
            rightCommand = flags.contains(.command) && rightCommandFlag
        } else if keyCode == 54 {
            rightCommand.toggle()
        }
    }

    func optionIsDown(_ mode: OptionKeyActivationMode) -> Bool {
        switch mode {
        case .leftOnly: return leftOption
        case .rightOnly: return rightOption
        case .both: return leftOption || rightOption
        }
    }
}

struct ModifierTap {
    private var isDown = false
    private var pressTime: TimeInterval?
    private var lastRelease: TimeInterval?
    private var canTap = false

    mutating func update(pressed: Bool, time: TimeInterval) -> Bool {
        guard pressed != isDown else { return false }
        isDown = pressed
        if pressed {
            canTap = lastRelease.map { time - $0 >= 0.5 } ?? true
            pressTime = time
            return false
        }

        defer { pressTime = nil }
        guard let pressTime else { return false }
        lastRelease = time
        return canTap && time >= pressTime && time - pressTime < 0.3
    }

    mutating func cancel() {
        canTap = false
        pressTime = nil
        lastRelease = nil
    }
}

final class HotKeyManager {
    static let shared = HotKeyManager()
    static let keys = (1...9).map(String.init) + (65...90).compactMap(UnicodeScalar.init).map(String.init)

    // 这些是物理键码，顺序与 keys 对应。
    private static let codes: [UInt32] = [
        0x12, 0x13, 0x14, 0x15, 0x17, 0x16, 0x1A, 0x1C, 0x19,
        0x00, 0x0B, 0x08, 0x02, 0x0E, 0x03, 0x05, 0x04, 0x22,
        0x26, 0x28, 0x25, 0x2E, 0x2D, 0x1F, 0x23, 0x0C, 0x0F,
        0x01, 0x11, 0x20, 0x09, 0x0D, 0x07, 0x10, 0x06
    ]

    private static let signature: OSType = 0x4f707469 // Opti
    private let settings = AppSettings.shared
    private let websiteManager = WebsiteManager.shared
    private var eventHandler: EventHandlerRef?
    private var registered: [Int: EventHotKeyRef] = [:]
    private var shortcuts: [String: AppShortcut] = [:]
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var settingsObservers: Set<AnyCancellable> = []
    private var modifierKeys = ModifierKeys()
    private var tap = ModifierTap()
    private var pendingTap: DispatchWorkItem?
    private var currentApp: NSRunningApplication?
    private var lastActiveApp: NSRunningApplication?

    private init() {
        setupEventHandler()
        updateShortcuts()

        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handleInput(event)
            return event
        }) { monitors.append(local) }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] in
            self?.handleInput($0)
        }) { monitors.append(global) }

        let workspace = NSWorkspace.shared
        currentApp = workspace.frontmostApplication
        observers.append(workspace.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] event in
            guard let self, let app = event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app != self.currentApp else { return }
            if !self.modifierKeys.optionIsDown(.both) && !self.modifierKeys.rightCommand {
                self.lastActiveApp = self.currentApp
            }
            self.currentApp = app
        })
        for notification in [NSWorkspace.didWakeNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            observers.append(workspace.notificationCenter.addObserver(
                forName: notification, object: nil, queue: .main
            ) { [weak self] _ in self?.cancelGestures() })
        }

        settings.$lastAppSwitchTrigger.removeDuplicates().dropFirst().sink { [weak self] _ in
            self?.cancelGestures()
        }.store(in: &settingsObservers)
        settings.$optionKeyActivationMode.removeDuplicates().dropFirst().sink { [weak self] _ in
            self?.cancelGestures()
        }.store(in: &settingsObservers)
    }

    deinit {
        registered.values.forEach { UnregisterEventHotKey($0) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
        monitors.forEach(NSEvent.removeMonitor)
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    }

    private func handleInput(_ event: NSEvent) {
        let flags = event.modifierFlags
        if event.type == .keyDown {
            if !flags.intersection([.option, .command]).isEmpty { cancelGestures() }
            return
        }

        modifierKeys.update(flags: flags, keyCode: event.keyCode)
        let option = modifierKeys.optionIsDown(settings.optionKeyActivationMode)
        let command = flags.contains(.command)
        let optionEvent = event.keyCode == 58 || event.keyCode == 61
        let committed = CircleRingController.shared.updateModifiers(option: option, command: command, optionEvent: optionEvent)
        let trigger = settings.lastAppSwitchTrigger
        let pressed = trigger == .option ? option : trigger == .rightCommand && modifierKeys.rightCommand

        if pressed {
            pendingTap?.cancel()
            pendingTap = nil
        }
        let shouldSwitch = tap.update(pressed: pressed, time: event.timestamp)
        let isChord = (trigger == .option && command) || (trigger == .rightCommand && flags.contains(.option))
            || !flags.intersection([.control, .shift]).isEmpty
        if committed || isChord { cancelTap() }
        let triggerEvent = trigger == .option ? optionEvent : event.keyCode == 54
        guard shouldSwitch, triggerEvent, !committed, !isChord, trigger != .disabled else { return }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingTap = nil
            self.switchToLastApp()
        }
        pendingTap = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func cancelTap() {
        pendingTap?.cancel()
        pendingTap = nil
        tap.cancel()
    }

    private func cancelGestures() {
        cancelTap()
        CircleRingController.shared.cancelGesture()
    }

    private func setupEventHandler() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyPressed))
        let status = InstallEventHandler(GetEventMonitorTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var hotKey = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            guard result == noErr, hotKey.signature == HotKeyManager.signature else {
                return OSStatus(eventNotHandledErr)
            }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(context).takeUnretainedValue()
            manager.handleHotKey(Int(hotKey.id))
            return OSStatus(noErr)
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        if status != noErr { optiDebugLog("[HotKeyManager] 安装 Carbon 监听失败: \(status)") }
    }

    func updateShortcuts() {
        shortcuts = Dictionary(settings.shortcuts.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        guard eventHandler != nil else { return }
        let count = Self.keys.count
        var desired: [Int: UInt32] = [:]
        for (index, key) in Self.keys.enumerated() {
            if shortcuts[key] != nil { desired[index] = Self.codes[index] }
            if websiteManager.index.address(forShortcut: key) != nil { desired[index + count] = Self.codes[index] }
        }

        for id in registered.keys.filter({ desired[$0] == nil }) {
            if let ref = registered.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
        }

        for (id, code) in desired where registered[id] == nil {
            let modifiers = UInt32(id < count ? optionKey : optionKey | cmdKey)
            let hotKey = EventHotKeyID(signature: Self.signature, id: UInt32(id))
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(code, modifiers, hotKey, GetEventMonitorTarget(), 0, &ref)
            if status == noErr, let ref {
                registered[id] = ref
            } else {
                optiDebugLog("[HotKeyManager] 快捷键注册失败: \(id), \(status)")
            }
        }
    }

    private func handleHotKey(_ id: Int) {
        let count = Self.keys.count
        guard (0..<(2 * count)).contains(id), registered[id] != nil else { return }
        cancelGestures()

        // Carbon 在修饰键监听回调前也可能收到热键。使用已注册的实际热键判定功能。
        let key = Self.keys[id % count]
        if id >= count {
            if let url = websiteManager.index.address(forShortcut: key), NSWorkspace.shared.open(url) {
                settings.incrementUsageCount()
            }
        } else if let shortcut = shortcuts[key] {
            let bundleID = shortcut.bundleIdentifier
            let frontmost = NSWorkspace.shared.frontmostApplication
            if let frontmost, frontmost.bundleIdentifier == bundleID {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
                   Self.shouldReopenWindowlessApp(at: url), !Self.hasVisibleWindow(for: frontmost) {
                    openApplication(at: url)
                    settings.incrementUsageCount()
                } else {
                    switchToLastApp()
                }
            } else {
                lastActiveApp = frontmost
                if switchToApp(bundleIdentifier: bundleID) { settings.incrementUsageCount() }
            }
        }
    }

    @discardableResult
    func switchToApp(bundleIdentifier: String) -> Bool {
        guard !bundleIdentifier.isEmpty, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else { return false }
        openApplication(at: url)
        return true
    }

    func openApplication(at url: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            if let error { optiDebugLog("[HotKeyManager] 打开应用失败: \(error)") }
        }
    }

    private static func hasVisibleWindow(for app: NSRunningApplication) -> Bool {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        return windows.contains {
            ($0[kCGWindowOwnerPID as String] as? Int) == Int(app.processIdentifier) && ($0[kCGWindowLayer as String] as? Int) == 0
        }
    }

    private static func shouldReopenWindowlessApp(at url: URL) -> Bool {
        guard let bundle = Bundle(url: url) else { return false }
        return bundle.object(forInfoDictionaryKey: "LSUIElement") as? Bool != true &&
            bundle.object(forInfoDictionaryKey: "LSBackgroundOnly") as? Bool != true
    }

    @discardableResult
    func switchToLastApp() -> Bool {
        guard let frontmost = NSWorkspace.shared.frontmostApplication,
              let lastActiveApp, !lastActiveApp.isTerminated,
              let bundleID = lastActiveApp.bundleIdentifier, bundleID != frontmost.bundleIdentifier,
              switchToApp(bundleIdentifier: bundleID) else { return false }
        self.lastActiveApp = frontmost
        settings.incrementUsageCount()
        return true
    }
}
