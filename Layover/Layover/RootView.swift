import SwiftUI
import Combine

struct RootView: View {
    @Environment(AppModel.self) private var model

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    // Light only for now; a Settings tab will offer the dark theme later.
    private let effectiveTheme: AppTheme = .light

    var body: some View {
        @Bindable var model = model
        let palette = Palette.of(effectiveTheme)
        ZStack {
            palette.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar()
                ZStack(alignment: .bottom) {
                    ScrollView(showsIndicators: false) {
                        tabContent
                            .padding(.horizontal, 20)
                            .padding(.bottom, 120)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fadeInRise()
                            .id(model.tab)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    Dock()
                }
            }
        }
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .environment(\.palette, palette)
        .preferredColorScheme(.light)
        .onReceive(timer) { _ in
            model.tick()
        }
        .fullScreenCover(isPresented: Binding(get: { !model.profile.isComplete }, set: { _ in })) {
            OnboardingView()
                .environment(model)
                .environment(\.palette, palette)
                .tint(palette.accent)
        }
        .sheet(isPresented: $model.showingProfile) {
            ProfileSheet()
                .environment(model)
                .tint(palette.accent)
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch model.tab {
        case .today: TodayView()
        case .roster: RosterView()
        case .city: CityView()
        case .kit: KitView()
        case .atlas: AtlasView()
        }
    }
}

// MARK: - Top bar

private struct TopBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        HStack(spacing: 10) {
            (Text("Layover") + Text(".").foregroundStyle(p.accent))
                .font(.hanken(17, .heavy))
                .tracking(-0.17)
            Spacer()
            Text("\(model.localClock) GMT")
                .font(.hanken(12, .semibold))
                .monospacedDigit()
                .foregroundStyle(p.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }
}

// MARK: - Dock

private struct Dock: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    model.tab = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 17, weight: .medium))
                        Text(tab.rawValue)
                            .font(.hanken(10.5, .bold))
                            .tracking(0.21)
                    }
                    .padding(EdgeInsets(top: 8, leading: 13, bottom: 7, trailing: 13))
                    .foregroundStyle(model.tab == tab ? p.accentText : p.secondary)
                    .background(model.tab == tab ? p.accentSoft : .clear,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressScale(0.94))
                .frame(maxWidth: .infinity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.tab)
        .padding(.top, 6)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(p.dock)
            }
            .overlay(alignment: .top) { Hairline() }
            .ignoresSafeArea(edges: .bottom)
        }
    }
}
