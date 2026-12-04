//
//  OptiApp.swift
//  Opti
//
//  Created by Less is more on 2025/1/15.
//

import SwiftUI
import AppKit

func optiDebugLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    print(message())
    #else
    if ProcessInfo.processInfo.environment["DEBUG"] == "1" {
        print(message())
    }
    #endif
}

@main
struct OptiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var settings = AppSettings.shared
    
    var body: some SwiftUI.Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(colorScheme)
        }
        .windowStyle(HiddenTitleBarWindowStyle())
    }
    
    private var colorScheme: ColorScheme? {
        switch settings.theme {
        case .light:
            return .light
        case .dark:
            return .dark
        case .system:
            return nil
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = HotKeyManager.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.activate(ignoringOtherApps: true)
        applyTheme()
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppSettings.shared.saveSettings()
    }

    func applyTheme() {
        switch AppSettings.shared.theme {
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .system: NSApp.appearance = nil
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows {
            for window in sender.windows where !(window is NSPanel) {
                window.makeKeyAndOrderFront(self)
            }
        }
        return true
    }
}
