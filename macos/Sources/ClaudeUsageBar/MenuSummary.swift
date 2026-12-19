import SwiftUI
import UsageCore

struct MenuSummary: View {
    let claude: DisplayState?
    let codex: DisplayState?
    let weeklyOnly: Bool

    var body: some View {
        HStack(spacing: 10) {
            if let claude { group(claude, isCodex: false) }
            if let codex { group(codex, isCodex: true) }
        }
        .font(.system(size: 13).monospacedDigit())
        .fixedSize()
        .frame(height: 18)
    }

    private func group(_ display: DisplayState, isCodex: Bool) -> some View {
        HStack(spacing: 4) {
            (isCodex ? ServiceLogo.codex : ServiceLogo.claude).resizable().frame(width: 16, height: 16)
            Text(display.menuSummary(weeklyOnly: weeklyOnly))
                .opacity(display.staleRowIDs.isEmpty ? 1 : 0.55)
        }
    }
}
