import AppKit
import Foundation
import IOKit.hidsystem
import Testing
@testable import Opti

@MainActor
struct OptiRegressionTests {
    @Test func legacySettingsLoadAndOnlyEditedKeysPersist() throws {
        let suite = "OptiTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(true, forKey: "SwitchToLastAppWithOptionClick")
        defaults.set(false, forKey: "UseBlurEffectForCircleRing")
        defaults.set(true, forKey: "useIconAppearAnimation")
        defaults.set(320, forKey: "CircleRingDiameter")
        defaults.set(420, forKey: "CircleRingInnerDiameter")
        defaults.set(2, forKey: "CircleRingSectorCount")
        defaults.set(Int.max, forKey: "CircleRingWebsiteSectorCount")
        defaults.set(Double.nan, forKey: "CircleRingLongPressThreshold")
        defaults.set(1, forKey: "UsageCount")
        defaults.set(Data([1, 2, 3]), forKey: "IconBorderColor")

        let settings = AppSettings(defaults: defaults)
        #expect(settings.lastAppSwitchTrigger == .option)
        #expect(settings.circleRingBackgroundEffect == .solid)
        #expect(settings.iconAppearAnimationType == .clockwise)
        #expect(settings.circleRingDiameter == 320)
        #expect(settings.circleRingInnerDiameter == 280)
        #expect(settings.circleRingSectorCount == 4)
        #expect(settings.circleRingWebsiteSectorCount == 12)
        #expect(settings.circleRingLongPressThreshold == 0)

        let keys = Set(defaults.persistentDomain(forName: suite)?.keys.map { $0 } ?? [])
        settings.useCircleRingStartupSound = true
        settings.circleRingStartupSoundType = .mystic
        settings.saveSettings()
        #expect(Set(defaults.persistentDomain(forName: suite)?.keys.map { $0 } ?? []) ==
                keys.union(["UseCircleRingStartupSound", "CircleRingStartupSoundType"]))
        #expect(defaults.data(forKey: "IconBorderColor") == Data([1, 2, 3]))

        settings.lastAppSwitchTrigger = .rightCommand
        settings.incrementUsageCount()
        settings.saveSettings()
        #expect(defaults.bool(forKey: "SwitchToLastAppWithOptionClick") == false)
        #expect(defaults.integer(forKey: "UsageCount") == 2)
        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.useCircleRingStartupSound)
        #expect(reloaded.circleRingStartupSoundType == .mystic)
        #expect(reloaded.lastAppSwitchTrigger == .rightCommand)
    }

    @Test func decodingKeepsValidRecordsWhenSomeAreDamaged() throws {
        let id = UUID()
        let data = Data("""
            [{"id":"\(id)","key":"A","bundleIdentifier":"one","appName":"One"},
             {"key":"B"},
             {"key":"C","bundleIdentifier":"two","appName":"Two"}]
            """.utf8)
        let shortcuts = try #require(decodeStoredList(AppShortcut.self, from: data))
        #expect(shortcuts.map(\.key) == ["A", "C"])
        #expect(shortcuts.first?.id == id)
        #expect(decodeStoredList(AppShortcut.self, from: try JSONEncoder().encode(shortcuts)) == shortcuts)
    }

    @Test func duplicateWebsiteDataPreservesRingIDsAndRebindingIsAtomic() throws {
        let suite = "OptiTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let one = UUID(), two = UUID()
        defaults.set(Data("""
            [{"id":"\(one)","url":"https://one.example","shortcutKey":"A"},
             {"id":"\(two)","url":"https://one.example","shortcutKey":"A"},
             {"id":"\(one)","url":"https://collision.example","shortcutKey":"B"},
             {"url":true}]
            """.utf8), forKey: "Websites")
        let manager = WebsiteManager(defaults: defaults)
        #expect(manager.websites.count == 3)
        let slots = CircleRingWebsiteSlot.resolve(configuredIDs: [one.uuidString, two.uuidString],
                                                  sectorCount: 4, index: manager.index)
        #expect(slots[0].website?.id == one)
        #expect(slots[1].website?.id == two)
        #expect(slots[0].url == slots[1].url)

        let newURL = try #require(URL(string: "https://other.example"))
        manager.bind("A", to: newURL)
        #expect(manager.websites.filter { $0.shortcutKey == "A" }.count == 1)
        #expect(manager.index.address(forShortcut: "A") == newURL)
        manager.bind("A", to: nil)
        #expect(manager.index.address(forShortcut: "A") == nil)
        #expect(WebsiteManager(defaults: defaults).websites == manager.websites)
    }

    @Test func websiteAddressesHandlePortsAndRestrictProtocols() {
        #expect(Website.address(" example.com:8443/route ")?.absoluteString == "https://example.com:8443/route")
        #expect(Website.address("localhost:5173")?.port == 5173)
        #expect(Website.address("[::1]:8080/a")?.port == 8080)
        #expect(Website.address("ftp://example.com/resource")?.scheme == "ftp")
        #expect(Website.address("example.com?q=https://another.example")?.host == "example.com")
        #expect(Website.address("example.com:65536") == nil)
        #expect(Website.address("example.com:999999999999999999999") == nil)
        #expect(Website.address("file:///tmp/name") == nil)
        #expect(Website.address("example-app://account/path") == nil)
        #expect(Website.address("https://") == nil)
    }

    @Test func releasingOneOfTwoPhysicalModifiersDoesNotReleaseTheOther() {
        var modifiers = ModifierKeys()
        func flags(_ flags: NSEvent.ModifierFlags, _ sides: Int32...) -> NSEvent.ModifierFlags {
            NSEvent.ModifierFlags(rawValue: sides.reduce(flags.rawValue) { $0 | UInt($1) })
        }
        modifiers.update(flags: flags(.option, NX_DEVICELALTKEYMASK), keyCode: 58)
        #expect(modifiers.optionIsDown(.both))
        #expect(!modifiers.optionIsDown(.rightOnly))
        modifiers.update(flags: flags(.option, NX_DEVICELALTKEYMASK, NX_DEVICERALTKEYMASK), keyCode: 61)
        modifiers.update(flags: flags(.option, NX_DEVICERALTKEYMASK), keyCode: 58)
        #expect(modifiers.optionIsDown(.both))
        #expect(!modifiers.optionIsDown(.leftOnly))
        #expect(modifiers.optionIsDown(.rightOnly))

        modifiers.update(flags: flags(.command, NX_DEVICELCMDKEYMASK, NX_DEVICERCMDKEYMASK), keyCode: 54)
        #expect(modifiers.rightCommand)
        #expect(!modifiers.optionIsDown(.both))
        modifiers.update(flags: flags(.command, NX_DEVICELCMDKEYMASK), keyCode: 54)
        #expect(!modifiers.rightCommand)
    }

    @Test func chordsAndDoubleTapsSuppressSingleTapSwitching() {
        var tap = ModifierTap()
        func update(_ pressed: Bool, _ time: TimeInterval) -> Bool { tap.update(pressed: pressed, time: time) }
        #expect(!update(true, 1))
        #expect(update(false, 1.1))
        #expect(!update(true, 1.2))
        #expect(!update(false, 1.3))
        #expect(!update(true, 2))
        tap.cancel()
        #expect(!update(false, 2.1))
        #expect(!update(true, 3))
        #expect(!update(false, 3.31))
    }

    @Test func ringGeometryRejectsNonFiniteAndInvertedInput() {
        for radius: CGFloat in [.nan, .infinity, 20, 30] {
            #expect(CircleRingSelection.index(at: CGPoint(x: 60, y: 0), center: .zero,
                                             innerRadius: 30, outerRadius: radius, sectorCount: 4) == nil)
        }
    }
}
