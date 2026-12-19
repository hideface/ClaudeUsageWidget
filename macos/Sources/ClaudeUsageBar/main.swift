import AppKit
import UsageCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: UsageStore?
    private var status: StatusItemController?
    private var settingsWindow: SettingsWindowController?
    private let notifier = Notifier()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        let settings = AppSettings()
        let store = UsageStore.live(settings: settings)
        let notifier = self.notifier
        let settingsWindow = SettingsWindowController(settings: settings, onTestAlert: {
            Task { await notifier.post(AlertEvent(kind: .danger, title: settings.language.text("5시간 한도 95%", "5-hour limit at 95%"),
                                                  body: settings.language.text("알림 테스트예요 · 실제 한도가 이 정도면 이렇게 알려 드려요.", "This is a test of your AI usage alerts."))) }
        })
        let status = StatusItemController(store: store, openSettings: { settingsWindow.show() })

        store.onChange = { [weak status] in status?.render() }
        store.onAlerts = { events in
            Task { for e in events { await notifier.post(e) } }
        }
        observeStyle(settings, status)
        notifier.setup()
        notifier.onClick = { [weak status] in status?.showPanel() }

        self.store = store
        self.status = status
        self.settingsWindow = settingsWindow
        AppLog.write("[app] started")
        store.start()
    }

    /// 메뉴바 표시 형식이 바뀌면 바로 다시 그린다.
    private func observeStyle(_ settings: AppSettings, _ status: StatusItemController) {
        let services = settings.services
        withObservationTracking({
            _ = settings.menubarStyle
            _ = settings.services
            _ = settings.language
            _ = settings.weeklyOnly
        }, onChange: { [weak self, weak status] in
            Task { @MainActor in
                guard let status else { return }
                self?.observeStyle(settings, status)
                status.resetLayout()
                if services != settings.services { await self?.store?.refresh(force: false) }
            }
        })
    }
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--snapshot") {
    let dir = URL(fileURLWithPath: i + 1 < args.count ? args[i + 1] : "snapshots")
    Task { @MainActor in
        await Snapshot.run(to: dir)
        exit(0)
    }
    RunLoop.main.run()
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
