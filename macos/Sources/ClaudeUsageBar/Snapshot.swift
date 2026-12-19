import AppKit
import SwiftUI
import UsageCore

/// `ClaudeUsageBar --snapshot <폴더>`: 실제 데이터로 패널·설정·메뉴바 항목을 PNG로 그리고 끝낸다(검증·문서용).
@MainActor
enum Snapshot {
    static func run(to dir: URL) async {
        let store: UsageStore
        if let index = CommandLine.arguments.firstIndex(of: "--sample-language") {
            guard let code = CommandLine.arguments.dropFirst(index + 1).first,
                  let language = Language(rawValue: code) else { return }
            store = UsageStore.sample(language: language)
        } else {
            store = UsageStore.live(settings: AppSettings())
            await store.refresh(force: false)
        }
        let settings = store.settings
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for scheme in [ColorScheme.light, .dark] {
            let name = scheme == .light ? "light" : "dark"
            let bg = scheme == .light ? Color.white : Color(white: 0.16)
            saveViaWindow(PanelView(store: store).background(bg).environment(\.colorScheme, scheme),
                          appearance: scheme == .light ? .aqua : .darkAqua,
                          dir.appendingPathComponent("panel-\(name).png"))
            let items = VStack(alignment: .leading, spacing: 6) {
                if settings.services != .claude {
                    ForEach([false, true], id: \.self) { weekly in
                        HStack(spacing: 10) {
                            Text(weekly ? settings.language.text("주간", "Weekly") : settings.language.text("전체", "All")).font(.system(size: 11)).foregroundStyle(.secondary)
                            MenuSummary(claude: store.visibleServices != .codex ? store.display : nil,
                                        codex: store.visibleServices != .claude ? store.codex : nil, weeklyOnly: weekly)
                        }
                    }
                } else {
                    ForEach(MenubarStyle.allCases) { style in
                        HStack(spacing: 10) {
                            Text(style.label(settings.language)).font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                            HStack(spacing: 4) {
                                StatusItemController.imageView(store.display, style: style)
                                let t = StatusItemController.titleText(store.display, style: style)
                                if !t.isEmpty { Text(t).font(.system(size: 13).monospacedDigit()) }
                            }
                            .frame(height: 24)
                        }
                    }
                }
            }
            save(items.padding(10).background(bg).environment(\.colorScheme, scheme), dir.appendingPathComponent("menubar-\(name).png"))
        }
        for scheme in [NSAppearance.Name.aqua, .darkAqua] {
            saveViaWindow(SettingsView(settings: settings, onTestAlert: {}), appearance: scheme,
                          dir.appendingPathComponent("settings-\(scheme == .aqua ? "light" : "dark").png"))
        }
        print("snapshots → \(dir.path)")
    }

    /// AppKit이 그리는 컨트롤(Form 등)은 ImageRenderer로 안 그려져서, 화면 밖 창에 띄운 뒤 뜬다.
    private static func saveViaWindow(_ view: some View, appearance: NSAppearance.Name, _ url: URL) {
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: appearance)
        let size = host.fittingSize
        let w = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: size.width, height: size.height),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: appearance)
        w.backgroundColor = appearance == .aqua ? .windowBackgroundColor : NSColor(white: 0.16, alpha: 1)
        w.contentView = host
        w.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        w.orderOut(nil)
    }

    private static func save(_ view: some View, _ url: URL) {
        let r = ImageRenderer(content: view)
        r.scale = 2
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}
