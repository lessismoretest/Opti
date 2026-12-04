import Foundation
import AppKit

struct CircleRingAppSlot: Equatable {
    enum State: Equatable {
        case available(URL)
        case unavailable
        case unconfigured
    }

    let index: Int
    let bundleId: String
    let state: State

    var url: URL? {
        if case .available(let url) = state {
            return url
        }
        return nil
    }

    static func resolve(
        configuredBundleIdentifiers: [String],
        sectorCount: Int,
        applicationURL: (String) -> URL?
    ) -> [CircleRingAppSlot] {
        (0..<max(0, sectorCount)).map { index in
            let id = configuredBundleIdentifiers.indices.contains(index) ? configuredBundleIdentifiers[index] : ""
            let state: State = id.isEmpty ? .unconfigured : applicationURL(id).map(State.available) ?? .unavailable
            return Self(index: index, bundleId: id, state: state)
        }
    }
}

struct AppInfo {
    let bundleId: String
    let name: String
    let icon: NSImage
    let url: URL?

    private static let unavailable = NSImage(systemSymbolName: "exclamationmark.app.fill", accessibilityDescription: "应用已失效") ?? NSImage()
    private static let unconfigured = NSImage(systemSymbolName: "plus.app", accessibilityDescription: "未配置应用") ?? NSImage()
    static let globe = NSImage(systemSymbolName: "globe", accessibilityDescription: "网站") ?? NSImage()

    @MainActor
    static func ringApps(bundleIDs: [String], count: Int) -> [AppInfo] {
        let cache = ApplicationInfoCache.shared
        cache.retain(bundleIDs: bundleIDs)
        let slots = CircleRingAppSlot.resolve(configuredBundleIdentifiers: bundleIDs, sectorCount: count) {
            cache.info(for: $0)?.url
        }
        return slots.map { slot in
            if slot.bundleId.isEmpty {
                return AppInfo(bundleId: "empty.\(slot.index)", name: "未配置", icon: unconfigured, url: nil)
            }
            if slot.url != nil, let app = cache.info(for: slot.bundleId) { return app }
            return AppInfo(bundleId: slot.bundleId, name: "应用已失效", icon: unavailable, url: nil)
        }
    }

}
