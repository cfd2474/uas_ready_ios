//
//  FlightTimelineView.swift
//  UASready
//
//  Ported from ui/screens/FlightTimelineScreen.kt — 30-minute interval safety
//  projections across the planned flight window, plus a window editor.
//

import SwiftUI

struct FlightTimelineView: View {
    @Bindable var model: AppModel
    @State private var showWindowEditor = false

    private var samplingTimes: [Int64] {
        model.flightWindow.getSamplingIntervals(intervalMinutes: 30)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    windowHeaderCard

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Interval Safety Projections")
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(samplingTimes, id: \.self) { sampleTime in
                            intervalRow(sampleTime: sampleTime)
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Flight Timeline")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showWindowEditor = true
                    } label: {
                        Label("Edit Window", systemImage: "clock.arrow.2.circlepath")
                    }
                }
            }
            .sheet(isPresented: $showWindowEditor) {
                FlightWindowEditorSheet(model: model)
                    .presentationDetents([.medium])
            }
        }
    }

    // MARK: - Header

    private var windowHeaderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("PLANNED WINDOW", systemImage: "clock.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text("\(model.flightWindow.durationMinutes) min")
                    .font(.subheadline.bold())
                    .foregroundStyle(.tint)
            }
            Text("\(model.flightWindow.startEpochMs.asClockTime()) — \(model.flightWindow.endEpochMs.asClockTime())")
                .font(.largeTitle.bold())
            Text("Condition evaluations are performed across continuous 30-minute intervals throughout this planned duration.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Interval rows

    /// Forecast-derived rules attributable to an interval offset (within ±30 min).
    private func forecastRules(atOffsetMinutes offsetMin: Int64) -> [RuleResult] {
        guard let allRules = model.assessmentResult?.allRuleResults else { return [] }
        var matched: [RuleResult] = []
        for rule in allRules {
            guard rule.isForecastDerived, let ruleOffset = rule.forecastTimeOffsetMinutes else { continue }
            if abs(ruleOffset - offsetMin) <= 30 {
                matched.append(rule)
            }
        }
        return matched
    }

    private func intervalRow(sampleTime: Int64) -> some View {
        let offsetMin: Int64 = (sampleTime - model.flightWindow.startEpochMs) / (60 * 1000)
        let forecastRules: [RuleResult] = forecastRules(atOffsetMinutes: offsetMin)
        let worstStatus: AssessmentStatus = forecastRules.max { $0.status.priority < $1.status.priority }?.status
            ?? model.assessmentResult?.overallStatus ?? .go

        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(sampleTime.asClockTime())
                    .font(.title3.bold())
                Text(offsetMin == 0 ? "Launch (T+0)" : "T+\(offsetMin)m")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            .frame(width: 76, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(forecastRules.first?.title ?? "Nominal Atmospheric Stability")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text(forecastRules.first?.inputValueFormatted ?? "Wind & Gusts Within Aircraft Limits")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            HStack(spacing: 5) {
                Circle().fill(worstStatus.color).frame(width: 7, height: 7)
                Text(worstStatus.shortLabel)
                    .font(.caption2.bold())
                    .foregroundStyle(worstStatus.color)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(worstStatus.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Edits the planned flight window (start + duration) and re-runs the assessment.
private struct FlightWindowEditorSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var startDate = Date()
    @State private var durationMinutes = 120

    private let durations = [30, 60, 90, 120, 180, 240]

    var body: some View {
        NavigationStack {
            Form {
                Section("Launch Time") {
                    DatePicker("Start", selection: $startDate, in: Date()...,
                               displayedComponents: [.date, .hourAndMinute])
                }
                Section("Duration") {
                    Picker("Duration", selection: $durationMinutes) {
                        ForEach(durations, id: \.self) { minutes in
                            Text(minutes >= 60
                                 ? String(format: "%g hr", Double(minutes) / 60.0)
                                 : "\(minutes) min")
                                .tag(minutes)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Text("The safety engine re-evaluates all forecast rules across the new window in 30-minute intervals.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Flight Window")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        let startMs = Int64(startDate.timeIntervalSince1970 * 1000)
                        let endMs = startMs + Int64(durationMinutes) * 60 * 1000
                        model.updateFlightWindow(startMs: startMs, endMs: endMs)
                        dismiss()
                    }
                }
            }
            .onAppear {
                startDate = Date(timeIntervalSince1970: Double(model.flightWindow.startEpochMs) / 1000.0)
                durationMinutes = durations.min {
                    abs($0 - Int(model.flightWindow.durationMinutes)) < abs($1 - Int(model.flightWindow.durationMinutes))
                } ?? 120
            }
        }
    }
}

#Preview {
    let model = AppModel()
    // Mock a window with degrading forecast gusts so interval badges vary.
    let now = nowMs()
    let window = FlightWindow(startEpochMs: now, endEpochMs: now + 2 * 60 * 60 * 1000)
    let wx = WeatherObservation(
        temperatureF: 72, apparentTemperatureF: 72, windSpeedMph: 8, windGustMph: 12,
        windDirectionDegrees: 270, visibilityStatuteMiles: 10, cloudCoverPercent: 10,
        cloudCeilingFt: nil, precipitationProbabilityPercent: 0,
        precipitationRateInchesPerHour: 0, precipitationType: .none,
        relativeHumidityPercent: 40, pressureInHg: 29.9,
        conditionsDescription: "Clear Sky", timestampEpochMs: now)
    let intervals = (0..<5).map { i in
        HourlyForecastInterval(
            timestampEpochMs: now + Int64(i) * 30 * 60 * 1000,
            temperatureF: 72, windSpeedMph: 8 + Double(i) * 5,
            windGustMph: 12 + Double(i) * 8, windDirectionDegrees: 270,
            visibilityStatuteMiles: 10, cloudCeilingFt: nil,
            precipitationProbabilityPercent: 0, precipitationRateInchesPerHour: 0,
            conditionsDescription: "Windy")
    }
    let sun = SunData(civilDawnEpochMs: now - 3*3600*1000, sunriseEpochMs: now - 2*3600*1000,
                      sunsetEpochMs: now + 6*3600*1000, civilDuskEpochMs: now + 7*3600*1000,
                      isDaylight: true, daylightRemainingMinutes: 360)
    let space = SpaceWeather(currentKpIndex: 2, forecastMaxKpIndex: 2,
                             geomagneticStormScale: .none, gnssRiskLevel: .low, timestampEpochMs: now)
    let context = AssessmentContext(
        aircraft: .getDefault(), pilot: Pilot(), weather: wx,
        forecast: WeatherForecast(intervals: intervals, generatedAtEpochMs: now),
        spaceWeather: space, airspace: AirspaceInfo(), sunData: sun,
        flightWindow: window, location: .defaultLocation())
    model.flightWindow = window
    model.assessmentResult = AssessmentEngine().assess(context)
    return FlightTimelineView(model: model)
}
