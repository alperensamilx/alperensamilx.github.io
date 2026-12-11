import SwiftUI

// MARK: - Profile (first launch + edit)

struct ProfileSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Profile()

    private var isFirstRun: Bool { !model.profile.isComplete }

    var body: some View {
        NavigationStack {
            Form {
                if isFirstRun {
                    Section {
                        Text("Set up your profile, then add your duties in Roster. Everything stays on this iPhone.")
                            .font(.hanken(14))
                    }
                }
                Section("You") {
                    TextField("Name", text: $draft.name)
                        .textContentType(.name)
                    Picker("Role", selection: $draft.role) {
                        Text("Cabin crew").tag(CrewRole.cabin)
                        Text("Cockpit").tag(CrewRole.pilot)
                    }
                    .pickerStyle(.segmented)
                    TextField(draft.role == .cabin ? "Rank (e.g. Purser)" : "Rank (e.g. First Officer)",
                              text: $draft.rank)
                }
                Section {
                    TextField("Home base (e.g. IST)", text: $draft.base)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    Stepper("Report \(draft.reportMinutes) min before departure",
                            value: $draft.reportMinutes, in: 30...150, step: 5)
                } header: {
                    Text("Base")
                } footer: {
                    Text("Three-letter airport code. Report time is used for the countdown on Today.")
                }
            }
            .navigationTitle(isFirstRun ? "Welcome to Layover" : "Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isFirstRun {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isFirstRun ? "Start" : "Save") {
                        draft.name = draft.name.trimmingCharacters(in: .whitespaces)
                        draft.rank = draft.rank.trimmingCharacters(in: .whitespaces)
                        draft.base = Airports.clean(draft.base)
                        model.profile = draft
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(!draft.isComplete)
                }
            }
        }
        .interactiveDismissDisabled(isFirstRun)
        .onAppear { draft = model.profile }
    }
}

// MARK: - Roster day editor

struct DayEditorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let date: Date
    @State private var draft = UserDay(type: .duty)
    @State private var existed = false

    private var invalidFlights: Bool {
        draft.type == .duty && draft.flights.contains {
            $0.arrival <= $0.departure || Airports.clean($0.from).count != 3 || Airports.clean($0.to).count != 3
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $draft.type) {
                        ForEach(RosterDayType.allCases, id: \.self) { type in
                            Text(type.name).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    TextField(draft.type == .duty ? "Note (e.g. Gothenburg turn)" : "Note (optional)",
                              text: $draft.note)
                }

                if draft.type == .duty {
                    ForEach($draft.flights) { $flight in
                        Section {
                            TextField("Flight number (e.g. TK1799)", text: $flight.number)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                            HStack {
                                codeField("From", text: $flight.from)
                                Image(systemName: "arrow.right")
                                    .foregroundStyle(.secondary)
                                codeField("To", text: $flight.to)
                            }
                            DatePicker("Departs (GMT)", selection: $flight.departure)
                                .environment(\.timeZone, AppModel.gmt)
                            DatePicker("Arrives (GMT)", selection: $flight.arrival)
                                .environment(\.timeZone, AppModel.gmt)
                            Button("Remove flight", role: .destructive) {
                                draft.flights.removeAll { $0.id == flight.id }
                            }
                        } header: {
                            Text("Flight \((draft.flights.firstIndex { $0.id == flight.id } ?? 0) + 1)")
                        } footer: {
                            if flight.arrival <= flight.departure {
                                Text("Arrival must be after departure.")
                                    .foregroundStyle(.orange)
                            }
                        }
                    }

                    Section {
                        Button {
                            addFlight()
                        } label: {
                            Label("Add flight", systemImage: "plus")
                        }
                    } footer: {
                        Text("Enter times in your iPhone's time zone.")
                    }

                    Section("Layover") {
                        TextField("Hotel (optional)", text: $draft.hotel)
                    }
                }

                if existed {
                    Section {
                        Button("Clear this day", role: .destructive) {
                            model.setDay(nil, for: date)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(AppModel.format(date, "EEEE d MMMM"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.bold)
                        .disabled(invalidFlights)
                }
            }
        }
        .onAppear {
            if let existing = model.day(for: date) {
                draft = existing
                existed = true
            } else {
                draft = UserDay(type: .duty)
                addFlight()
            }
        }
    }

    private func codeField(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .multilineTextAlignment(.center)
            .font(.hanken(17, .heavy))
    }

    private func addFlight() {
        let start: Date
        let from: String
        if let last = draft.flights.last {
            start = last.arrival.addingTimeInterval(3600)
            from = last.to
        } else {
            start = AppModel.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
            from = model.profile.base
        }
        let to = draft.flights.last == nil ? "" : (draft.flights.first?.from ?? "")
        draft.flights.append(UserFlight(from: from, to: to, departure: start,
                                        arrival: start.addingTimeInterval(2 * 3600)))
    }

    private func save() {
        var day = draft
        day.note = day.note.trimmingCharacters(in: .whitespaces)
        day.hotel = day.hotel.trimmingCharacters(in: .whitespaces)
        if day.type == .duty {
            day.flights = day.flights.map { f in
                var f = f
                f.number = f.number.uppercased().replacingOccurrences(of: " ", with: "")
                f.from = Airports.clean(f.from)
                f.to = Airports.clean(f.to)
                return f
            }.sorted { $0.departure < $1.departure }
        } else {
            day.flights = []
            day.hotel = ""
        }
        model.setDay(day, for: date)
        dismiss()
    }
}
