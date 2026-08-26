//
//  RootView.swift
//  UASready
//
//  Top-level router: two-step first-run setup (aircraft, then pilot authority),
//  then the main tabbed dashboard. Mirrors the Android first-launch flow.
//

import SwiftUI

struct RootView: View {
    @State private var model = AppModel()
    @State private var showSplash = true

    var body: some View {
        Group {
            if showSplash {
                SplashView()
                    .task {
                        try? await Task.sleep(for: .seconds(1.5))
                        withAnimation(.easeOut(duration: 0.4)) {
                            showSplash = false
                        }
                    }
            } else if model.isAircraftSelectionPending {
                FirstTimeAircraftSetupView(model: model)
            } else if model.isPilotSelectionPending {
                PilotSelectionView(model: model)
            } else {
                TabView {
                    Tab("Readiness", systemImage: "checkmark.seal.fill") {
                        HomeView(model: model)
                    }
                    Tab("Map", systemImage: "map.fill") {
                        MapScreenView(model: model)
                    }
                    Tab("Timeline", systemImage: "clock.fill") {
                        FlightTimelineView(model: model)
                    }
                    Tab("Reference", systemImage: "checklist") {
                        ReferenceView()
                    }
                    Tab("Settings", systemImage: "gearshape.fill") {
                        SettingsView(model: model)
                    }
                }
            }
        }
        .preferredColorScheme(model.themeMode.colorScheme)
    }
}

/// In-app splash shown for 1.5 seconds after launch. Matches the system launch screen
/// (LaunchIcon on LaunchBackground) exactly, so the hand-off is seamless.
struct SplashView: View {
    var body: some View {
        ZStack {
            Color("LaunchBackground")
                .ignoresSafeArea()
            Image("LaunchIcon")
        }
        .transition(.opacity)
    }
}

/// First-run step 1 of 2: select the primary fleet airframe.
/// Ported from Android's FirstTimeFleetSetupDialog (manufacturer filter + search + explicit confirm).
struct FirstTimeAircraftSetupView: View {
    let model: AppModel

    @State private var selectedId: String
    @State private var search = ""
    @State private var manufacturerFilter = "All Manufacturers"

    private let manufacturerOptions = ["All Manufacturers", "DJI", "Autel Robotics", "Skydio", "Parrot", "Custom Profiles"]

    init(model: AppModel) {
        self.model = model
        _selectedId = State(initialValue: model.selectedAircraft.id)
    }

    private var filtered: [Aircraft] {
        model.allAircraft.filter { craft in
            let matchesManufacturer: Bool
            switch manufacturerFilter {
            case "All Manufacturers": matchesManufacturer = true
            case "Custom Profiles": matchesManufacturer = craft.isCustom
            default: matchesManufacturer = craft.manufacturer.localizedCaseInsensitiveContains(manufacturerFilter)
            }
            let matchesSearch = search.isEmpty ||
                craft.displayName.localizedCaseInsensitiveContains(search) ||
                craft.model.localizedCaseInsensitiveContains(search)
            return matchesManufacturer && matchesSearch
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { aircraft in
                Button {
                    selectedId = aircraft.id
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(aircraft.displayName)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(String(format: "Wind %.0f / Gust %.0f mph • %.0f–%.0f°F • %@",
                                        aircraft.limitations.maxSustainedWindSpeedMph,
                                        aircraft.limitations.maxGustSpeedMph,
                                        aircraft.limitations.minOperatingTempF,
                                        aircraft.limitations.maxOperatingTempF,
                                        aircraft.limitations.ipRating))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: aircraft.id == selectedId ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(aircraft.id == selectedId ? Color.accentColor : Color.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
            .searchable(text: $search, prompt: "Filter craft name")
            .navigationTitle("Select Aircraft")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Manufacturer", selection: $manufacturerFilter) {
                            ForEach(manufacturerOptions, id: \.self) { Text($0).tag($0) }
                        }
                    } label: {
                        Label("Manufacturer", systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 4) {
                    Label("First-Time Setup: Select Aircraft", systemImage: "airplane.departure")
                        .font(.subheadline.bold())
                    Text("Step 1 of 2: Configure primary fleet airframe")
                        .font(.caption)
                        .foregroundStyle(.tint)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(.bar)
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    model.confirmFirstTimeAircraft(id: selectedId)
                } label: {
                    Text("Confirm Aircraft")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(16)
                .background(.bar)
            }
        }
    }
}

/// First-run step 2 of 2: choose operating authority (drives daylight/night rules).
struct PilotSelectionView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            VStack(spacing: 10) {
                Image(systemName: "airplane.departure")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                Text("UASReady")
                    .font(.largeTitle.bold())
                Text("Deterministic Preflight Safety Engine")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Select Operating Authority")
                    .font(.headline)
                Text("Step 2 of 2: This determines whether night operations are permitted.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 14) {
                ForEach(PilotAuthorityType.allCases, id: \.self) { authority in
                    Button {
                        model.setPilotAuthority(authority)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(authority.displayName)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(authority.authorityDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(SafetyDisclaimer.text)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
        }
        .padding(24)
    }
}

#Preview("Aircraft Setup") {
    FirstTimeAircraftSetupView(model: AppModel())
}
