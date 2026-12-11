import SwiftUI

struct RosterView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Kicker([model.profile.base, "MY ROSTER"].filter { !$0.isEmpty }.joined(separator: " · "))
                .padding(.top, 10)
                .padding(.bottom, 3)
            ScreenTitle("Roster")
                .padding(.bottom, 16)
            RosterHeaderCard()
                .padding(.bottom, 14)
            CalendarCard()
                .padding(.bottom, 14)
            DayDetailCard()
        }
    }
}

// MARK: - Header

private struct RosterHeaderCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var importing = false
    @State private var preview: RosterImporter.Result?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.monthTitle)
                        .font(.hanken(19, .heavy))
                    Text(model.roleLine)
                        .font(.hanken(12))
                        .foregroundStyle(p.secondary)
                }
                Spacer(minLength: 8)
                monthButton("chevron.left", label: "Previous month") { model.shiftMonth(-1) }
                monthButton("chevron.right", label: "Next month") { model.shiftMonth(1) }
            }

            Text(model.rosterStatsString)
                .font(.hanken(12.5, .semibold))
                .foregroundStyle(p.secondary)
                .monospacedDigit()
                .padding(.top, 6)

            Button {
                importing = true
            } label: {
                Text("Upload roster (PDF or .ics) →")
                    .font(.hanken(12.5, .heavy))
                    .foregroundStyle(p.accentText)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44, alignment: .leading)
            .padding(.top, 4)
            .fileImporter(isPresented: $importing, allowedContentTypes: RosterImportTypes.all) { result in
                if case .success(let url) = result {
                    preview = RosterImporter.read(url: url)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 6)
        .card()
        .sheet(item: $preview) { result in
            RosterImportSheet(result: result)
                .environment(model)
                .tint(p.accent)
        }
    }

    private func monthButton(_ system: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(p.ink)
                .frame(width: 38, height: 38)
                .background(p.fill, in: Circle())
        }
        .buttonStyle(PressScale(0.93))
        .accessibilityLabel(label)
    }
}

// MARK: - Calendar

private struct CalendarCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    private static let weekdayLabels = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: Self.columns, spacing: 2) {
                ForEach(Self.weekdayLabels, id: \.self) { label in
                    Text(label)
                        .font(.hanken(10, .heavy))
                        .tracking(0.5)
                        .foregroundStyle(p.tertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 6)

            LazyVGrid(columns: Self.columns, spacing: 2) {
                ForEach(Array(model.rosterCalendarCells.enumerated()), id: \.offset) { _, cell in
                    switch cell {
                    case .blank:
                        Color.clear.frame(minHeight: 52)
                    case .day(let date):
                        DayCell(date: date)
                    }
                }
            }

            HStack(spacing: 14) {
                legend(color: p.accent, filled: true, label: "Duty")
                legend(color: p.downRed, filled: true, label: "CFR")
                legend(color: p.secondary, filled: true, label: "ER off")
                legend(color: p.tertiary, filled: true, label: "Day off")
            }
            .padding(.top, 12)
            .padding(.horizontal, 6)
        }
        .padding(EdgeInsets(top: 14, leading: 12, bottom: 14, trailing: 12))
        .card()
    }

    private func legend(color: Color, filled: Bool, label: String, bordered: Bool = false) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(filled ? color : Color.clear)
                .overlay(Circle().strokeBorder(bordered ? p.hairline : color, lineWidth: filled ? 0 : 1.5))
                .frame(width: 6, height: 6)
            Text(label)
                .font(.hanken(10.5))
                .foregroundStyle(p.secondary)
        }
    }
}

private struct DayCell: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    let date: Date

    private var info: UserDay? { model.day(for: date) }
    private var selected: Bool { AppModel.calendar.isDate(model.selectedDate, inSameDayAs: date) }
    private var isToday: Bool { AppModel.calendar.isDate(date, inSameDayAs: Date()) }

    private var code: String {
        guard let info, info.type == .duty else { return "" }
        let away = info.flights.map(\.to).first { $0 != model.profile.base }
        return away ?? info.flights.last?.to ?? ""
    }

    var body: some View {
        Button {
            model.selectedDate = date
        } label: {
            VStack(spacing: 2) {
                Text("\(AppModel.calendar.component(.day, from: date))")
                    .font(.hanken(13, isToday ? .heavy : .bold))
                    .monospacedDigit()
                    .underline(isToday, color: p.accent)
                dot
                Text(code)
                    .font(.hanken(8.5, .heavy))
                    .tracking(0.34)
                    .frame(height: 11)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(info == nil && !selected ? p.secondary : p.ink)
            .background(selected ? p.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? p.accent : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    // Colour rules: duty filled teal, CFR red, standby teal ring, ER off dark grey,
    // requested day off light grey, nothing entered stays blank.
    @ViewBuilder
    private var dot: some View {
        switch info?.type {
        case .duty:
            Circle().fill(p.accent).frame(width: 6, height: 6)
        case .cfr:
            Circle().fill(p.downRed).frame(width: 6, height: 6)
        case .standby:
            Circle().strokeBorder(p.accent, lineWidth: 1.5).frame(width: 6, height: 6)
        case .irOff:
            Circle().fill(p.secondary).frame(width: 6, height: 6)
        case .off:
            Circle().fill(p.tertiary).frame(width: 6, height: 6)
        case nil:
            Circle().fill(.clear).frame(width: 6, height: 6)
        }
    }
}

// MARK: - Day detail

private struct DayDetailCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var editing = false

    var body: some View {
        let date = model.selectedDate
        let day = model.day(for: date)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(AppModel.format(date, "d MMMM"))
                    .font(.hanken(15, .heavy))
                if let day { typeChip(day.type) }
                Spacer()
            }
            Text(day.map { $0.note.isEmpty ? $0.type.name : $0.note } ?? "Nothing entered for this day.")
                .font(.hanken(12.5))
                .foregroundStyle(p.secondary)
                .padding(.top, 2)

            if let flights = day?.flights, !flights.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(flights.enumerated()), id: \.element.id) { index, flight in
                        VStack(spacing: 0) {
                            if index > 0 { Hairline() }
                            HStack {
                                Text(flight.number.isEmpty ? "—" : flight.number)
                                    .font(.hanken(13.5, .heavy))
                                    .monospacedDigit()
                                Spacer()
                                Text("\(flight.from) \(AppModel.clock(flight.departure)) → \(flight.to) \(AppModel.clock(flight.arrival))")
                                    .font(.hanken(13.5))
                                    .foregroundStyle(p.secondary)
                                    .monospacedDigit()
                            }
                            .frame(minHeight: 42)
                        }
                    }
                }
                .padding(.top, 8)
            }

            if let day, let last = day.flights.last, last.to != model.profile.base {
                Text(["Layover \(last.to)", day.hotel].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.hanken(12.5, .bold))
                    .foregroundStyle(p.accentText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.top, 10)
            }

            Button {
                editing = true
            } label: {
                Text(day == nil ? "Add duty →" : "Edit day →")
                    .font(.hanken(13, .heavy))
                    .foregroundStyle(p.accentText)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44, alignment: .leading)
            .padding(.top, 6)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .sheet(isPresented: $editing) {
            DayEditorSheet(date: date)
                .environment(model)
                .tint(p.accent)
        }
    }

    private func typeChip(_ type: RosterDayType) -> some View {
        let colors: (fg: Color, bg: Color) = switch type {
        case .cfr: (p.downRed, p.downRed.opacity(0.12))
        case .duty, .standby: (p.accentText, p.accentSoft)
        case .irOff, .off: (p.secondary, p.fill)
        }
        return TagPill(text: type.name.uppercased(), foreground: colors.fg, background: colors.bg)
    }
}
