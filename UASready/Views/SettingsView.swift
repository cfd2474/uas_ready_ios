//
//  SettingsView.swift
//  UASready
//
//  Ported from ui/screens/SettingsScreen.kt — pilot operating authority
//  and theme/appearance configuration.
//

import SwiftUI

/// Pilot-in-command responsibility disclaimer, shown during onboarding and in Settings.
enum SafetyDisclaimer {
    static let text = "UASReady is a decision-support aid only. It does not replace the remote pilot in command's responsibility to comply with 14 CFR Part 107, verify NOTAMs and TFRs through official FAA channels, independently assess conditions, and exercise final go/no-go judgment. Telemetry and assessments may be incomplete, delayed, or inaccurate."
}

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(PilotAuthorityType.allCases, id: \.self) { authority in
                        Button {
                            model.setPilotAuthority(authority)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: model.currentPilot.activeAuthority == authority
                                      ? "largecircle.fill.circle" : "circle")
                                    .foregroundStyle(.tint)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(authority.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(authority.authorityDescription)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Pilot Operating Authority")
                } footer: {
                    Text("Changing authority immediately re-runs the flight readiness assessment.")
                }

                Section("Theme & Appearance") {
                    Picker("Display Theme", selection: Binding(
                        get: { model.themeMode },
                        set: { model.setThemeMode($0) }
                    )) {
                        ForEach(AppThemeMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section("Safety Disclaimer") {
                    Text(SafetyDisclaimer.text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("About") {
                    LabeledContent("App", value: "UASReady")
                    LabeledContent("Version", value: appVersion)
                    LabeledContent("Safety Engine", value: "100% Deterministic")
                    LabeledContent("Data Sources", value: "Open-Meteo · NOAA SWPC · FAA")
                    Text("Weather data by Open-Meteo.com (CC BY 4.0). Space weather by NOAA SWPC. Airspace boundaries via FAA aeronautical data services.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}

#Preview {
    SettingsView(model: AppModel())
}
