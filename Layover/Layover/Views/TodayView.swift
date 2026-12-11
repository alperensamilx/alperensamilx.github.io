import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Kicker(model.todayKicker)
                .padding(.top, 10)
                .padding(.bottom, 3)
            ScreenTitle(model.greeting)
                .padding(.bottom, 16)
            ProfileCard()
                .padding(.bottom, 14)
            if model.nextFlight != nil {
                FlightCard()
                    .padding(.bottom, 14)
                DayRibbonCard()
                    .padding(.bottom, 14)
                if let layover = model.nextLayover {
                    SectionHeader("The layover")
                    LayoverGridCard(info: layover)
                        .padding(.bottom, 14)
                }
            } else {
                EmptyFlightCard()
                    .padding(.bottom, 14)
            }
            RestSection()
                .padding(.bottom, 14)
            AtlasTeaser()
        }
    }
}

// MARK: - Profile + return card

private struct ProfileCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(model.userInitials)
                    .font(.hanken(13, .heavy))
                    .foregroundStyle(p.accentText)
                    .frame(width: 40, height: 40)
                    .background(p.accentSoft, in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.userName)
                        .font(.hanken(15, .bold))
                    Text(model.roleLine)
                        .font(.hanken(12))
                        .foregroundStyle(p.secondary)
                }
                Spacer(minLength: 8)
                Button {
                    model.showingProfile = true
                } label: {
                    Text("Edit")
                        .font(.hanken(12.5, .heavy))
                        .foregroundStyle(p.accentText)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .background(p.accentSoft, in: Capsule())
                }
                .buttonStyle(PressScale())
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(minHeight: 52)

            if let r = model.returnFlight {
                infoRow(label: "Return · \(r.number), \(AppModel.format(r.departure, "EEE"))",
                        value: "\(r.from) \(AppModel.clock(r.departure)) → \(r.to) \(AppModel.clock(r.arrival))")
                if let report = model.returnReport {
                    infoRow(label: "Return report", value: AppModel.clock(report))
                }
            }
        }
        .padding(.vertical, 4)
        .card()
    }

    private func infoRow(label: String, value: String) -> some View {
        VStack(spacing: 0) {
            Hairline()
            HStack {
                Text(label)
                    .foregroundStyle(p.secondary)
                Spacer()
                Text(value)
                    .fontWeight(.bold)
                    .monospacedDigit()
            }
            .font(.hanken(13.5))
            .padding(.horizontal, 18)
            .padding(.vertical, 4)
            .frame(minHeight: 46)
        }
    }
}

// MARK: - No flights yet

private struct EmptyFlightCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No upcoming flights")
                .font(.hanken(17, .heavy))
            Text("Add your duties in Roster and your next flight, report countdown and layover show up here.")
                .font(.hanken(13))
                .foregroundStyle(p.secondary)
            Button {
                model.tab = .roster
            } label: {
                Text("Open roster →")
                    .font(.hanken(13, .heavy))
                    .foregroundStyle(p.accentText)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - Flight card

private struct FlightCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        if let f = model.nextFlight {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text([f.number, AppModel.format(f.departure, "EEE d MMM")]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.hanken(12.5, .semibold))
                        .foregroundStyle(p.secondary)
                    Spacer()
                    StatusPill(text: model.nextFlightInAir ? "IN FLIGHT" : "SCHEDULED",
                               foreground: p.accentText, background: p.accentSoft)
                }
                .padding(.bottom, 14)

                HStack(spacing: 14) {
                    Text(f.from)
                        .font(.hanken(30, .heavy))
                        .tracking(-0.6)
                    RouteLine()
                    Text(f.to)
                        .font(.hanken(30, .heavy))
                        .tracking(-0.6)
                }

                Text(AppModel.duration(f.blockMinutes))
                    .font(.hanken(12))
                    .foregroundStyle(p.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(AppModel.clock(f.departure))
                            .font(.hanken(23, .heavy))
                            .monospacedDigit()
                        Text("departs")
                            .font(.hanken(12))
                            .foregroundStyle(p.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(AppModel.clock(f.arrival))
                            .font(.hanken(23, .heavy))
                            .monospacedDigit()
                        Text("arrives")
                            .font(.hanken(12))
                            .foregroundStyle(p.secondary)
                    }
                }
                .padding(.top, 12)

                if let countdown = model.countdown {
                    Hairline()
                        .padding(.horizontal, -18)
                        .padding(.vertical, 14)

                    HStack(spacing: 10) {
                        Text(countdown.label)
                            .font(.hanken(12.5, .bold))
                        Spacer()
                        Text(countdown.value)
                            .font(.hanken(17, .heavy))
                            .monospacedDigit()
                    }
                    .foregroundStyle(p.accentText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(p.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .card()
        }
    }
}

private struct RouteLine: View {
    @Environment(\.palette) private var p

    var body: some View {
        ZStack {
            Rectangle()
                .fill(p.hairline)
                .frame(height: 1.5)
            HStack {
                Circle()
                    .fill(p.accent)
                    .frame(width: 8, height: 8)
                Spacer()
                ZStack {
                    Circle().fill(p.card)
                    Circle().strokeBorder(p.accent, lineWidth: 1.5)
                }
                .frame(width: 8, height: 8)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 12)
    }
}

// MARK: - "Your day" ribbon (signature)

private struct DayRibbonCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    private static let names = ["Report", "Wheels up", "On blocks", "Hotel"]

    var body: some View {
        let progress = CGFloat(model.ribbonProgress)
        let times = model.ribbonTimes ?? []
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Kicker("YOUR DAY")
                Spacer()
                Text("times GMT")
                    .font(.hanken(11))
                    .foregroundStyle(p.tertiary)
            }
            .padding(.bottom, 18)

            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .topLeading) {
                    Capsule()
                        .fill(p.fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 4)
                    Capsule()
                        .fill(p.accent)
                        .frame(width: max(0, width * progress), height: 4)
                        .animation(.linear(duration: 1), value: progress)
                    ForEach(0..<times.count, id: \.self) { index in
                        let reached = model.now >= times[index]
                        ZStack {
                            Circle().fill(reached ? p.accent : p.card)
                            Circle().strokeBorder(reached ? p.accent : p.tertiary, lineWidth: 2)
                        }
                        .frame(width: 11, height: 11)
                        .position(x: width * CGFloat(index) / 3, y: 2)
                        .animation(.easeInOut(duration: 0.3), value: reached)
                    }
                    NowDot()
                        .position(x: width * progress, y: 2)
                        .animation(.linear(duration: 1), value: progress)
                }
            }
            .frame(height: 11)
            .padding(.horizontal, 6)

            if times.count == 4 {
                GeometryReader { geo in
                    let width = geo.size.width
                    ZStack(alignment: .topLeading) {
                        nodeLabel(times[0], 0, alignment: .leading)
                        nodeLabel(times[1], 1, alignment: .center)
                            .frame(height: 34, alignment: .top)
                            .position(x: width / 3, y: 17)
                        nodeLabel(times[2], 2, alignment: .center)
                            .frame(height: 34, alignment: .top)
                            .position(x: width * 2 / 3, y: 17)
                        nodeLabel(times[3], 3, alignment: .trailing)
                            .frame(maxWidth: .infinity, alignment: .topTrailing)
                    }
                }
                .frame(height: 34)
                .padding(.top, 10)
                .padding(.horizontal, 6)
            }
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 14, trailing: 18))
        .card()
    }

    private func nodeLabel(_ time: Date, _ index: Int, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(AppModel.clock(time))
                .font(.hanken(11.5, .heavy))
                .monospacedDigit()
            Text(Self.names[index])
                .font(.hanken(10.5))
                .foregroundStyle(p.secondary)
        }
        .fixedSize()
    }
}

private struct NowDot: View {
    @Environment(\.palette) private var p
    @State private var pulsing = false

    var body: some View {
        ZStack {
            Circle().fill(p.accent)
            Circle().strokeBorder(p.card, lineWidth: 3)
        }
        .frame(width: 14, height: 14)
        .background(
            Circle()
                .fill(p.accent.opacity(0.35))
                .scaleEffect(pulsing ? 2.3 : 1)
                .opacity(pulsing ? 0 : 1)
                .animation(.easeOut(duration: 2.2).repeatForever(autoreverses: false), value: pulsing)
        )
        .onAppear { pulsing = true }
    }
}

// MARK: - Layover stats grid

private struct LayoverGridCard: View {
    @Environment(\.palette) private var p
    let info: AppModel.LayoverInfo

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 16) {
            GridRow {
                stat(info.minutes.map { AppModel.duration($0) } ?? "—", "in \(info.station)")
                stat(info.hotel.isEmpty ? "—" : info.hotel, "hotel")
            }
            if let onward = info.onward {
                GridRow {
                    stat(AppModel.clock(onward.departure), "next departure · \(AppModel.format(onward.departure, "EEE"))")
                    stat("\(onward.from) → \(onward.to)", onward.number.isEmpty ? "onward" : onward.number)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.hanken(19, .heavy))
                .monospacedDigit()
                .lineLimit(2)
            Text(caption)
                .font(.hanken(12))
                .foregroundStyle(p.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Atlas teaser

private struct AtlasTeaser: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        Button {
            model.tab = .atlas
        } label: {
            HStack(spacing: 12) {
                Text("Atlas")
                    .font(.hanken(15, .heavy))
                Spacer()
                Text("\(model.stationCount) stations · \(model.allFlights.count) flights")
                    .font(.hanken(12.5))
                    .foregroundStyle(p.secondary)
                Text("→")
                    .font(.hanken(16, .heavy))
                    .foregroundStyle(p.accentText)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(minHeight: 54)
            .card()
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressScale(0.99))
    }
}
