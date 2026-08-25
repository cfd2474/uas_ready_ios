//
//  PilotAuthorityRuleEvaluator.swift
//  UASready
//
//  Ported from domain/engine/rules/PilotAuthorityRuleEvaluator.kt
//

import Foundation

struct PilotAuthorityRuleEvaluator: CategoryRuleEvaluator {
    let category: AssessmentCategory = .pilotQualifications

    func evaluate(_ context: AssessmentContext) -> CategoryAssessment {
        let pilot = context.pilot
        let sunData = context.sunData
        let flightWindow = context.flightWindow
        let aircraft = context.aircraft
        var rules: [RuleResult] = []

        switch pilot.activeAuthority {
        case .part107:
            rules.append(RuleResult(
                ruleId: "PLT-107-AUTH-001", category: category, status: .go,
                title: "107 Licensed Pilot Authority",
                inputValueFormatted: "107 License",
                thresholdFormatted: "14 CFR Part 107",
                explanation: "Operating under standard FAA 107 License. Cleared for daylight and nighttime operations.",
                applicableAuthority: "Licensed Pilot"))

            if let sunData = sunData {
                let isNight = sunData.isDarknessAt(flightWindow.startEpochMs) || sunData.isDarknessAt(flightWindow.endEpochMs)
                if isNight {
                    if !aircraft.limitations.nightOperationCapable {
                        rules.append(RuleResult(
                            ruleId: "PLT-107-NGT-001", category: category, status: .noGo,
                            title: "Anti-Collision Lighting Required",
                            inputValueFormatted: "No Anti-Collision Strobe",
                            thresholdFormatted: "3 SM Strobe Required",
                            explanation: "Licensed Pilot night operations require aircraft anti-collision lighting visible for at least 3 statute miles.",
                            applicableAircraft: aircraft.displayName, applicableAuthority: "Licensed Pilot"))
                    } else {
                        rules.append(RuleResult(
                            ruleId: "PLT-107-NGT-002", category: category, status: .go,
                            title: "107 Night Flight Cleared",
                            inputValueFormatted: "Night Operations",
                            thresholdFormatted: "Aircraft Strobe Equipped",
                            explanation: "Licensed Pilot is cleared for night flight. Aircraft is equipped with anti-collision lighting.",
                            applicableAuthority: "Licensed Pilot"))
                    }
                }
            }

        case .publicCoa:
            rules.append(RuleResult(
                ruleId: "PLT-NONLIC-AUTH-001", category: category, status: .go,
                title: "Non-Licensed Pilot Operating Criteria",
                inputValueFormatted: "Non-Licensed Pilot",
                thresholdFormatted: "Daylight Window Only",
                explanation: "Operating as a Non-licensed Pilot. Flight operations are permitted from 30 minutes before sunrise to 30 minutes after sunset.",
                applicableAuthority: "Non-Licensed Pilot"))

            if let sunData = sunData {
                let allowedStartMs = sunData.civilDawnEpochMs // 30 min before sunrise
                let allowedEndMs = sunData.civilDuskEpochMs    // 30 min after sunset
                let startOutsideWindow = flightWindow.startEpochMs < allowedStartMs || flightWindow.startEpochMs > allowedEndMs

                if startOutsideWindow {
                    let isPreDawn = flightWindow.startEpochMs < allowedStartMs
                    rules.append(RuleResult(
                        ruleId: "PLT-NONLIC-NGT-001", category: category, status: .noGo,
                        title: isPreDawn ? "Pre-Dawn Flight Prohibited (Non-Licensed Pilot)" : "Night Flight Prohibited (Non-Licensed Pilot)",
                        inputValueFormatted: "Outside Daylight Window",
                        thresholdFormatted: String(format: "30m Pre-Sunrise to 30m Post-Sunset (%@ - %@)", allowedStartMs.asClockTime(), allowedEndMs.asClockTime()),
                        explanation: isPreDawn
                            ? String(format: "Operations cannot begin until 30 minutes before sunrise (%@). Non-licensed Pilots are prohibited from night and pre-dawn flights.", allowedStartMs.asClockTime())
                            : String(format: "Daylight operating window concluded at %@ (30 minutes after sunset). Night flight operations are strictly prohibited for Non-licensed Pilots.", allowedEndMs.asClockTime()),
                        applicableAuthority: "Non-Licensed Pilot"))
                } else if flightWindow.endEpochMs > allowedEndMs {
                    let minRemaining = max(0, (allowedEndMs - flightWindow.startEpochMs) / (60 * 1000))
                    rules.append(RuleResult(
                        ruleId: "PLT-NONLIC-NGT-003", category: category, status: .caution,
                        title: "Flight Window Exceeds Sunset",
                        inputValueFormatted: String(format: "%d min daylight remaining", minRemaining),
                        thresholdFormatted: String(format: "Conclude by %@", allowedEndMs.asClockTime()),
                        explanation: String(format: "Operations are permitted right now in daylight, but all flights must conclude before 30 minutes after sunset (%@). You have %d minutes of legal daylight remaining.", allowedEndMs.asClockTime(), minRemaining),
                        applicableAuthority: "Non-Licensed Pilot"))
                } else {
                    rules.append(RuleResult(
                        ruleId: "PLT-NONLIC-NGT-002", category: category, status: .go,
                        title: "Daylight Operating Window Satisfied",
                        inputValueFormatted: String(format: "Within Window (%@ - %@)", allowedStartMs.asClockTime(), allowedEndMs.asClockTime()),
                        thresholdFormatted: "30m Pre-Sunrise to 30m Post-Sunset",
                        explanation: String(format: "Flight window is fully within permitted daylight hours for Non-licensed Pilots (30 minutes before sunrise at %@ to 30 minutes after sunset at %@).", allowedStartMs.asClockTime(), allowedEndMs.asClockTime()),
                        applicableAuthority: "Non-Licensed Pilot"))
                }
            }
        }

        let worstStatus = rules.max { $0.status.priority < $1.status.priority }?.status ?? .go
        let summary: String
        switch worstStatus {
        case .noGo: summary = "Pilot operating authority constraints violated"
        case .caution: summary = "Operating authority advisory"
        case .go: summary = "\(pilot.activeAuthority.displayName) operating criteria satisfied"
        case .dataUnavailable: summary = "Authority calculation incomplete"
        }

        return CategoryAssessment(category: category, status: worstStatus, ruleResults: rules, summary: summary)
    }
}
