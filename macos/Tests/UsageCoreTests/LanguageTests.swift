import Foundation
import Testing
@testable import UsageCore

@Test func localizedUsage() {
    let now = Date()
    let row = LimitRow(kind: .weekly, name: "주간", percent: 95, resetsAt: now + 4200, isActive: true)
    #expect(Language.en.name(row) == "Weekly")
    #expect(Language.ko.name(row) == "주간")
    #expect(Services.automatic.label(.en) == "Auto")
    #expect(Services.codex.label(.ko) == "Codex만")
    #expect(Format.ago(now - 120, now: now, language: .en) == "2m ago")
    var state = AlertState()
    var display = DisplayState()
    display.rows = [row]
    display.status = .ok
    display.source = .api
    let alert = state.evaluate(display, now: now, settings: AlertSettings(), language: .en).first
    #expect(alert?.title == "Weekly limit at 95%")
    #expect(alert?.body.contains("Resets in 1h 10m") == true)
}
