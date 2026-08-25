//
//  DaylightRuleEvaluator.swift
//  UASready
//
//  Ported from domain/engine/rules/DaylightRuleEvaluator.kt
//

import Foundation

struct DaylightRuleEvaluator: CategoryRuleEvaluator {
    let category: AssessmentCategory = .daylight

    func evaluate(_ context: AssessmentContext) -> CategoryAssessment {
        guard let sunData = context.sunData else {
            return CategoryAssessment(
                category: category,
                status: .dataUnavailable,
                ruleResults: [RuleResult(
                    ruleId: "SUN-MISSING", category: category, status: .dataUnavailable,
                    title: "Solar Ephemeris Unavailable",
                    inputValueFormatted: "No Telemetry",
                    thresholdFormatted: "Solar Ephemeris Required",
                    explanation: "Unable to calculate solar twilight and sunset times for the target coordinates.")],
                summary: "Missing solar ephemeris calculation"
            )
        }

        var rules: [RuleResult] = []
        let flightWindow = context.flightWindow
        let pilot = context.pilot

        let startsInDaylight = sunData.isDaylightAt(flightWindow.startEpochMs)
        let endsInDaylight = sunData.isDaylightAt(flightWindow.endEpochMs)
        let endsInTwilight = sunData.isCivilTwilightAt(flightWindow.endEpochMs)
        let endsInDarkness = sunData.isDarknessAt(flightWindow.endEpochMs)

        // 1. Reference card for non-licensed pilots: display exact permitted daylight window
        if pilot.activeAuthority == .publicCoa {
            rules.append(RuleResult(
                ruleId: "SUN-NONLIC-REF-001", category: category, status: .go,
                title: "Permitted Daylight Window (Non-Licensed Pilot)",
                inputValueFormatted: "\(sunData.civilDawnEpochMs.asClockTime()) to \(sunData.civilDuskEpochMs.asClockTime())",
                thresholdFormatted: "30m pre-sunrise to 30m post-sunset",
                explanation: String(format: "For Non-licensed Pilots, legal flight operations are permitted from 30 minutes before sunrise (%@) to 30 minutes after sunset (%@). Sunrise: %@, Sunset: %@.",
                    sunData.civilDawnEpochMs.asClockTime(), sunData.civilDuskEpochMs.asClockTime(),
                    sunData.sunriseEpochMs.asClockTime(), sunData.sunsetEpochMs.asClockTime()),
                applicableAuthority: "Non-Licensed Pilot"))
        }

        // 2. Daylight & Twilight Timing Evaluation
        if startsInDaylight && endsInDaylight {
            let minUntilSunset = (sunData.sunsetEpochMs - flightWindow.endEpochMs) / (60 * 1000)
            if (0...30).contains(minUntilSunset) {
                rules.append(RuleResult(
                    ruleId: "SUN-DUR-001", category: category, status: .caution,
                    title: "Flight Window Closes Near Sunset",
                    inputValueFormatted: String(format: "%d min before sunset", minUntilSunset),
                    thresholdFormatted: "> 30 min before sunset",
                    explanation: String(format: "Planned flight window completes %d minutes prior to sunset (Sunset: %@). Monitor visual line-of-sight and fading ambient light.", minUntilSunset, sunData.sunsetEpochMs.asClockTime())))
            } else {
                rules.append(RuleResult(
                    ruleId: "SUN-DUR-002", category: category, status: .go,
                    title: "Daylight Flight Window",
                    inputValueFormatted: "Full Daylight",
                    thresholdFormatted: "Sunrise to Sunset",
                    explanation: String(format: "Flight window is fully within daylight hours (Sunrise: %@ • Sunset: %@).", sunData.sunriseEpochMs.asClockTime(), sunData.sunsetEpochMs.asClockTime())))
            }
        } else if endsInTwilight {
            rules.append(RuleResult(
                ruleId: "SUN-TWI-001", category: category, status: .caution,
                title: "Civil Twilight Flight Window",
                inputValueFormatted: "Civil Twilight",
                thresholdFormatted: "Anti-collision strobe required",
                explanation: String(format: "Planned flight operates during civil twilight (Civil Dusk: %@). High-intensity anti-collision strobe (3 SM visibility) required.", sunData.civilDuskEpochMs.asClockTime())))
        } else if endsInDarkness {
            rules.append(RuleResult(
                ruleId: "SUN-DRK-001", category: category, status: .caution,
                title: "Night Operation Window",
                inputValueFormatted: "Night",
                thresholdFormatted: "Night qualified pilot & aircraft strobe",
                explanation: String(format: "Flight window extends into full darkness (Past Civil Dusk: %@). Night operations require active anti-collision lighting and pilot night endorsement.", sunData.civilDuskEpochMs.asClockTime())))
        }

        let worstStatus = rules.max { $0.status.priority < $1.status.priority }?.status ?? .go
        let summary: String
        switch worstStatus {
        case .noGo: summary = "Solar / daylight criteria violated"
        case .caution: summary = "Flight operates near sunset, in civil twilight, or at night"
        case .go: summary = "Flight window remains within permitted daylight hours"
        case .dataUnavailable: summary = "Solar calculation unavailable"
        }

        return CategoryAssessment(category: category, status: worstStatus, ruleResults: rules, summary: summary)
    }
}
