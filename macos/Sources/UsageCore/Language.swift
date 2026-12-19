public enum Language: String, CaseIterable, Sendable {
    case ko, en

    public func text(_ korean: String, _ english: String) -> String {
        self == .ko ? korean : english
    }

    public func name(_ row: LimitRow) -> String {
        guard self == .en else { return row.name }
        switch row.kind {
        case .session: return "5-hour"
        case .weekly: return "Weekly"
        case .model(let model): return model == "모델" ? "Model weekly" : "\(model) weekly"
        }
    }

    public func error(_ message: String) -> String {
        guard self == .en else { return message }
        switch message {
        case "응답 형식 변경": return "Unexpected response"
        case "네트워크": return "Network error"
        case "Codex CLI와 구독 로그인 확인": return "Check Codex CLI and subscription"
        case "Codex 연결 또는 로그인 확인": return "Check Codex connection or sign-in"
        default: return message
        }
    }
}
