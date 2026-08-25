//
//  FleetPickerView.swift
//  UASready
//
//  Searchable fleet selector grouped by manufacturer, with custom profile
//  creation ported from ui/screens/AircraftScreen.kt ("BUILD CUSTOM").
//

import SwiftUI

struct FleetPickerView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var showBuilder = false

    private var filtered: [Aircraft] {
        guard !search.isEmpty else { return model.allAircraft }
        return model.allAircraft.filter {
            $0.displayName.localizedCaseInsensitiveContains(search) ||
            $0.manufacturer.localizedCaseInsensitiveContains(search)
        }
    }

    private var customProfiles: [Aircraft] { filtered.filter { $0.isCustom } }

    private var manufacturers: [String] {
        var seen = Set<String>()
        return filtered.filter { !$0.isCustom }
            .compactMap { seen.insert($0.manufacturer).inserted ? $0.manufacturer : nil }
    }

    var body: some View {
        List {
            if !customProfiles.isEmpty {
                Section("Custom Profiles") {
                    ForEach(customProfiles) { aircraft in
                        row(aircraft)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    model.deleteCustomAircraft(id: aircraft.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
            }
            ForEach(manufacturers, id: \.self) { maker in
                Section(maker) {
                    ForEach(filtered.filter { $0.manufacturer == maker && !$0.isCustom }) { aircraft in
                        row(aircraft)
                    }
                }
            }
        }
        .navigationTitle("Select Aircraft")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Search fleet")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showBuilder = true
                } label: {
                    Label("Build Custom", systemImage: "plus.circle.fill")
                }
            }
        }
        .sheet(isPresented: $showBuilder) {
            CustomAircraftBuilderSheet(model: model)
                .presentationDetents([.large])
        }
    }

    private func row(_ aircraft: Aircraft) -> some View {
        Button {
            model.selectAircraft(id: aircraft.id)
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(aircraft.displayName)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        if aircraft.isCustom {
                            Text("CUSTOM")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.blue, in: Capsule())
                        }
                    }
                    Text(limitsSummary(aircraft.limitations))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if aircraft.id == model.selectedAircraft.id {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.tint)
                }
            }
        }
    }

    private func limitsSummary(_ l: AircraftLimitations) -> String {
        String(format: "Wind %.0f / Gust %.0f mph • %.0f–%.0f°F • %@",
               l.maxSustainedWindSpeedMph, l.maxGustSpeedMph,
               l.minOperatingTempF, l.maxOperatingTempF, l.ipRating)
    }
}

/// Builds a custom profile derived from the currently selected aircraft
/// (inherits its remaining limitations), matching the Android builder dialog.
private struct CustomAircraftBuilderSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var maxWind = ""
    @State private var maxGust = ""
    @State private var minTemp = ""
    @State private var maxTemp = ""
    @State private var precipAllowed = false

    private var base: Aircraft { model.selectedAircraft }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Based On", value: base.displayName)
                        .font(.subheadline)
                    Text("Unspecified limits (altitude, satellites, Kp tolerance, night capability) are inherited from the base profile.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("Profile") {
                    TextField("Profile / Unit Name", text: $name)
                }
                Section("Environmental Limits") {
                    limitField("Max Sustained Wind (MPH)", text: $maxWind,
                               placeholder: base.limitations.maxSustainedWindSpeedMph)
                    limitField("Max Wind Gust (MPH)", text: $maxGust,
                               placeholder: base.limitations.maxGustSpeedMph)
                    limitField("Min Operating Temp (°F)", text: $minTemp,
                               placeholder: base.limitations.minOperatingTempF)
                    limitField("Max Operating Temp (°F)", text: $maxTemp,
                               placeholder: base.limitations.maxOperatingTempF)
                    Toggle("Precipitation Allowed", isOn: $precipAllowed)
                }
            }
            .navigationTitle("Custom Aircraft Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save to Fleet") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { precipAllowed = base.limitations.precipitationAllowed }
        }
    }

    private func limitField(_ label: String, text: Binding<String>, placeholder: Double) -> some View {
        LabeledContent(label) {
            TextField(String(format: "%.1f", placeholder), text: text)
                .keyboardType(.numbersAndPunctuation)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
        }
        .font(.subheadline)
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        var limits = base.limitations
        limits.maxSustainedWindSpeedMph = Double(maxWind) ?? base.limitations.maxSustainedWindSpeedMph
        limits.maxGustSpeedMph = Double(maxGust) ?? base.limitations.maxGustSpeedMph
        limits.minOperatingTempF = Double(minTemp) ?? base.limitations.minOperatingTempF
        limits.maxOperatingTempF = Double(maxTemp) ?? base.limitations.maxOperatingTempF
        limits.precipitationAllowed = precipAllowed

        let custom = Aircraft(
            id: "custom_\(nowMs())",
            manufacturer: base.manufacturer,
            model: trimmedName,
            displayName: trimmedName,
            isCustom: true,
            basePresetId: base.id,
            limitations: limits)
        model.saveCustomAircraft(custom)
        dismiss()
    }
}
