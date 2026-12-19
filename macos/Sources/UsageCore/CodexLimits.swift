import Foundation

struct CodexLimits: Decodable, Sendable {
    struct Window: Decodable {
        let usedPercent: Double
        let windowDurationMins: Int?
        let resetsAt: TimeInterval?
    }
    let limitId: String?
    let planType: String?
    let primary: Window?
    let secondary: Window?

    func snapshot(now: Date) throws -> UsageSnapshot {
        guard limitId == nil || limitId == "codex" else { throw CodexFailure.unavailable }
        var snapshot = UsageSnapshot(models: [], fetchedAt: now)
        for window in [primary, secondary].compactMap({ $0 }) {
            guard (0...100).contains(window.usedPercent) else { continue }
            let reset = window.resetsAt.map(Date.init(timeIntervalSince1970:))
            switch window.windowDurationMins {
            case 300:
                snapshot.fiveHour = LimitRow(kind: .session, name: "5시간", percent: window.usedPercent,
                                             resetsAt: reset, isActive: false)
            case 10080:
                snapshot.weekly = LimitRow(kind: .weekly, name: "주간", percent: window.usedPercent,
                                           resetsAt: reset, isActive: true)
            default: continue
            }
        }
        guard !snapshot.rows.isEmpty else { throw CodexFailure.unavailable }
        return snapshot
    }
}

enum CodexFailure: Error {
    case missingCLI, unavailable, rateLimited, failed
}

public actor CodexEngine {
    private var state: PersistedState
    private let url: URL
    private var fetching = false

    public init(url: URL) {
        self.url = url
        state = (try? JSONDecoder().decode(PersistedState.self, from: Data(contentsOf: url))) ?? PersistedState()
    }

    public func tick(force: Bool, interval: TimeInterval) async -> DisplayState {
        let now = Date()
        if !fetching && state.policy.shouldCall(now: now, force: force) {
            fetching = true
            defer { fetching = false }
            state.policy.willCall(now: now, force: force, interval: interval)
            do {
                let limits: CodexLimits = try await withCheckedThrowingContinuation { continuation in
                    DispatchQueue.global(qos: .utility).async {
                        continuation.resume(with: Result { try CodexCLI.read() })
                    }
                }
                state.lastAPI = try limits.snapshot(now: Date())
                state.plan = limits.planType?.capitalized
                state.status = .ok
                state.policy.succeeded(now: Date(), interval: interval)
            } catch CodexFailure.rateLimited {
                state.policy.hitRateLimit(now: Date(), retryAfter: nil)
                state.status = .rateLimited(until: state.policy.nextAPI)
            } catch {
                state.policy.failed(now: Date(), interval: interval)
                switch error {
                case CodexFailure.missingCLI, CodexFailure.unavailable:
                    state.lastAPI = nil
                    state.plan = nil
                    state.status = .error("Codex CLI와 구독 로그인 확인")
                default: state.status = .error("Codex 연결 또는 로그인 확인")
                }
            }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(state).write(to: url, options: .atomic)
        }
        var result = DisplayResolver.resolve(api: state.lastAPI, desktop: nil, status: state.status,
                                             plan: state.plan, now: Date(), interval: interval)
        if state.status != .ok { result.staleRowIDs = Set(result.rows.map(\.id)) }
        return result
    }
}
