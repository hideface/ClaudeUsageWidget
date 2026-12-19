import Foundation

public enum Format {
    /// 리셋까지 남은 시간: "4일 3시간" / "2시간 14분" / "38분" / language.text("곧", "soon")
    public static func left(until date: Date?, now: Date, language: Language = .ko) -> String? {
        guard let date else { return nil }
        let s = Int(date.timeIntervalSince(now))
        if s <= 0 { return language.text("곧", "soon") }
        let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
        if d >= 1 { return language.text("\(d)일 \(h)시간", "\(d)d \(h)h") }
        if h >= 1 { return language.text("\(h)시간 \(m)분", "\(h)h \(m)m") }
        return language.text("\(max(1, m))분", "\(max(1, m))m")
    }

    /// "3분 전" / language.text("방금", "just now")
    public static func ago(_ date: Date, now: Date, language: Language = .ko) -> String {
        let s = Int(now.timeIntervalSince(date))
        if s < 60 { return language.text("방금", "just now") }
        if s < 3600 { return language.text("\(s / 60)분 전", "\(s / 60)m ago") }
        if s < 86400 { return language.text("\(s / 3600)시간 전", "\(s / 3600)h ago") }
        return language.text("\(s / 86400)일 전", "\(s / 86400)d ago")
    }

    public static func tokens(_ n: Int64) -> String {
        let d = Double(n)
        if d >= 1e9 { return String(format: "%.2fB", d / 1e9) }
        if d >= 1e6 { return String(format: "%.1fM", d / 1e6) }
        if d >= 1e3 { return String(format: "%.1fK", d / 1e3) }
        return "\(n)"
    }

    public static func money(_ v: Double?, currency: String) -> String? {
        guard let v else { return nil }
        if currency == "USD" { return String(format: "$%.2f", v) }
        return String(format: "%.2f %@", v, currency)
    }

    public static func percent(_ p: Double) -> String { "\(Int(p.rounded()))" }
}
