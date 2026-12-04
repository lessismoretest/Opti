import SwiftUI

/**
 * 网站快捷键视图
 */
struct WebShortcutsView: View {
    private let keys = HotKeyManager.keys

    var body: some View {
        VStack(spacing: 16) {
            List {
                ForEach(keys, id: \.self) { key in
                    WebShortcutRow(key: key)
                }
            }
            .listStyle(InsetListStyle())
        }
        .padding()
    }
}

/**
 * 网站快捷键行视图
 */
struct WebShortcutRow: View {
    let key: String
    @StateObject private var websiteManager = WebsiteManager.shared
    private let hotKeyManager = HotKeyManager.shared
    @ObservedObject private var iconManager = WebIconManager.shared
    @State private var showingBindSheet = false

    private var website: Website? {
        websiteManager.index.byShortcut[key]
    }

    var body: some View {
        HStack {
            Text("Option + Command + \(key)")
                .frame(width: 180, alignment: .leading)
                .font(.system(.body, design: .monospaced))

            if let website = website {
                HStack {
                    if let icon = iconManager.icon(for: website) {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 20, height: 20)
                    } else {
                        Image(systemName: "globe")
                            .resizable()
                            .frame(width: 20, height: 20)
                    }
                    Text(website.displayName)
                }
                .frame(width: 240, alignment: .leading)

                Button("移除") {
                    websiteManager.bind(key, to: nil)
                    hotKeyManager.updateShortcuts()
                }
            } else {
                Button("输入网址绑定") {
                    showingBindSheet = true
                }
            }
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $showingBindSheet) {
            WebsiteBindingView(title: "绑定网站快捷键", detail: "按键：Option + Command + \(key)", action: "绑定") { url in
                websiteManager.bind(key, to: url)
                hotKeyManager.updateShortcuts()
            }
        }
        .task(id: website?.url) {
            if let website { iconManager.loadIcon(for: website) }
        }
    }
}

struct WebsiteBindingView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let detail: String
    let action: String
    var current: Website? = nil
    var onClear: (() -> Void)? = nil
    let onSave: (URL) -> Void

    @State private var urlText = ""
    @State private var invalidURL = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.headline)
            Text(detail).foregroundStyle(.secondary)
            TextField("输入网站网址（如 https://example.com）", text: $urlText)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)

            HStack {
                Button("取消") { dismiss() }.buttonStyle(.bordered)
                if current != nil, let onClear {
                    Button("清除") {
                        onClear()
                        dismiss()
                    }.buttonStyle(.bordered).foregroundStyle(.red)
                }
                Spacer()
                Button(action, action: save).buttonStyle(.borderedProminent)
                    .disabled(urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding().frame(width: 420)
        .onAppear { urlText = current?.url ?? "" }
        .alert("网址无效", isPresented: $invalidURL) {
            Button("确定", role: .cancel) {}
        } message: {
            Text("请输入有效的网址")
        }
    }

    private func save() {
        guard let url = Website.address(urlText) else { invalidURL = true; return }
        onSave(url)
        dismiss()
    }
}
