import AppKit
import Foundation

struct Website: Identifiable, Codable, Equatable {
    let id: UUID
    var url: String
    var shortcutKey: String?
    var isEnabled = true

    init(id: UUID = UUID(), url: String, shortcutKey: String? = nil, isEnabled: Bool = true) {
        self.id = id
        self.url = url
        self.shortcutKey = shortcutKey
        self.isEnabled = isEnabled
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        url = try fields.decode(String.self, forKey: .url)
        shortcutKey = try fields.decodeIfPresent(String.self, forKey: .shortcutKey)
        isEnabled = (try? fields.decode(Bool.self, forKey: .isEnabled)) ?? true
    }

    var address: URL? { Self.address(url, assumeHTTPS: false) }
    var displayName: String { URL(string: url)?.host ?? url }

    static func address(_ raw: String, assumeHTTPS: Bool = true) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }

        let needsScheme = assumeHTTPS && text.range(of: "^[A-Za-z][A-Za-z0-9+.-]*://", options: .regularExpression) == nil
        let candidate = needsScheme ? "https://\(text)" : text
        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(), ["https", "http", "ftp"].contains(scheme),
              let host = url.host, !host.isEmpty, !host.contains(where: \.isWhitespace) else { return nil }
        if let port = url.port {
            guard (1...65535).contains(port) else { return nil }
        } else if URLComponents(url: url, resolvingAgainstBaseURL: false)?.rangeOfPort != nil {
            return nil
        }
        return url
    }
}

// 只在网站库变更时建索引。设置列表、全局快捷键与圆环共用索引。
struct WebsiteIndex {
    private(set) var byID: [UUID: Website] = [:]
    private(set) var byURL: [String: Website] = [:]
    private(set) var byShortcut: [String: Website] = [:]
    private(set) var addresses: [String: URL] = [:]

    init(_ websites: [Website]) {
        for website in websites {
            if byID[website.id] == nil { byID[website.id] = website }
            if byURL[website.url] == nil {
                byURL[website.url] = website
                addresses[website.url] = website.address
            }
            if let key = website.shortcutKey {
                if let existing = byShortcut[key],
                   website.displayName.localizedCaseInsensitiveCompare(existing.displayName) != .orderedAscending {
                    continue
                }
                byShortcut[key] = website
            }
        }
    }

    func address(for id: UUID) -> URL? { byID[id].flatMap { addresses[$0.url] } }
    func address(forShortcut key: String) -> URL? { byShortcut[key].flatMap { addresses[$0.url] } }
}

struct CircleRingWebsiteSlot: Equatable {
    let index: Int
    let website: Website?
    let url: URL?

    func displayInfo(icon: NSImage? = nil) -> AppInfo {
        if let website {
            return AppInfo(bundleId: "website.\(website.id.uuidString)", name: url?.host ?? website.url, icon: icon ?? AppInfo.globe, url: url)
        }
        return AppInfo(bundleId: "empty.website.\(index)", name: "未配置", icon: AppInfo.globe, url: nil)
    }

    static func resolve(configuredIDs: [String], sectorCount: Int, index: WebsiteIndex) -> [Self] {
        guard sectorCount > 0 else { return [] }
        return (0..<sectorCount).map { position in
            guard position < configuredIDs.count,
                  let id = UUID(uuidString: configuredIDs[position]),
                  let website = index.byID[id], let url = index.addresses[website.url] else {
                return Self(index: position, website: nil, url: nil)
            }
            return Self(index: position, website: website, url: url)
        }
    }
}

extension NSImage {
    func pngData() -> Data? {
        guard let tiff = tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }
}

final class WebsiteManager: ObservableObject {
    static let shared = WebsiteManager()
    private static let key = "Websites"

    @Published private(set) var websites: [Website]
    private(set) var index: WebsiteIndex
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let data = defaults.data(forKey: Self.key)
        let loaded = decodeStoredList(Website.self, from: data) ?? []
        websites = loaded
        index = WebsiteIndex(loaded)
    }

    func website(for url: URL) -> Website {
        if let existing = index.byURL[url.absoluteString] { return existing }
        let website = Website(url: url.absoluteString)
        save(websites + [website])
        return website
    }

    func bind(_ key: String, to url: URL?) {
        let existing = url.flatMap { index.byURL[$0.absoluteString] }
        var rebound = false
        var updated = websites.map { website in
            var website = website
            if website.shortcutKey == key { website.shortcutKey = nil }
            if !rebound, website.id == existing?.id, website.url == existing?.url {
                website.shortcutKey = key
                rebound = true
            }
            return website
        }
        if let url, existing == nil {
            updated.append(Website(url: url.absoluteString, shortcutKey: key))
        }
        save(updated)
    }

    private func save(_ updated: [Website]) {
        guard updated != websites, let data = try? JSONEncoder().encode(updated) else { return }
        index = WebsiteIndex(updated)
        websites = updated
        defaults.set(data, forKey: Self.key)
    }
}
