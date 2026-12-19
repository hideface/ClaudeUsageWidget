import Foundation
import Observation
import UsageCore

@MainActor
@Observable
final class UsageStore {
    private(set) var display = DisplayState()
    private(set) var codex = DisplayState()
    private let codexEngine = CodexEngine(url: AppLog.dataDir.appendingPathComponent("codex-state.json"))
    private(set) var tokens = TokenTally()
    private(set) var isRefreshing = false
    var onChange: (() -> Void)?
    var onAlerts: (([AlertEvent]) -> Void)?

    var visibleServices: Services {
        settings.services.resolved(claude: display, codex: codex)
    }

    let settings: AppSettings
    private let engine: UsageEngine
    private var alertState: AlertState
    private var codexAlerts: AlertState
    private let alertURL: URL?
    private var loop: Task<Void, Never>?

    init(engine: UsageEngine, settings: AppSettings, alertURL: URL?) {
        self.engine = engine
        self.settings = settings
        self.alertURL = alertURL
        alertState = Self.loadAlerts(alertURL)
        codexAlerts = Self.loadAlerts(alertURL?.deletingLastPathComponent().appendingPathComponent("codex-alerts.json"))
    }

    private static func loadAlerts(_ url: URL?) -> AlertState {
        url.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(AlertState.self, from: $0) } ?? AlertState()
    }

    static func live(settings: AppSettings) -> UsageStore {
        let env = ProcessInfo.processInfo.environment
        let configDir = env["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        let engine = UsageEngine(
            credentials: ChainCredentialProvider.standard(configDir: configDir),
            api: UsageAPIClient(),
            desktop: DesktopHistoryReader(),
            projectsRoot: configDir.appendingPathComponent("projects"),
            stateURL: AppLog.dataDir.appendingPathComponent("state.json"),
            log: { AppLog.write($0) })
        return UsageStore(engine: engine, settings: settings, alertURL: AppLog.dataDir.appendingPathComponent("alerts.json"))
    }

    /// 10초마다: 로컬 토큰 집계 + (주기가 됐으면) API.
    func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh(force: false)
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    func refresh(force: Bool) async {
        if force { isRefreshing = true }
        async let claudeUpdate: Void = updateClaude(force: force)
        if settings.services != .claude {
            codex = await codexEngine.tick(force: force, interval: settings.interval)
            if settings.services != .claude && codex.status == .ok { evaluateAlerts(forCodex: true) }
            onChange?()
        }
        await claudeUpdate
        isRefreshing = false
    }

    private func updateClaude(force: Bool) async {
        guard settings.services != .codex else { return }
        let out = await engine.tick(force: force, interval: settings.interval)
        guard settings.services != .codex else { return }
        display = out.display
        tokens = out.tokens
        evaluateAlerts(forCodex: false)
        onChange?()
    }

    private func evaluateAlerts(forCodex: Bool) {
        let before = forCodex ? codexAlerts : alertState
        var state = before
        let events = state.evaluate(forCodex ? codex : display, now: Date(),
                                    settings: settings.alerts, language: settings.language)
        if state != before {
            if forCodex { codexAlerts = state } else { alertState = state }
            let url = forCodex ? alertURL?.deletingLastPathComponent().appendingPathComponent("codex-alerts.json") : alertURL
            if let url, let data = try? JSONEncoder().encode(state) {
                try? data.write(to: url, options: .atomic)
            }
        }
        let prefix = forCodex ? "Codex · " : "Claude · "
        if !events.isEmpty {
            onAlerts?(events.map { AlertEvent(kind: $0.kind, title: prefix + $0.title, body: $0.body) })
        }
    }
}

extension UsageStore {
    /// 공개 문서용 데이터. 실제 계정 조회와 사용자 설정 변경 없이 렌더링한다.
    static func sample(language: Language) -> UsageStore {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.language = language
        let store = UsageStore.live(settings: settings)
        let now = Date()
        func usage(_ plan: String, _ five: Double, _ week: Double, _ days: Double) -> DisplayState {
            var d = DisplayState()
            d.status = .ok
            d.plan = plan
            d.asOf = now
            d.rows = [
                LimitRow(kind: .session, name: "5시간", percent: five, resetsAt: now + 9000 + five * 60, isActive: false),
                LimitRow(kind: .weekly, name: "주간", percent: week, resetsAt: now + days * 86400, isActive: true)
            ]
            return d
        }
        store.display = usage("Max", 24, 46, 3.5)
        store.display.rows.append(LimitRow(kind: .model("Sonnet"), name: "Sonnet 주간", percent: 31,
                                          resetsAt: store.display.weekly?.resetsAt, isActive: false))
        store.codex = usage("Pro", 38, 62, 1.75)
        store.tokens.input = 840_000
        store.tokens.output = 360_000
        return store
    }
}
