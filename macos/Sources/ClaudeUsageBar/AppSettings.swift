import Foundation
import Observation
import ServiceManagement
import UsageCore

enum MenubarStyle: Int, CaseIterable, Identifiable {
    case donut = 1          // ① 도넛만
    case donutActive = 2    // ② 도넛 + 숫자
    case threeDonuts = 3    // ③ 미니 도넛 3개
    case donutNumbers = 4   // ④ 도넛 + 숫자 3개

    var id: Int { rawValue }
    func label(_ language: Language) -> String {
        switch self {
        case .donut: language.text("① 도넛만", "① Ring only")
        case .donutActive: language.text("② 도넛 + 숫자", "② Ring and percentage")
        case .threeDonuts: language.text("③ 미니 도넛 3개", "③ Three mini rings")
        case .donutNumbers: language.text("④ 도넛 + 숫자 3개", "④ Ring and three values")
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    private let defaults: UserDefaults

    var language: Language {
        didSet { defaults.set(language.rawValue, forKey: "language") }
    }
    var services: Services { didSet { defaults.set(services.rawValue, forKey: "services") } }
    var weeklyOnly: Bool { didSet { defaults.set(weeklyOnly, forKey: "weeklyOnly") } }
    var interval: TimeInterval { didSet { defaults.set(interval, forKey: "apiInterval") } }
    var menubarStyle: MenubarStyle { didSet { defaults.set(menubarStyle.rawValue, forKey: "menubarStyle") } }
    var alerts: AlertSettings {
        didSet { if let d = try? JSONEncoder().encode(alerts) { defaults.set(d, forKey: "alerts") } }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        language = Language(rawValue: defaults.string(forKey: "language") ?? "")
            ?? (Locale.preferredLanguages.first?.hasPrefix("ko") == true ? .ko : .en)
        services = Services(rawValue: defaults.string(forKey: "services") ?? "") ?? .automatic
        weeklyOnly = defaults.bool(forKey: "weeklyOnly")
        let i = defaults.double(forKey: "apiInterval")
        interval = FetchPolicy.clamp(i > 0 ? i : 180)
        menubarStyle = MenubarStyle(rawValue: defaults.integer(forKey: "menubarStyle")) ?? .donutNumbers
        alerts = defaults.data(forKey: "alerts").flatMap { try? JSONDecoder().decode(AlertSettings.self, from: $0) } ?? AlertSettings()
    }

    var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    /// 실패하면 이유를 돌려준다.
    func setLaunchAtLogin(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            AppLog.write("[login-item] \(error.localizedDescription)")
            return error.localizedDescription
        }
    }
}
