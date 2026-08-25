//
//  AircraftRuleEvaluator.swift
//  UASready
//
//  Ported from domain/engine/rules/AircraftRuleEvaluator.kt
//

import Foundation

struct AircraftRuleEvaluator: CategoryRuleEvaluator {
    let category: AssessmentCategory = .aircraftLimits

    func evaluate(_ context: AssessmentContext) -> CategoryAssessment {
        let aircraft = context.aircraft
        let limits = aircraft.limitations

        guard let weather = context.weather else {
            return CategoryAssessment(
                category: category,
                status: .dataUnavailable,
                ruleResults: [],
                summary: "Cannot evaluate aircraft limitations without environmental telemetry"
            )
        }

        var rules: [RuleResult] = []

        // 1. Sustained Wind vs Aircraft Limit
        let windSpeed = weather.windSpeedMph
        let maxSustained = limits.maxSustainedWindSpeedMph
        if windSpeed > maxSustained {
            rules.append(RuleResult(
                ruleId: "AC-WIND-001", category: category, status: .noGo,
                title: "Sustained Wind Speed Exceeded",
                inputValueFormatted: String(format: "%.1f MPH", windSpeed),
                thresholdFormatted: String(format: "Max %.1f MPH (%@)", maxSustained, aircraft.displayName),
                explanation: String(format: "Current sustained wind speed (%.1f MPH) exceeds %@'s maximum operating limit of %.1f MPH.", windSpeed, aircraft.displayName, maxSustained),
                applicableAircraft: aircraft.displayName))
        } else if windSpeed >= maxSustained - 4.0 {
            rules.append(RuleResult(
                ruleId: "AC-WIND-002", category: category, status: .caution,
                title: "Sustained Wind Speed Near Limit",
                inputValueFormatted: String(format: "%.1f MPH", windSpeed),
                thresholdFormatted: String(format: "Max %.1f MPH (%@)", maxSustained, aircraft.displayName),
                explanation: String(format: "Current sustained wind (%.1f MPH) is approaching %@'s operational maximum (%.1f MPH). Expect rapid battery consumption and control margin reduction.", windSpeed, aircraft.displayName, maxSustained),
                applicableAircraft: aircraft.displayName))
        } else {
            rules.append(RuleResult(
                ruleId: "AC-WIND-003", category: category, status: .go,
                title: "Sustained Wind Speed",
                inputValueFormatted: String(format: "%.1f MPH", windSpeed),
                thresholdFormatted: String(format: "Max %.1f MPH", maxSustained),
                explanation: String(format: "Sustained wind speed (%.1f MPH) is within aircraft operating envelope.", windSpeed),
                applicableAircraft: aircraft.displayName))
        }

        // 2. Wind Gusts vs Aircraft Limit
        let windGust = weather.windGustMph
        let maxGust = limits.maxGustSpeedMph
        if windGust > maxGust {
            rules.append(RuleResult(
                ruleId: "AC-GUST-001", category: category, status: .noGo,
                title: "Wind Gusts Exceeded",
                inputValueFormatted: String(format: "%.1f MPH", windGust),
                thresholdFormatted: String(format: "Max %.1f MPH (%@)", maxGust, aircraft.displayName),
                explanation: String(format: "Observed wind gusts of %.1f MPH exceed %@'s maximum gust limit of %.1f MPH. Severe risk of loss of control or flyaway.", windGust, aircraft.displayName, maxGust),
                applicableAircraft: aircraft.displayName))
        } else if windGust >= maxGust - 5.0 {
            rules.append(RuleResult(
                ruleId: "AC-GUST-002", category: category, status: .caution,
                title: "Wind Gusts Approaching Limit",
                inputValueFormatted: String(format: "%.1f MPH", windGust),
                thresholdFormatted: String(format: "Max %.1f MPH (%@)", maxGust, aircraft.displayName),
                explanation: String(format: "Wind gusts (%.1f MPH) are approaching %@'s maximum operating wind speed (%.1f MPH).", windGust, aircraft.displayName, maxGust),
                applicableAircraft: aircraft.displayName))
        } else {
            rules.append(RuleResult(
                ruleId: "AC-GUST-003", category: category, status: .go,
                title: "Wind Gusts",
                inputValueFormatted: String(format: "%.1f MPH", windGust),
                thresholdFormatted: String(format: "Max %.1f MPH", maxGust),
                explanation: String(format: "Wind gusts (%.1f MPH) are well within aircraft limits.", windGust),
                applicableAircraft: aircraft.displayName))
        }

        // 3. Operating Temperature Range vs Aircraft Limits
        let temp = weather.temperatureF
        let minTemp = limits.minOperatingTempF
        let maxTemp = limits.maxOperatingTempF
        if temp < minTemp {
            rules.append(RuleResult(
                ruleId: "AC-TEMP-001", category: category, status: .noGo,
                title: "Temperature Below Minimum Operating Limit",
                inputValueFormatted: String(format: "%.1f°F", temp),
                thresholdFormatted: String(format: "Min %.1f°F (%@)", minTemp, aircraft.displayName),
                explanation: String(format: "Current temperature (%.1f°F) is below %@'s certified minimum operating temperature (%.1f°F). High risk of LiPo battery voltage collapse and structural embrittlement.", temp, aircraft.displayName, minTemp),
                applicableAircraft: aircraft.displayName))
        } else if temp > maxTemp {
            rules.append(RuleResult(
                ruleId: "AC-TEMP-002", category: category, status: .noGo,
                title: "Temperature Above Maximum Operating Limit",
                inputValueFormatted: String(format: "%.1f°F", temp),
                thresholdFormatted: String(format: "Max %.1f°F (%@)", maxTemp, aircraft.displayName),
                explanation: String(format: "Current temperature (%.1f°F) exceeds %@'s maximum operating temperature (%.1f°F). Severe risk of ESC thermal shutdown and battery overheating.", temp, aircraft.displayName, maxTemp),
                applicableAircraft: aircraft.displayName))
        } else if temp <= minTemp + 5.0 || temp >= maxTemp - 5.0 {
            rules.append(RuleResult(
                ruleId: "AC-TEMP-003", category: category, status: .caution,
                title: "Temperature Near Operational Boundary",
                inputValueFormatted: String(format: "%.1f°F", temp),
                thresholdFormatted: String(format: "%.1f°F to %.1f°F", minTemp, maxTemp),
                explanation: String(format: "Current temperature (%.1f°F) is near %@'s operating limits (%.1f°F to %.1f°F). Monitor battery temperatures continuously.", temp, aircraft.displayName, minTemp, maxTemp),
                applicableAircraft: aircraft.displayName))
        } else {
            rules.append(RuleResult(
                ruleId: "AC-TEMP-004", category: category, status: .go,
                title: "Operating Temperature",
                inputValueFormatted: String(format: "%.1f°F", temp),
                thresholdFormatted: String(format: "%.1f°F to %.1f°F", minTemp, maxTemp),
                explanation: String(format: "Ambient temperature (%.1f°F) is within nominal operating range.", temp),
                applicableAircraft: aircraft.displayName))
        }

        // 4. Precipitation Limitations
        let isPrecip = weather.precipitationProbabilityPercent > 30 || weather.precipitationRateInchesPerHour > 0.01 || weather.precipitationType != .none
        if isPrecip {
            if !limits.precipitationAllowed {
                rules.append(RuleResult(
                    ruleId: "AC-PRECIP-001", category: category, status: .noGo,
                    title: "Precipitation Prohibited for Aircraft",
                    inputValueFormatted: String(format: "%@ (%.2f in/hr)", weather.precipitationType.name, weather.precipitationRateInchesPerHour),
                    thresholdFormatted: "Zero Precipitation (IP rating: None)",
                    explanation: String(format: "%@ has no IP water-ingress protection. Flight in %@ is strictly prohibited by manufacturer.", aircraft.displayName, weather.precipitationType.name.lowercased()),
                    applicableAircraft: aircraft.displayName))
            } else {
                rules.append(RuleResult(
                    ruleId: "AC-PRECIP-002", category: category, status: .caution,
                    title: "Precipitation Operations Allowed",
                    inputValueFormatted: String(format: "%@ (%.2f in/hr)", weather.precipitationType.name, weather.precipitationRateInchesPerHour),
                    thresholdFormatted: String(format: "IP Rating: %@", limits.ipRating),
                    explanation: String(format: "%@ is rated %@ for wet weather operations. Ensure payload optical glass is kept clear.", aircraft.displayName, limits.ipRating),
                    applicableAircraft: aircraft.displayName))
            }
        } else {
            rules.append(RuleResult(
                ruleId: "AC-PRECIP-003", category: category, status: .go,
                title: "Precipitation Protection",
                inputValueFormatted: "Dry / No Precipitation",
                thresholdFormatted: "Nominal",
                explanation: "No precipitation detected.",
                applicableAircraft: aircraft.displayName))
        }

        // 5. Forecast Wind degradation across 120-minute flight window
        if let forecast = context.forecast, !forecast.intervals.isEmpty {
            let windowSampling = context.flightWindow.getSamplingIntervals()
            for sampleTime in windowSampling {
                guard let interval = forecast.intervals.min(by: { abs($0.timestampEpochMs - sampleTime) < abs($1.timestampEpochMs - sampleTime) }) else { continue }
                let offsetMin = (sampleTime - context.flightWindow.startEpochMs) / (60 * 1000)
                if interval.windGustMph > maxGust {
                    if offsetMin < 60 {
                        rules.append(RuleResult(
                            ruleId: "AC-FCST-GUST-001", category: category, status: .noGo,
                            title: "Forecast Gusts Exceed Limit (< 60m)",
                            inputValueFormatted: String(format: "%.1f MPH at +%dm", interval.windGustMph, offsetMin),
                            thresholdFormatted: String(format: "Max %.1f MPH (%@)", maxGust, aircraft.displayName),
                            explanation: String(format: "Forecast wind gusts of %.1f MPH exceed %@'s limit (%.1f MPH) at +%d min into the 0–60 min flight window. Immediate flight prohibited.", interval.windGustMph, aircraft.displayName, maxGust, offsetMin),
                            applicableAircraft: aircraft.displayName, isForecastDerived: true, forecastTimeOffsetMinutes: offsetMin))
                    } else {
                        rules.append(RuleResult(
                            ruleId: "AC-FCST-GUST-002", category: category, status: .caution,
                            title: "Forecast Gusts Exceed Limit in 60-120m Window",
                            inputValueFormatted: String(format: "%.1f MPH at +%dm", interval.windGustMph, offsetMin),
                            thresholdFormatted: String(format: "Max %.1f MPH (%@)", maxGust, aircraft.displayName),
                            explanation: String(format: "Forecast gusts increase to %.1f MPH at +%d min (60–120 min window). Short flight under 60 minutes permitted; ensure return to base before deterioration.", interval.windGustMph, offsetMin),
                            applicableAircraft: aircraft.displayName, isForecastDerived: true, forecastTimeOffsetMinutes: offsetMin))
                    }
                } else if interval.windGustMph >= maxGust - 5.0 {
                    rules.append(RuleResult(
                        ruleId: "AC-FCST-GUST-003", category: category, status: .caution,
                        title: "Forecast Wind Gusts Approaching Limit",
                        inputValueFormatted: String(format: "%.1f MPH at +%dm", interval.windGustMph, offsetMin),
                        thresholdFormatted: String(format: "Max %.1f MPH (%@)", maxGust, aircraft.displayName),
                        explanation: String(format: "Forecast gusts reach %.1f MPH at +%d min, approaching %@'s limit.", interval.windGustMph, offsetMin, aircraft.displayName),
                        applicableAircraft: aircraft.displayName, isForecastDerived: true, forecastTimeOffsetMinutes: offsetMin))
                }
            }
        }

        let worstStatus = rules.max { $0.status.priority < $1.status.priority }?.status ?? .go
        let summary: String
        switch worstStatus {
        case .noGo: summary = "Environmental conditions exceed aircraft operational envelope"
        case .caution: summary = "Operating near aircraft environmental limitations"
        case .go: summary = "All parameters are within aircraft operational limitations"
        case .dataUnavailable: summary = "Missing aircraft limit comparison data"
        }

        return CategoryAssessment(category: category, status: worstStatus, ruleResults: rules, summary: summary)
    }
}
