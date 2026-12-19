public enum Services: String, CaseIterable, Sendable {
    case automatic = "자동"
    case both = "Claude + Codex"
    case claude = "Claude"
    case codex = "Codex"

    public func label(_ language: Language) -> String {
        switch self {
        case .claude, .codex: rawValue + language.text("만", " only")
        case .automatic: language.text("자동", "Auto")
        case .both: rawValue
        }
    }

    public func resolved(claude: DisplayState, codex: DisplayState) -> Services {
        guard self == .automatic else { return self }
        // 전송 오류일 때는 마지막으로 확인한 한도를 유지한다.
        let hasClaude = !claude.rows.isEmpty && (claude.status != .noCredential || claude.source == .desktopHistory)
        let hasCodex = !codex.rows.isEmpty && codex.status != .noCredential
        if hasClaude != hasCodex { return hasClaude ? .claude : .codex }
        return .both
    }
}
