import SwiftUI

/// Rest, shown as a section on Today: read from the roster, with a manual calculator.
struct RestSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var manual = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader("Rest check")
            if let rest = model.currentDutyRest, !manual {
                RosterRestCard(rest: rest)
                Button("Calculate manually") { manual = true }
                    .font(.hanken(12.5, .bold))
                    .foregroundStyle(p.accentText)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 4)
            } else {
                FormCard()
                Text("Times GMT · EASA ORO.FTL.235, simplified · floors 12 h home, 10 h away.")
                    .font(.hanken(12))
                    .foregroundStyle(p.secondary)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                ResultCard()
                fdpFootnote
                    .padding(.horizontal, 4)
                    .padding(.top, 10)
                if model.currentDutyRest != nil {
                    Button("Back to roster duty") { manual = false }
                        .font(.hanken(12.5, .bold))
                        .foregroundStyle(p.accentText)
                        .frame(minHeight: 44)
                        .padding(.horizontal, 4)
                }
            }
        }
    }

    private var fdpFootnote: some View {
        (Text("FDP guide — \(model.roleWord). ")
            .font(.hanken(12.5, .heavy))
            .foregroundStyle(p.ink)
        + Text(model.fdpNote)
            .font(.hanken(12.5))
            .foregroundStyle(p.secondary))
            .lineSpacing(3)
    }
}

private struct RosterRestCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    let rest: AppModel.DutyRest

    var body: some View {
        VStack(spacing: 0) {
            Kicker(status)
            Text(AppModel.hhmm(rest.restMinutes))
                .font(.hanken(46, .heavy))
                .tracking(-0.92)
                .monospacedDigit()
                .foregroundStyle(p.accentText)
                .padding(.top, 2)
            Text(rest.fromRoster ? "minimum rest · from roster" : "minimum rest · calculated")
                .font(.hanken(12))
                .foregroundStyle(p.secondary)
                .padding(.bottom, 10)
            row("Duty start", AppModel.format(rest.start, "EEE d MMM · HH:mm"))
            row("Duty end", AppModel.format(rest.end, "EEE d MMM · HH:mm"))
            row("Duty length", AppModel.hhmm(rest.dutyMinutes))
            row("Rest taken", rest.station.map { "Away · \($0)" } ?? "Home · \(model.profile.base)")
            row("Rest ends", AppModel.format(rest.restEnd, "EEE d MMM · HH:mm"), accent: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .card()
    }

    private var status: String {
        if model.now < rest.start { return "NEXT DUTY · TIMES GMT" }
        if model.now < rest.end { return "ON DUTY · TIMES GMT" }
        let left = Int(rest.restEnd.timeIntervalSince(model.now) / 60)
        return "RESTING · \(AppModel.hhmm(max(0, left))) LEFT"
    }

    private func row(_ label: String, _ value: String, accent: Bool = false) -> some View {
        VStack(spacing: 0) {
            Hairline()
            HStack {
                Text(label)
                    .font(.hanken(13.5))
                    .foregroundStyle(p.secondary)
                Spacer()
                Text(value)
                    .font(.hanken(13.5, .heavy))
                    .monospacedDigit()
                    .foregroundStyle(accent ? p.accentText : p.ink)
            }
            .frame(minHeight: 42)
        }
    }
}

// MARK: - Duty form

private struct FormCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            timeRow(label: "Duty start", selection: $model.restStart, first: true)
            timeRow(label: "Duty end", selection: $model.restEnd, first: false)
            VStack(spacing: 0) {
                Hairline()
                HStack(spacing: 10) {
                    Text("Rest taken")
                        .font(.hanken(14.5, .semibold))
                    Spacer()
                    SegmentedPill(options: [(RestLocation.home, "Home"), (RestLocation.away, "Away")],
                                  selection: $model.restLocation)
                        .frame(width: 176)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 6)
                .frame(minHeight: 54)
            }
        }
        .padding(.vertical, 4)
        .card()
    }

    private func timeRow(label: String, selection: Binding<Date>, first: Bool) -> some View {
        VStack(spacing: 0) {
            if !first { Hairline() }
            HStack {
                Text(label)
                    .font(.hanken(14.5, .semibold))
                Spacer()
                DatePicker("", selection: selection, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .environment(\.timeZone, AppModel.gmt)
                    .datePickerStyle(.compact)
                    .font(.hanken(15, .semibold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
            .frame(minHeight: 54)
        }
    }
}

// MARK: - Result

private struct ResultCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 0) {
            Kicker("MINIMUM REST")
            Text(model.minRestString)
                .font(.hanken(46, .heavy))
                .tracking(-0.92)
                .monospacedDigit()
                .foregroundStyle(p.accentText)
                .padding(.top, 2)
                .padding(.bottom, 10)
            resultRow(label: "Duty length") {
                Text(model.dutyLengthString)
                    .font(.hanken(13.5, .heavy))
                    .monospacedDigit()
            }
            resultRow(label: "Rest closes") {
                Text(model.restClosesString)
                    .font(.hanken(13.5, .heavy))
                    .monospacedDigit()
                    .foregroundStyle(p.accentText)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .card()
    }

    private func resultRow(label: String, @ViewBuilder value: () -> some View) -> some View {
        VStack(spacing: 0) {
            Hairline()
            HStack {
                Text(label)
                    .font(.hanken(13.5))
                    .foregroundStyle(p.secondary)
                Spacer()
                value()
            }
            .frame(minHeight: 42)
        }
    }
}
