import SwiftUI
import UniformTypeIdentifiers

// MARK: - Sign-up (first launch)

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    @State private var step = 0
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var role: CrewRole = .cabin
    @State private var base = ""
    @State private var importing = false
    @State private var preview: RosterImporter.Result?
    @State private var importedDays = 0

    private var canContinue: Bool {
        !firstName.trimmingCharacters(in: .whitespaces).isEmpty
            && !lastName.trimmingCharacters(in: .whitespaces).isEmpty
            && Airports.clean(base).count == 3
    }

    var body: some View {
        ZStack {
            p.bg.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    (Text("Layover") + Text(".").foregroundStyle(p.accent))
                        .font(.hanken(17, .heavy))
                        .padding(.top, 12)
                        .padding(.bottom, 36)
                    if step == 0 { profileStep } else { rosterStep }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(p.ink)
        .sheet(item: $preview) { result in
            RosterImportSheet(result: result) { count in importedDays = count }
                .environment(model)
                .environment(\.palette, p)
        }
    }

    // Step 1: who you are

    private var profileStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            Kicker("STEP 1 OF 2")
                .padding(.bottom, 4)
            ScreenTitle("Create your profile")
                .padding(.bottom, 6)
            Text("Everything you enter stays on this iPhone.")
                .font(.hanken(13.5))
                .foregroundStyle(p.secondary)
                .padding(.bottom, 22)

            VStack(spacing: 0) {
                field("First name", text: $firstName, content: .givenName)
                Hairline()
                field("Last name", text: $lastName, content: .familyName)
            }
            .card()
            .padding(.bottom, 22)

            SectionHeader("I fly as")
            HStack(spacing: 12) {
                roleCard(.cabin, title: "Cabin crew", icon: "person.2")
                roleCard(.pilot, title: "Cockpit", icon: "airplane")
            }
            .padding(.bottom, 22)

            SectionHeader("Home base")
            field("Airport code, e.g. IST", text: $base, content: nil, caps: true)
                .card()
                .padding(.bottom, 28)

            primaryButton("Continue", enabled: canContinue) {
                withAnimation(.easeInOut(duration: 0.25)) { step = 1 }
            }
        }
    }

    // Step 2: roster

    private var rosterStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            Kicker("STEP 2 OF 2")
                .padding(.bottom, 4)
            ScreenTitle("Load your roster")
                .padding(.bottom, 6)
            Text("Upload your roster as a PDF or a calendar file (.ics). Layover reads your flights, standby and off days, and shows you what it found before saving.")
                .font(.hanken(13.5))
                .foregroundStyle(p.secondary)
                .padding(.bottom, 22)

            if importedDays > 0 {
                Text("\(importedDays) days added to your roster.")
                    .font(.hanken(13.5, .bold))
                    .foregroundStyle(p.accentText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.bottom, 14)
            }

            primaryButton(importedDays > 0 ? "Upload another file" : "Upload roster", enabled: true) {
                importing = true
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: RosterImportTypes.all) { result in
                if case .success(let url) = result {
                    preview = RosterImporter.read(url: url)
                }
            }
            .padding(.bottom, 12)

            Button {
                finish()
            } label: {
                Text(importedDays > 0 ? "Done" : "Skip — I'll add it by hand")
                    .font(.hanken(15, .heavy))
                    .foregroundStyle(p.accentText)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(PressScale())

            Button {
                withAnimation(.easeInOut(duration: 0.25)) { step = 0 }
            } label: {
                Text("← Back")
                    .font(.hanken(13, .bold))
                    .foregroundStyle(p.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
        }
    }

    private func finish() {
        let first = firstName.trimmingCharacters(in: .whitespaces)
        let last = lastName.trimmingCharacters(in: .whitespaces)
        model.kitGroups = AppModel.defaultKit(for: role)
        model.profile = Profile(name: "\(first) \(last)", role: role, rank: "",
                                base: Airports.clean(base), reportMinutes: 60)
        model.tab = importedDays > 0 ? .today : .roster
    }

    // MARK: Pieces

    private func field(_ title: String, text: Binding<String>, content: UITextContentType?, caps: Bool = false) -> some View {
        TextField(title, text: text)
            .font(.hanken(16, .semibold))
            .textContentType(content)
            .textInputAutocapitalization(caps ? .characters : .words)
            .autocorrectionDisabled()
            .padding(.horizontal, 18)
            .frame(minHeight: 52)
    }

    private func roleCard(_ value: CrewRole, title: String, icon: String) -> some View {
        let selected = role == value
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { role = value }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                Text(title)
                    .font(.hanken(15, .heavy))
            }
            .foregroundStyle(selected ? p.accentText : p.ink)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(selected ? p.accentSoft : p.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(selected ? p.accent : p.hairline, lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(PressScale(0.97))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func primaryButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.hanken(15.5, .heavy))
                .foregroundStyle(p.onAccent)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(enabled ? p.accent : p.tertiary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressScale(0.98))
        .disabled(!enabled)
    }
}

// MARK: - Import preview

enum RosterImportTypes {
    static var all: [UTType] {
        [.pdf, .plainText, UTType(filenameExtension: "ics") ?? .calendarEvent]
    }
}

extension RosterImporter.Result: Identifiable {
    var id: Int { days.count * 1000 + flightCount }
}

struct RosterImportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let result: RosterImporter.Result
    var onImported: (Int) -> Void = { _ in }

    private var sortedKeys: [String] { result.days.keys.sorted() }

    var body: some View {
        NavigationStack {
            List {
                if result.isEmpty {
                    Section {
                        Text("No flights or duty days could be read from this file.")
                            .font(.hanken(15, .bold))
                        Text("Roster layouts differ between airlines. You can add days by hand in Roster, or send the file to alperensamil05@gmail.com so support for it can be added.")
                            .font(.hanken(13.5))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        Text("Found \(result.days.count) days and \(result.flightCount) flights. Check them before saving — days already in your roster with the same date are replaced.")
                            .font(.hanken(13.5))
                    }
                    ForEach(sortedKeys, id: \.self) { key in
                        if let day = result.days[key] {
                            Section(header: Text(title(for: key))) {
                                if day.flights.isEmpty {
                                    Text(day.type.name)
                                } else {
                                    ForEach(day.flights) { f in
                                        HStack {
                                            Text(f.number).fontWeight(.bold)
                                            Spacer()
                                            Text("\(f.from) \(AppModel.clock(f.departure)) → \(f.to) \(AppModel.clock(f.arrival))")
                                                .monospacedDigit()
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .font(.hanken(14))
            .navigationTitle("Roster import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(result.isEmpty ? "Close" : "Cancel") { dismiss() }
                }
                if !result.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            for (key, day) in result.days { model.days[key] = day }
                            if let first = sortedKeys.first, let date = AppModel.date(fromKey: first) {
                                model.selectedDate = date
                                model.displayedMonth = AppModel.calendar.dateInterval(of: .month, for: date)?.start ?? date
                            }
                            onImported(result.days.count)
                            dismiss()
                        }
                        .fontWeight(.bold)
                    }
                }
            }
        }
    }

    private func title(for key: String) -> String {
        AppModel.date(fromKey: key).map { AppModel.format($0, "EEE d MMM yyyy") } ?? key
    }
}
