import SwiftUI
import UsageCore

/// 두 서비스는 같은 위치에서 주간과 5시간 한도를 비교한다.
struct PanelView: View {
    let store: UsageStore
    private var language: Language { store.settings.language }
    var onOpenSettings: () -> Void = {}
    var onOpenData: () -> Void = {}
    var onQuit: () -> Void = {}

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            HStack(alignment: .top, spacing: 0) {
                if store.visibleServices != .codex {
                    content(store.display, codex: false, now: ctx.date)
                }
                if store.visibleServices != .claude {
                    content(store.codex, codex: true, now: ctx.date)
                }
            }
            .overlay {
                if store.visibleServices == .both { Rectangle().fill(.separator).frame(width: 1) }
            }
        }
    }

    @ViewBuilder
    private func content(_ d: DisplayState, codex: Bool, now: Date) -> some View {
        let main = store.visibleServices == .claude ? d.active : d.weekly ?? d.active
        let others = d.rows.filter { $0.id != main?.id }
        VStack(spacing: 0) {
            header(d, codex: codex)
            hero(d, main: main, now: now)
                .padding(.top, 18).padding(.bottom, 16)
            if !others.isEmpty {
                Divider()
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                          spacing: 12) {
                    ForEach(others) { small($0, d: d, now: now) }
                }
                .padding(.vertical, 12)
            }
            Divider()
            HStack(alignment: .top) {
                if codex {
                    stat(language.text("5시간 리셋", "5-hour reset"), resetTime(d.fiveHour?.resetsAt))
                    stat(language.text("주간 리셋", "Weekly reset"), resetTime(d.weekly?.resetsAt))
                } else {
                    stat(language.text("크레딧", "Credits"), credit(d.credit))
                    stat(language.text("오늘 토큰", "Tokens today"), Format.tokens(store.tokens.total))
                        .help(tokenBreakdown)
                }
            }
            .padding(.top, 12)
            footer(d, now: now)
                .padding(.top, 12)
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 280)
    }

    private func header(_ d: DisplayState, codex: Bool) -> some View {
        HStack(spacing: 6) {
            (codex ? ServiceLogo.codex : ServiceLogo.claude).resizable().frame(width: 16, height: 16)
            Text(codex ? "Codex" : "Claude").font(.system(size: 14, weight: .medium))
            if let plan = d.plan { Text(plan).font(.system(size: 11)).foregroundStyle(.secondary) }
            Spacer()
            Circle().fill(Palette.statusDot(d.status)).frame(width: 7, height: 7)
            if codex || store.visibleServices == .claude { actions }
        }
        .frame(height: 20)
    }

    @ViewBuilder private var actions: some View {
        Button { Task { await store.refresh(force: true) } } label: {
            Image(systemName: "arrow.clockwise")
                .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
                .animation(store.isRefreshing ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default,
                           value: store.isRefreshing)
        }
        .buttonStyle(.plain).foregroundStyle(.secondary).help(language.text("지금 갱신", "Refresh now"))
        .padding(.leading, 4)
        Menu {
            Button(language.text("지금 갱신", "Refresh now")) { Task { await store.refresh(force: true) } }
            Button(language.text("설정…", "Settings…"), action: onOpenSettings)
            Button(language.text("데이터 폴더 열기", "Open data folder"), action: onOpenData)
            Divider()
            Button(language.text("종료", "Quit"), action: onQuit)
        } label: { Image(systemName: "ellipsis") }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func hero(_ d: DisplayState, main: LimitRow?, now: Date) -> some View {
        if let a = main {
            VStack(spacing: 10) {
                ZStack {
                    Donut(percent: a.percent, color: Palette.color(for: a, stale: d.isStale(a)), lineWidth: 13)
                    VStack(spacing: 2) {
                        Text("\(Format.percent(a.percent))%")
                            .font(.system(size: 30, weight: .medium)).monospacedDigit()
                        Text(language.name(a)).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 132, height: 132)
                Text(Format.left(until: a.resetsAt, now: now, language: language).map { language.text("\($0) 후 리셋", "Resets in \($0)") } ?? language.text("리셋 시각 모름", "Reset time unavailable"))
                    .font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit()
            }
        } else {
            VStack(spacing: 10) {
                Donut(percent: 0, color: Palette.stale, lineWidth: 13).frame(width: 132, height: 132)
                Text(language.text("아직 데이터가 없어요", "No data yet")).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }

    private func small(_ r: LimitRow, d: DisplayState, now: Date) -> some View {
        HStack(spacing: 6) {
            ZStack {
                Donut(percent: r.percent, color: Palette.color(for: r, stale: d.isStale(r)), lineWidth: 5)
                Text(Format.percent(r.percent)).font(.system(size: 12, weight: .medium)).monospacedDigit()
            }
            .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(language.name(r)).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.72).help(language.name(r))
                Text(Format.left(until: r.resetsAt, now: now, language: language) ?? "-")
                    .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    private func resetTime(_ date: Date?) -> String {
        guard let date else { return "–" }
        let parts = Calendar.current.dateComponents([.month, .day, .hour, .minute], from: date)
        guard let month = parts.month, let day = parts.day, let hour = parts.hour, let minute = parts.minute else { return "–" }
        return String(format: "%d/%d %02d:%02d", month, day, hour, minute)
    }

    private func stat(_ label: String, _ value: Text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 12)).foregroundStyle(.secondary)
            value.font(.system(size: 14, weight: .medium)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stat(_ label: String, _ value: String) -> some View { stat(label, Text(value)) }

    private func credit(_ c: Credit?) -> Text {
        guard let c, c.enabled, let used = Format.money(c.used, currency: c.currency) else { return Text(language.text("사용 안 함", "Off")) }
        if let limit = Format.money(c.limit, currency: c.currency) {
            return Text(used) + Text(" / \(limit)").font(.system(size: 11, weight: .regular)).foregroundColor(.secondary)
        }
        return Text(used)
    }

    private var tokenBreakdown: String {
        let t = store.tokens
        if language == .en {
            return "Input \(Format.tokens(t.input)) · Output \(Format.tokens(t.output)) · Cache writes \(Format.tokens(t.cacheWrite)) · Cache reads \(Format.tokens(t.cacheRead)) · \(t.messages) messages"
        }
        return "입력 \(Format.tokens(t.input)) · 출력 \(Format.tokens(t.output)) · 캐시 쓰기 \(Format.tokens(t.cacheWrite)) · 캐시 읽기 \(Format.tokens(t.cacheRead)) · 메시지 \(t.messages)건"
    }

    private func footer(_ d: DisplayState, now: Date) -> some View {
        let (line, warn) = FooterText.make(d, now: now, language: language)
        return Text(line)
            .font(.system(size: 11)).monospacedDigit()
            .foregroundStyle(warn ? AnyShapeStyle(Palette.warn) : AnyShapeStyle(.tertiary))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

enum FooterText {
    /// (문구, 경고색 여부)
    static func make(_ d: DisplayState, now: Date, language: Language) -> (String, Bool) {
        let ago = d.asOf.map { Format.ago($0, now: now, language: language) }
        let stale = !d.staleRowIDs.isEmpty && d.staleRowIDs.count == d.rows.count
        switch d.status {
        case .rateLimited(let until):
            let wait = Format.left(until: until, now: now, language: language) ?? language.text("잠시", "a moment")
            return (language.text("호출 제한 · \(wait) 뒤 재시도", "Rate limited · Retrying in \(wait)") + (ago.map { language.text(" · \($0) 값", " · Cached \($0)") } ?? ""), true)
        case .error(let m):
            return (language.text("조회 실패(\(m))", "Refresh failed · \(language.error(m))") + (ago.map { language.text(" · \($0) 값", " · Cached \($0)") } ?? ""), true)
        case .auth:
            return (language.text("인증 실패 · 터미널에서 claude 다시 로그인", "Sign in again with the Claude CLI"), true)
        case .noCredential where d.source != .desktopHistory:
            return (language.text("Claude Code CLI 로그인이 필요해요", "Sign in to Claude Code"), true)
        case .tokenExpired where d.source != .desktopHistory:
            return (language.text("CLI 토큰 만료 · 터미널에서 claude를 실행하면 갱신돼요", "Run claude to renew your login"), true)
        default:
            break
        }
        if d.source == .desktopHistory {
            let base = language.text("데스크톱 앱 기록 · \(ago ?? "-")", "Desktop history · \(ago ?? "-")")
            return (stale ? base + language.text(" 값", " (cached)") : base, stale)
        }
        if let ago { return (stale ? language.text("\(ago) 값", "Cached \(ago)") : language.text("\(ago) 갱신", "Updated \(ago)"), stale) }
        return (language.text("불러오는 중…", "Loading…"), false)
    }
}
