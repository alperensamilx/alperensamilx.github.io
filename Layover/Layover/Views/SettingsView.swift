import SwiftUI

// MARK: - Settings (opened from the gear in the top bar)

struct SettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClearRoster = false
    @State private var confirmReset = false

    private enum ThemeChoice: String, CaseIterable, Identifiable {
        case system = "System", light = "Light", dark = "Dark"
        var id: String { rawValue }
    }

    private var themeChoice: Binding<ThemeChoice> {
        Binding {
            switch model.themeOverride {
            case .none: .system
            case .light: .light
            case .dark: .dark
            }
        } set: { choice in
            switch choice {
            case .system: model.themeOverride = nil
            case .light: model.themeOverride = .light
            case .dark: model.themeOverride = .dark
            }
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: themeChoice) {
                        ForEach(ThemeChoice.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Profile") {
                    LabeledContent("Name", value: model.profile.name)
                    LabeledContent("Role", value: model.profile.role == .cabin ? "Cabin crew" : "Cockpit")
                    LabeledContent("Home base", value: model.profile.base)
                    Button("Edit profile") {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.showingProfile = true }
                    }
                }

                Section {
                    Button("Clear roster", role: .destructive) { confirmClearRoster = true }
                    Button("Reset everything", role: .destructive) { confirmReset = true }
                } header: {
                    Text("Data")
                } footer: {
                    Text("Clear roster removes all duties and flights. Reset everything also removes your profile, kit and Atlas places.")
                }

                Section {
                    LabeledContent("Version", value: version)
                    Text("Everything you enter stays on this iPhone. Nothing is sent to a server.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("About")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.bold)
                }
            }
            .confirmationDialog("Clear the whole roster?", isPresented: $confirmClearRoster, titleVisibility: .visible) {
                Button("Clear roster", role: .destructive) { model.clearRoster() }
            } message: {
                Text("All duties and flights are deleted. You can upload the roster PDF again.")
            }
            .confirmationDialog("Reset everything?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset everything", role: .destructive) {
                    dismiss()
                    model.resetAll()
                }
            } message: {
                Text("Profile, roster, kit and places are deleted from this iPhone. This cannot be undone.")
            }
        }
    }
}
