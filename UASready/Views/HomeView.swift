//
//  HomeView.swift
//  UASready
//
//  Flight readiness dashboard: verdict, telemetry summary, and category breakdown.
//

import SwiftUI

struct HomeView: View {
    @Bindable var model: AppModel

    // Adaptive grid: two columns on compact width, more on iPad.
    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    verdictSection
                    locationCard
                    aircraftCard
                    telemetryGrid
                    categorySection
                }
                .padding(16)
            }
            .navigationTitle("Flight Readiness")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await model.fetchLiveData() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(model.isLiveLoading)
                }
            }
            .task {
                if model.assessmentResult == nil {
                    await model.fetchLiveData()
                }
            }
            .refreshable {
                await model.fetchLiveData()
            }
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var verdictSection: some View {
        if let result = model.assessmentResult {
            VStack(spacing: 12) {
                StatusBanner(status: result.overallStatus, headline: result.primaryHeadline)
                if !result.primaryReasons.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(result.primaryReasons.prefix(5).enumerated()), id: \.offset) { _, reason in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "chevron.right.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(result.overallStatus.color)
                                Text(reason)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else if model.isLiveLoading {
            VStack(spacing: 12) {
                ProgressView()
                Text("Acquiring live telemetry…")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 140)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private var locationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "location.fill").foregroundStyle(.tint)
                Text(model.currentLocation.displayName).font(.headline)
                Spacer(minLength: 0)
                if model.isLiveLoading { ProgressView().controlSize(.small) }
            }
            Text(model.currentLocation.formattedCoordinates)
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Label(String(format: "%.0f ft MSL", model.currentLocation.elevationFt), systemImage: "mountain.2.fill")
                Label(model.currentLocation.ctafDisplay, systemImage: "dot.radiowaves.left.and.right")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            if let error = model.liveErrorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2).foregroundStyle(.orange)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }

    private var aircraftCard: some View {
        NavigationLink {
            FleetPickerView(model: model)
        } label: {
            HStack(spacing: 14) {
                QuadcopterTopShape()
                    .frame(width: 28, height: 28)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.selectedAircraft.displayName).font(.subheadline.weight(.semibold))
                    Text(model.currentPilot.activeAuthority.displayName)
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var telemetryGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            if let wx = model.weatherObservation {
                MetricSummaryCard(
                    title: "WIND",
                    value: String(format: "%.0f / %.0f mph", wx.windSpeedMph, wx.windGustMph),
                    subtitle: "Sustained / Gust",
                    systemImage: "wind",
                    status: ruleStatus(prefixes: ["WX-WIND", "WX-GUST", "AC-WIND", "AC-GUST", "AC-FCST-GUST"]))
                MetricSummaryCard(
                    title: "TEMP",
                    value: String(format: "%.0f°F", wx.temperatureF),
                    subtitle: wx.conditionsDescription,
                    systemImage: "thermometer.medium",
                    status: ruleStatus(prefixes: ["WX-TEMP", "AC-TEMP"]))
                MetricSummaryCard(
                    title: "VISIBILITY",
                    value: String(format: "%.1f SM", wx.visibilityStatuteMiles),
                    subtitle: "Flight visibility",
                    systemImage: "eye.fill",
                    status: ruleStatus(prefixes: ["WX-VIS", "WX-FCST-VIS"]))
            }
            if let space = model.spaceWeather, let gnss = model.estimatedGnss {
                MetricSummaryCard(
                    title: "GNSS / KP",
                    value: "\(gnss.lockedSatellitesCount) sats",
                    subtitle: String(format: "Kp %.1f • HDOP %.1f", space.currentKpIndex, gnss.estimatedHdop),
                    systemImage: "antenna.radiowaves.left.and.right",
                    status: ruleStatus(prefixes: ["SP-"]))
            }
            if let terrain = model.terrainProfile {
                MetricSummaryCard(
                    title: "TERRAIN",
                    value: terrain.terrainClassification,
                    subtitle: String(format: "Max ridge mask %.1f° @ %03d° • %d%% occlusion",
                                     terrain.maxObstructionDeg, terrain.worstObstructionAzimuth,
                                     terrain.terrainOcclusionPercent),
                    systemImage: "mountain.2.fill",
                    status: ruleStatus(prefixes: ["SP-GNSS"]))
            }
            if let sun = model.sunData {
                MetricSummaryCard(
                    title: "DAYLIGHT",
                    value: "\(sun.sunsetEpochMs.asClockTime())",
                    subtitle: "Sunset • \(sun.daylightRemainingMinutes) min left",
                    systemImage: "sun.horizon.fill",
                    status: categoryStatus(.daylight))
            }
            if let airspace = model.airspaceInfo {
                MetricSummaryCard(
                    title: "AIRSPACE",
                    value: airspaceLabel(airspace.primaryClass),
                    subtitle: airspace.controlledAirspaceAuthorizationRequired ? "LAANC required" : "No authorization required",
                    systemImage: "map.fill",
                    status: categoryStatus(.airspace))
            }
        }
    }

    @ViewBuilder
    private var categorySection: some View {
        if let result = model.assessmentResult {
            VStack(alignment: .leading, spacing: 8) {
                Text("Rule Categories")
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 0) {
                    ForEach(Array(result.categoryAssessments.enumerated()), id: \.element.id) { index, cat in
                        NavigationLink {
                            CategoryDetailView(assessment: cat)
                        } label: {
                            CategoryRow(assessment: cat)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                        if index < result.categoryAssessments.count - 1 {
                            Divider().padding(.leading, 60)
                        }
                    }
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    // MARK: - Helpers

    private func categoryStatus(_ category: AssessmentCategory) -> AssessmentStatus? {
        model.assessmentResult?.categoryAssessments.first { $0.category == category }?.status
    }

    /// Worst status among only the rules matching the given rule-ID prefixes,
    /// so each metric card flags independently of unrelated rules in its category.
    private func ruleStatus(prefixes: [String]) -> AssessmentStatus? {
        guard let allRules = model.assessmentResult?.allRuleResults else { return nil }
        let matching = allRules.filter { rule in
            prefixes.contains { rule.ruleId.hasPrefix($0) }
        }
        return matching.max { $0.status.priority < $1.status.priority }?.status
    }

    private func airspaceLabel(_ cls: AirspaceClass) -> String {
        switch cls {
        case .classB: return "Class B"
        case .classC: return "Class C"
        case .classD: return "Class D"
        case .classESurface: return "Class E Sfc"
        case .classE: return "Class E"
        case .classG: return "Class G"
        case .specialUse: return "SUA"
        }
    }
}
