//
//  WeatherRuleEvaluator.swift
//  UASready
//
//  Ported from domain/engine/rules/WeatherRuleEvaluator.kt
//

import Foundation

struct WeatherRuleEvaluator: CategoryRuleEvaluator {
    let category: AssessmentCategory = .weather

    func evaluate(_ context: AssessmentContext) -> CategoryAssessment {
        guard let weather = context.weather else {
            return CategoryAssessment(
                category: category,
                status: .dataUnavailable,
                ruleResults: [RuleResult(
                    ruleId: "WX-MISSING", category: category, status: .dataUnavailable,
                    title: "Live Weather Unavailable",
                    inputValueFormatted: "No Data",
                    thresholdFormatted: "Live Connection Required",
                    explanation: "Live weather telemetry could not be retrieved. Flight assessment cannot be certified safe.")],
                summary: "Missing live meteorological telemetry"
            )
        }

        var rules: [RuleResult] = []
        let aircraft = context.aircraft

        // 1. Visibility Rule (Part 107 requires >= 3 Statute Miles)
        let vis = weather.visibilityStatuteMiles
        if vis < 3.0 {
            rules.append(RuleResult(
                ruleId: "WX-VIS-001", category: category, status: .noGo,
                title: "Flight Visibility (Below Minimum)",
                inputValueFormatted: String(format: "%.1f SM", vis),
                thresholdFormatted: ">= 3.0 SM (14 CFR § 107.51(c))",
                explanation: String(format: "Current flight visibility of %.1f SM is below the 3.0 statute mile statutory minimum for sUAS operations.", vis)))
        } else if vis < 4.0 {
            rules.append(RuleResult(
                ruleId: "WX-VIS-002", category: category, status: .caution,
                title: "Flight Visibility (Marginal)",
                inputValueFormatted: String(format: "%.1f SM", vis),
                thresholdFormatted: ">= 4.0 SM recommended",
                explanation: String(format: "Marginal visibility of %.1f SM. Visual Observer and heightened manned-aircraft scan required.", vis)))
        } else {
            rules.append(RuleResult(
                ruleId: "WX-VIS-003", category: category, status: .go,
                title: "Flight Visibility",
                inputValueFormatted: String(format: "%.1f SM", vis),
                thresholdFormatted: ">= 3.0 SM",
                explanation: String(format: "Visibility (%.1f SM) satisfies operational minimums.", vis)))
        }

        // 2. Cloud Ceiling Clearance Rule (500 ft below clouds)
        let ceiling = weather.cloudCeilingFt
        let plannedAlt = context.plannedAltitudeAglFt
        let minRequiredCeiling = plannedAlt + 500.0
        if let ceiling = ceiling {
            if ceiling < minRequiredCeiling {
                rules.append(RuleResult(
                    ruleId: "WX-CEIL-001", category: category, status: .noGo,
                    title: "Cloud Ceiling Clearance",
                    inputValueFormatted: String(format: "%.0f ft AGL", ceiling),
                    thresholdFormatted: String(format: ">= %.0f ft AGL (500 ft above planned %.0f ft flight)", minRequiredCeiling, plannedAlt),
                    explanation: String(format: "Cloud ceiling of %.0f ft AGL violates the required 500 ft vertical cloud clearance for a %.0f ft AGL flight.", ceiling, plannedAlt)))
            } else if ceiling < minRequiredCeiling + 400.0 {
                rules.append(RuleResult(
                    ruleId: "WX-CEIL-002", category: category, status: .caution,
                    title: "Low Cloud Ceiling",
                    inputValueFormatted: String(format: "%.0f ft AGL", ceiling),
                    thresholdFormatted: String(format: "> %.0f ft AGL", minRequiredCeiling + 400.0),
                    explanation: String(format: "Cloud ceiling (%.0f ft AGL) is near the regulatory 500 ft buffer above planned operating altitude.", ceiling)))
            } else {
                rules.append(RuleResult(
                    ruleId: "WX-CEIL-003", category: category, status: .go,
                    title: "Cloud Ceiling",
                    inputValueFormatted: String(format: "%.0f ft AGL", ceiling),
                    thresholdFormatted: String(format: ">= %.0f ft AGL", minRequiredCeiling),
                    explanation: String(format: "Cloud ceiling (%.0f ft AGL) provides ample clearance above operating altitude.", ceiling)))
            }
        } else {
            rules.append(RuleResult(
                ruleId: "WX-CEIL-004", category: category, status: .go,
                title: "Cloud Ceiling",
                inputValueFormatted: "Clear / Unlimited",
                thresholdFormatted: ">= 500 ft above flight",
                explanation: "No restrictive cloud ceiling detected."))
        }

        // 3. Thunderstorm & Severe Convective Weather Rule
        let tstormProb = weather.thunderstormProbabilityPercent
        if weather.precipitationType == .thunderstorm || tstormProb >= 50 {
            rules.append(RuleResult(
                ruleId: "WX-STM-001", category: category, status: .noGo,
                title: "Thunderstorm / Severe Convective Activity",
                inputValueFormatted: weather.precipitationType == .thunderstorm ? "Active Thunderstorm" : "\(tstormProb)% Probability",
                thresholdFormatted: "< 25% Probability",
                explanation: "Active or imminent thunderstorm activity in operational zone. Extreme risk of severe downdrafts, microbursts, and lightning."))
        } else if tstormProb >= 25 {
            rules.append(RuleResult(
                ruleId: "WX-STM-002", category: category, status: .caution,
                title: "Convective Activity Risk",
                inputValueFormatted: "\(tstormProb)% Probability",
                thresholdFormatted: "< 25% Probability",
                explanation: "Elevated probability of thunderstorm formation during flight operations."))
        } else {
            rules.append(RuleResult(
                ruleId: "WX-STM-003", category: category, status: .go,
                title: "Convective Activity",
                inputValueFormatted: "Low / None (\(tstormProb)%)",
                thresholdFormatted: "< 25%",
                explanation: "No significant thunderstorm or convective activity detected."))
        }

        // 4. Forecast degradation evaluation across 120-minute flight window
        if let forecast = context.forecast, !forecast.intervals.isEmpty {
            let windowSampling = context.flightWindow.getSamplingIntervals()
            for sampleTime in windowSampling {
                guard let interval = forecast.intervals.min(by: { abs($0.timestampEpochMs - sampleTime) < abs($1.timestampEpochMs - sampleTime) }) else { continue }
                let offsetMin = (sampleTime - context.flightWindow.startEpochMs) / (60 * 1000)
                if interval.visibilityStatuteMiles < 3.0 {
                    let status: AssessmentStatus = offsetMin < 60 ? .noGo : .caution
                    rules.append(RuleResult(
                        ruleId: offsetMin < 60 ? "WX-FCST-VIS-001" : "WX-FCST-VIS-002",
                        category: category, status: status,
                        title: offsetMin < 60 ? "Forecast Visibility Below Min (< 60m)" : "Forecast Visibility Degraded in 60-120m Window",
                        inputValueFormatted: String(format: "%.1f SM at +%dm", interval.visibilityStatuteMiles, offsetMin),
                        thresholdFormatted: ">= 3.0 SM",
                        explanation: offsetMin < 60
                            ? String(format: "Forecast visibility drops below 3.0 SM (%.1f SM) at +%d min into the 0–60 min flight window. Flight prohibited.", interval.visibilityStatuteMiles, offsetMin)
                            : String(format: "Forecast visibility drops to %.1f SM at +%d min (60–120 min window). Short flight under 60 min permitted; plan for deteriorating visibility.", interval.visibilityStatuteMiles, offsetMin),
                        isForecastDerived: true, forecastTimeOffsetMinutes: offsetMin))
                }
                if interval.thunderstormProbabilityPercent >= 50 {
                    let status: AssessmentStatus = offsetMin < 60 ? .noGo : .caution
                    rules.append(RuleResult(
                        ruleId: offsetMin < 60 ? "WX-FCST-STM-001" : "WX-FCST-STM-002",
                        category: category, status: status,
                        title: offsetMin < 60 ? "Forecast Thunderstorm Hazard (< 60m)" : "Forecast Thunderstorm in 60-120m Window",
                        inputValueFormatted: String(format: "%d%% at +%dm", interval.thunderstormProbabilityPercent, offsetMin),
                        thresholdFormatted: "< 50%",
                        explanation: offsetMin < 60
                            ? String(format: "Forecast thunderstorm probability increases to %d%% at +%d min into the 0–60 min flight window. Immediate flight prohibited.", interval.thunderstormProbabilityPercent, offsetMin)
                            : String(format: "Forecast convective activity increases to %d%% at +%d min (60–120 min window). Caution: Complete operations before cell development.", interval.thunderstormProbabilityPercent, offsetMin),
                        isForecastDerived: true, forecastTimeOffsetMinutes: offsetMin))
                }
            }
        }

        // 5. Operating Temperature vs Aircraft Limits
        let temp = weather.temperatureF
        let minTemp = aircraft.limitations.minOperatingTempF
        let maxTemp = aircraft.limitations.maxOperatingTempF
        if temp < minTemp {
            rules.append(RuleResult(
                ruleId: "WX-TEMP-001", category: category, status: .noGo,
                title: "Temperature Below Operating Limit",
                inputValueFormatted: String(format: "%.1f°F", temp),
                thresholdFormatted: String(format: "Min %.1f°F (%@)", minTemp, aircraft.displayName),
                explanation: String(format: "Current temperature (%.1f°F) is below %@'s certified minimum operating temperature (%.1f°F). High risk of LiPo battery voltage collapse.", temp, aircraft.displayName, minTemp),
                applicableAircraft: aircraft.displayName))
        } else if temp > maxTemp {
            rules.append(RuleResult(
                ruleId: "WX-TEMP-002", category: category, status: .noGo,
                title: "Temperature Above Operating Limit",
                inputValueFormatted: String(format: "%.1f°F", temp),
                thresholdFormatted: String(format: "Max %.1f°F (%@)", maxTemp, aircraft.displayName),
                explanation: String(format: "Current temperature (%.1f°F) exceeds %@'s maximum operating temperature (%.1f°F). Severe risk of ESC thermal shutdown and battery overheating.", temp, aircraft.displayName, maxTemp),
                applicableAircraft: aircraft.displayName))
        } else if temp <= minTemp + 5.0 || temp >= maxTemp - 5.0 {
            rules.append(RuleResult(
                ruleId: "WX-TEMP-003", category: category, status: .caution,
                title: "Temperature Near Operational Boundary",
                inputValueFormatted: String(format: "%.1f°F", temp),
                thresholdFormatted: String(format: "%.1f°F to %.1f°F", minTemp, maxTemp),
                explanation: String(format: "Current temperature (%.1f°F) is near %@'s operating limits (%.1f°F to %.1f°F). Monitor battery temperatures continuously.", temp, aircraft.displayName, minTemp, maxTemp),
                applicableAircraft: aircraft.displayName))
        } else {
            rules.append(RuleResult(
                ruleId: "WX-TEMP-004", category: category, status: .go,
                title: "Operating Temperature",
                inputValueFormatted: String(format: "%.1f°F", temp),
                thresholdFormatted: String(format: "%.1f°F to %.1f°F", minTemp, maxTemp),
                explanation: String(format: "Ambient temperature (%.1f°F) is within nominal operating range.", temp),
                applicableAircraft: aircraft.displayName))
        }

        // 6. Surface Wind & Gust Limits
        let windSpeed = weather.windSpeedMph
        let windGust = weather.windGustMph
        let maxSustained = aircraft.limitations.maxSustainedWindSpeedMph
        let maxGust = aircraft.limitations.maxGustSpeedMph
        if windSpeed > maxSustained {
            rules.append(RuleResult(
                ruleId: "WX-WIND-001", category: category, status: .noGo,
                title: "Sustained Wind Exceeded",
                inputValueFormatted: String(format: "%.1f MPH", windSpeed),
                thresholdFormatted: String(format: "Max %.1f MPH (%@)", maxSustained, aircraft.displayName),
                explanation: String(format: "Sustained wind of %.1f MPH exceeds %@'s limit (%.1f MPH).", windSpeed, aircraft.displayName, maxSustained),
                applicableAircraft: aircraft.displayName))
        } else if windSpeed >= maxSustained - 4.0 {
            rules.append(RuleResult(
                ruleId: "WX-WIND-002", category: category, status: .caution,
                title: "Elevated Sustained Wind",
                inputValueFormatted: String(format: "%.1f MPH", windSpeed),
                thresholdFormatted: String(format: "< %.1f MPH", maxSustained - 4.0),
                explanation: String(format: "Sustained wind (%.1f MPH) is near maximum aircraft limit (%.1f MPH).", windSpeed, maxSustained),
                applicableAircraft: aircraft.displayName))
        } else {
            rules.append(RuleResult(
                ruleId: "WX-WIND-003", category: category, status: .go,
                title: "Sustained Wind Speed",
                inputValueFormatted: String(format: "%.1f MPH", windSpeed),
                thresholdFormatted: String(format: "Max %.1f MPH", maxSustained),
                explanation: String(format: "Sustained winds (%.1f MPH) are within acceptable limits.", windSpeed),
                applicableAircraft: aircraft.displayName))
        }

        if windGust > maxGust {
            rules.append(RuleResult(
                ruleId: "WX-GUST-001", category: category, status: .noGo,
                title: "Wind Gust Limit Exceeded",
                inputValueFormatted: String(format: "%.1f MPH", windGust),
                thresholdFormatted: String(format: "Max %.1f MPH (%@)", maxGust, aircraft.displayName),
                explanation: String(format: "Wind gusts (%.1f MPH) exceed %@'s maximum certified limit (%.1f MPH).", windGust, aircraft.displayName, maxGust),
                applicableAircraft: aircraft.displayName))
        } else if windGust >= maxGust - 5.0 {
            rules.append(RuleResult(
                ruleId: "WX-GUST-002", category: category, status: .caution,
                title: "Elevated Wind Gusts",
                inputValueFormatted: String(format: "%.1f MPH", windGust),
                thresholdFormatted: String(format: "< %.1f MPH", maxGust - 5.0),
                explanation: String(format: "Wind gusts (%.1f MPH) are near maximum aircraft limit (%.1f MPH).", windGust, maxGust),
                applicableAircraft: aircraft.displayName))
        } else {
            rules.append(RuleResult(
                ruleId: "WX-GUST-003", category: category, status: .go,
                title: "Wind Gusts",
                inputValueFormatted: String(format: "%.1f MPH", windGust),
                thresholdFormatted: String(format: "Max %.1f MPH", maxGust),
                explanation: String(format: "Wind gusts (%.1f MPH) are within aircraft limits.", windGust),
                applicableAircraft: aircraft.displayName))
        }

        let worstStatus = rules.max { $0.status.priority < $1.status.priority }?.status ?? .go
        let summary: String
        switch worstStatus {
        case .noGo: summary = "Meteorological or environmental limitations exceeded"
        case .caution: summary = "Marginal meteorological / environmental conditions detected"
        case .go: summary = "All weather and environmental conditions satisfy operational criteria"
        case .dataUnavailable: summary = "Weather data incomplete"
        }

        return CategoryAssessment(category: category, status: worstStatus, ruleResults: rules, summary: summary)
    }
}
