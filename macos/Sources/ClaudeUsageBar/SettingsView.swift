import AppKit
import SwiftUI
import UsageCore

struct SettingsView: View {
    @Bindable var settings: AppSettings
    var onTestAlert: () -> Void
    var onLanguageChange: (Language) -> Void = { _ in }
    @State private var loginOn = false
    @State private var loginError: String?

    private static let presets: [(Double, Double)] = [(80, 95), (85, 95), (90, 98)]

    private var language: Language { settings.language }

    var body: some View {
        Form {
            Section(language.text("일반", "General")) {
                Picker("언어 / Language", selection: $settings.language) {
                    Text("한국어").tag(Language.ko)
                    Text("English").tag(Language.en)
                }
                Picker(language.text("표시 서비스", "Services"), selection: $settings.services) {
                    ForEach(Services.allCases, id: \.self) { Text($0.label(language)) }
                }
                Picker(language.text("한도 조회 주기", "Refresh interval"), selection: $settings.interval) {
                    ForEach([120.0, 180, 300, 600], id: \.self) { Text(language.text("\(Int($0 / 60))분", "\(Int($0 / 60)) min")).tag($0) }
                }
                if settings.services == .claude {
                    Picker(language.text("메뉴바 표시", "Menu bar"), selection: $settings.menubarStyle) {
                        ForEach(MenubarStyle.allCases) { Text($0.label(language)).tag($0) }
                    }
                } else {
                    Picker(language.text("메뉴바 표시", "Menu bar"), selection: $settings.weeklyOnly) {
                        Text(language.text("로고 + 전체 사용률", "Logos and all limits")).tag(false)
                        Text(language.text("로고 + 주간 사용률", "Logos and weekly limits")).tag(true)
                    }
                }
                Toggle(language.text("로그인 시 자동 실행", "Launch at login"), isOn: Binding(get: { loginOn }, set: { on in
                    loginError = settings.setLaunchAtLogin(on)
                    loginOn = settings.launchAtLogin
                }))
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }
            Section(language.text("AI 사용량 알림", "AI usage alerts")) {
                Toggle(language.text("알림 켜기", "Enable alerts"), isOn: $settings.alerts.enabled)
                Picker(language.text("기준치", "Thresholds"), selection: Binding(
                    get: { "\(Int(settings.alerts.warnPct))/\(Int(settings.alerts.dangerPct))" },
                    set: { v in
                        let p = v.split(separator: "/").compactMap { Double($0) }
                        if p.count == 2 { settings.alerts.warnPct = p[0]; settings.alerts.dangerPct = p[1] }
                    })) {
                    ForEach(Self.presets, id: \.0) { Text(language.text("경고 \(Int($0.0))% · 위험 \(Int($0.1))%", "Warning \(Int($0.0))% · Critical \(Int($0.1))%")).tag("\(Int($0.0))/\(Int($0.1))") }
                }
                .disabled(!settings.alerts.enabled)
                Toggle(language.text("사용 속도 예측 알림", "Predict when I’ll hit a limit"), isOn: $settings.alerts.pace).disabled(!settings.alerts.enabled)
                Toggle(language.text("추가 크레딧 사용 알림 (Claude)", "Extra credit usage (Claude)"), isOn: $settings.alerts.credit).disabled(!settings.alerts.enabled || settings.services == .codex)
                Button(language.text("알림 테스트", "Test notification"), action: onTestAlert)
            }
            Section(language.text("정보", "About")) {
                LabeledContent(language.text("버전", "Version"), value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")
                HStack {
                    Button(language.text("데이터 폴더 열기", "Open data folder")) { NSWorkspace.shared.open(AppLog.dataDir) }
                    Button(language.text("로그 열기", "Open log")) { NSWorkspace.shared.open(AppLog.url) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: language) { _, value in onLanguageChange(value) }
        .onAppear { loginOn = settings.launchAtLogin }
    }
}

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let settings: AppSettings
    private let onTestAlert: () -> Void

    init(settings: AppSettings, onTestAlert: @escaping () -> Void) {
        self.settings = settings
        self.onTestAlert = onTestAlert
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(settings: settings, onTestAlert: onTestAlert, onLanguageChange: { [weak self] value in
                self?.window?.title = value.text("AI Usage 설정", "AI Usage Settings")
            }))
            host.sizingOptions = .preferredContentSize
            let w = NSWindow(contentViewController: host)
            w.title = settings.language.text("AI Usage 설정", "AI Usage Settings")
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
