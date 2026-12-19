import Foundation
import Testing
@testable import UsageCore

@Suite struct CodexTests {
    func display(_ json: String) throws -> DisplayState {
        let limits = try JSONDecoder().decode(CodexLimits.self, from: Data(json.utf8))
        var result = DisplayState()
        result.rows = try limits.snapshot(now: Date()).rows
        return result
    }

    @Test func windowsFollowDurationAndNotPosition() throws {
        let d = try display("""
        {"limitId":"codex","planType":"team",
         "primary":{"usedPercent":11,"windowDurationMins":10080,"resetsAt":1797990879},
         "secondary":{"usedPercent":16,"windowDurationMins":300,"resetsAt":1797668078}}
        """)
        #expect(d.weekly?.resetsAt == Date(timeIntervalSince1970: 1797990879))
        #expect(d.fiveHour?.resetsAt == Date(timeIntervalSince1970: 1797668078))
        #expect(d.menuSummary(weeklyOnly: false) == "16·11")
        #expect(d.menuSummary(weeklyOnly: true) == "11%")
    }

    @Test func missingWindowDoesNotBecomeZero() throws {
        let weekly = try display(#"{"primary":{"usedPercent":0,"windowDurationMins":10080}}"#)
        #expect(weekly.menuSummary(weeklyOnly: false) == "–·0")
        let session = try display(#"{"primary":{"usedPercent":100,"windowDurationMins":300}}"#)
        #expect(session.menuSummary(weeklyOnly: true) == "–")
        #expect(session.menuSummary(weeklyOnly: false) == "100·–")
        #expect(DisplayState().menuSummary(weeklyOnly: false) == "–")
    }

    @Test func rejectsOtherLimitsAndInvalidValues() {
        for json in [
            #"{"limitId":"other","primary":{"usedPercent":12,"windowDurationMins":300}}"#,
            #"{"primary":{"usedPercent":12,"windowDurationMins":60}}"#,
            #"{"primary":{"usedPercent":-1,"windowDurationMins":300}}"#,
            #"{"primary":null,"secondary":null}"#
        ] {
            #expect(throws: CodexFailure.unavailable) { try display(json) }
        }
    }
}

@Suite struct ServiceSelectionTests {
    @Test func autoDetectsAvailableSubscriptions() {
        var active = DisplayState()
        active.rows = [LimitRow(kind: .weekly, name: "주간", percent: 0, resetsAt: nil, isActive: true)]
        active.status = .ok
        var missing = DisplayState()
        missing.status = .noCredential
        #expect(Services.automatic.resolved(claude: active, codex: missing) == .claude)
        #expect(Services.automatic.resolved(claude: missing, codex: active) == .codex)
        #expect(Services.automatic.resolved(claude: active, codex: active) == .both)
        #expect(Services.automatic.resolved(claude: missing, codex: missing) == .both)
        #expect(Services.both.resolved(claude: missing, codex: active) == .both)
        var stale = active
        stale.status = .error("offline")
        #expect(Services.automatic.resolved(claude: active, codex: stale) == .both)
    }
}
