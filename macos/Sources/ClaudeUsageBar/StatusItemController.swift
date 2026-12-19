import AppKit
import SwiftUI
import UsageCore

/// 두 서비스는 로고와 숫자로, Claude 단독은 기존 도넛 형식으로 표시한다.
@MainActor
final class StatusItemController: NSObject {
    private var language: Language { store.settings.language }
    private let store: UsageStore
    private let openSettings: () -> Void
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var compact = false
    private var layoutReady = false
    private var lastExpandTry = Date.distantPast
    private var observers: [NSObjectProtocol] = []

    init(store: UsageStore, openSettings: @escaping () -> Void) {
        self.store = store
        self.openSettings = openSettings
        super.init()

        let host = NSHostingController(rootView: PanelView(
            store: store,
            onOpenSettings: { [weak self] in self?.popover.performClose(nil); openSettings() },
            onOpenData: { NSWorkspace.shared.open(AppLog.dataDir) },
            onQuit: { NSApp.terminate(nil) }))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient

        if let b = item.button {
            b.target = self
            b.action = #selector(clicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        render()

        // 첫 표시부터 노치 뒤에 숨는 경우도 초기 레이아웃 완료 후 검사한다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.layoutReady = true
            self?.occlusionChanged()
        }
        let nc = NotificationCenter.default
        if let w = item.button?.window {
            observers.append(nc.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.occlusionChanged() }
            })
        }
        observers.append(nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tryExpand() }
        })
    }

    var effectiveStyle: MenubarStyle {
        let s = store.settings.menubarStyle
        return compact && s.rawValue >= MenubarStyle.threeDonuts.rawValue ? .donutActive : s
    }

    func resetLayout() {
        compact = false
        render()
    }

    func render() {
        guard let b = item.button else { return }
        let d = store.display
        let scale = b.window?.backingScaleFactor ?? 2
        if store.settings.services == .claude {
            let style = effectiveStyle
            b.image = Self.image(d, style: style, scale: scale)
            let title = Self.titleText(d, style: style)
            b.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
            b.attributedTitle = NSAttributedString(string: title.isEmpty ? "" : " " + title, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular),
                .baselineOffset: 0.5,
            ])
        } else {
            let summary = MenuSummary(claude: store.visibleServices != .codex ? d : nil,
                                      codex: store.visibleServices != .claude ? store.codex : nil, weeklyOnly: compact || store.settings.weeklyOnly)
            let renderer = ImageRenderer(content: summary.foregroundStyle(.black))
            renderer.scale = scale
            let image = renderer.nsImage
            image?.isTemplate = true
            b.title = ""
            b.imagePosition = .imageOnly
            b.image = image
        }
        var lines: [String] = []
        if store.visibleServices != .codex { lines.append("Claude  " + tooltip(d)) }
        if store.visibleServices != .claude { lines.append("Codex  " + tooltip(store.codex)) }
        b.toolTip = lines.joined(separator: "\n")
        b.setAccessibilityLabel(b.toolTip)

        if compact, Date().timeIntervalSince(lastExpandTry) > 600 { tryExpand() }
    }

    func showPanel() {
        guard let b = item.button, !popover.isShown else { return }
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        Task { await store.refresh(force: false) }
    }

    private func tooltip(_ d: DisplayState) -> String {
        var parts = d.rows.map { "\(language.name($0)) \(Format.percent($0.percent))%" }
        if parts.isEmpty { parts = [FooterText.make(d, now: Date(), language: language).0] }
        if !d.staleRowIDs.isEmpty { parts.append(language.text("최신 값 아님", "Out of date")) }
        if d.source == .desktopHistory { parts.append(language.text("데스크톱 앱 기록", "Desktop history")) }
        return parts.joined(separator: " · ")
    }

    // MARK: - 그리기 (스냅샷 모드도 같은 함수를 쓴다)

    static func titleText(_ d: DisplayState, style: MenubarStyle) -> String {
        guard let a = d.active else { return style == .donut || style == .threeDonuts ? "" : "–" }
        switch style {
        case .donut, .threeDonuts: return ""
        case .donutActive: return "\(Format.percent(a.percent))%"
        case .donutNumbers:
            return [d.fiveHour?.percent, d.weekly?.percent, d.models.first?.percent]
                .compactMap { $0 }.map(Format.percent).joined(separator: " · ")
        }
    }

    static func imageView(_ d: DisplayState, style: MenubarStyle) -> AnyView {
        func color(_ r: LimitRow?) -> Color { r.map { Palette.color(for: $0, stale: d.isStale($0)) } ?? Palette.stale }
        if style == .threeDonuts {
            let rows: [LimitRow?] = [d.fiveHour, d.weekly, d.models.first]
            return AnyView(HStack(spacing: 3) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    Donut(percent: r?.percent ?? 0, color: color(r), lineWidth: 3, trackOpacity: 0.38).frame(width: 14, height: 14)
                }
            })
        }
        return AnyView(Donut(percent: d.active?.percent ?? 0, color: color(d.active), lineWidth: 3.4, trackOpacity: 0.38).frame(width: 16, height: 16))
    }

    static func image(_ d: DisplayState, style: MenubarStyle, scale: CGFloat) -> NSImage? {
        let r = ImageRenderer(content: imageView(d, style: style))
        r.scale = scale
        let img = r.nsImage
        img?.isTemplate = false
        return img
    }

    // MARK: - 노치 대응

    private func occlusionChanged() {
        guard let w = item.button?.window else { return }
        guard layoutReady, !w.occlusionState.contains(.visible) else { return }
        let canShrink = store.settings.services == .claude
            ? store.settings.menubarStyle.rawValue >= MenubarStyle.threeDonuts.rawValue
            : !store.settings.weeklyOnly
        guard !compact, canShrink else { return }
        lastExpandTry = Date()
        compact = true
        AppLog.write("[menubar] status item hidden (notch?) → compact")
        render()
    }

    private func tryExpand() {
        guard compact else { return }
        lastExpandTry = Date()
        compact = false
        render()
        // 넓힌 뒤에도 가려지면 occlusionChanged가 다시 줄인다
    }

    // MARK: - 클릭

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle: language.text("지금 갱신", "Refresh now"), action: #selector(refreshNow), keyEquivalent: "r").target = self
            menu.addItem(withTitle: language.text("설정…", "Settings…"), action: #selector(settingsClicked), keyEquivalent: ",").target = self
            let languages = NSMenu()
            for option in Language.allCases {
                let item = languages.addItem(withTitle: option == .ko ? "한국어" : "English",
                                             action: #selector(selectLanguage(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = option.rawValue
                item.state = option == language ? .on : .off
            }
            menu.addItem(withTitle: "언어 / Language", action: nil, keyEquivalent: "").submenu = languages
            menu.addItem(withTitle: language.text("데이터 폴더 열기", "Open data folder"), action: #selector(openData), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: language.text("종료", "Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            item.menu = menu
            sender.performClick(nil)
            item.menu = nil
            return
        }
        if popover.isShown { popover.performClose(nil) } else { showPanel() }
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        if let code = sender.representedObject as? String, let choice = Language(rawValue: code) {
            store.settings.language = choice
        }
    }

    @objc private func refreshNow() { Task { await store.refresh(force: true) } }
    @objc private func settingsClicked() { openSettings() }
    @objc private func openData() { NSWorkspace.shared.open(AppLog.dataDir) }
}
