//
//  AirspaceRuleEvaluator.swift
//  UASready
//
//  Ported from domain/engine/rules/AirspaceRuleEvaluator.kt
//

import Foundation

struct AirspaceRuleEvaluator: CategoryRuleEvaluator {
    let category: AssessmentCategory = .airspace

    func evaluate(_ context: AssessmentContext) -> CategoryAssessment {
        guard let airspace = context.airspace else {
            return CategoryAssessment(
                category: category,
                status: .dataUnavailable,
                ruleResults: [RuleResult(
                    ruleId: "AIR-MISSING", category: category, status: .dataUnavailable,
                    title: "Airspace Data Unavailable",
                    inputValueFormatted: "No Telemetry",
                    thresholdFormatted: "FAA Live Telemetry Required",
                    explanation: "Unable to verify TFRs and controlled airspace. Mandatory live airspace check failed.")],
                summary: "Missing live airspace telemetry"
            )
        }

        var rules: [RuleResult] = []
        let flightWindow = context.flightWindow

        // 1. Temporary Flight Restrictions (TFR)
        let activeTfrs = airspace.activeTfrs.filter {
            $0.effectiveStartEpochMs <= flightWindow.endEpochMs && $0.effectiveEndEpochMs >= flightWindow.startEpochMs
        }
        if let tfr = activeTfrs.first {
            rules.append(RuleResult(
                ruleId: "AIR-TFR-001", category: category, status: .noGo,
                title: "Active Temporary Flight Restriction (TFR)",
                inputValueFormatted: tfr.id,
                thresholdFormatted: "Zero Active TFRs in flight window",
                explanation: String(format: "Flight location overlaps active %@ TFR (%@). Flight is legally prohibited under 14 CFR § 91.137/141.", tfr.type, tfr.description)))
        } else {
            rules.append(RuleResult(
                ruleId: "AIR-TFR-002", category: category, status: .go,
                title: "Temporary Flight Restrictions",
                inputValueFormatted: "None Active",
                thresholdFormatted: "Clear",
                explanation: "No active or scheduled TFRs intersect the planned flight location and time window."))
        }

        // 2. Controlled Airspace Classification & Authorization
        let isNonClassG = airspace.primaryClass != .classG
        let formattedClassName: String
        switch airspace.primaryClass {
        case .classB: formattedClassName = "Class B"
        case .classC: formattedClassName = "Class C"
        case .classD: formattedClassName = "Class D"
        case .classESurface: formattedClassName = "Class E Surface"
        case .classE: formattedClassName = "Class E"
        case .classG: formattedClassName = "Class G"
        case .specialUse: formattedClassName = "Special Use Airspace"
        }

        if isNonClassG {
            rules.append(RuleResult(
                ruleId: "AIR-CTRL-001", category: category, status: .caution,
                title: "Controlled Airspace Warning (\(formattedClassName))",
                inputValueFormatted: formattedClassName,
                thresholdFormatted: "LAANC Approval Required",
                explanation: String(format: "Flight location is within %@ controlled airspace. Non-Class G airspace requires FAA authorization. Please check official LAANC applications (e.g. Aloft/AirControl, AutoPylot, AirMap) for approval to fly in controlled airspace.", formattedClassName)))
        } else {
            rules.append(RuleResult(
                ruleId: "AIR-CTRL-002", category: category, status: .go,
                title: "Airspace Authorization",
                inputValueFormatted: "Class G (Uncontrolled)",
                thresholdFormatted: "Uncontrolled Class G",
                explanation: "Flight location is inside uncontrolled Class G airspace. No prior FAA LAANC or ATC authorization required for operations up to 400 ft AGL."))
        }

        // 3. UAS Facility Map (UASFM) Grid Altitude Limit
        if let uasfmCeiling = airspace.uasFacilityMapMaxAltitudeFt {
            let plannedAlt = context.plannedAltitudeAglFt
            if plannedAlt > uasfmCeiling {
                rules.append(RuleResult(
                    ruleId: "AIR-UASFM-001", category: category, status: .noGo,
                    title: "UAS Facility Map Ceiling Exceeded",
                    inputValueFormatted: String(format: "%.0f ft AGL Planned", plannedAlt),
                    thresholdFormatted: String(format: "Max %.0f ft AGL Grid Ceiling", uasfmCeiling),
                    explanation: String(format: "Planned altitude (%.0f ft) exceeds the maximum auto-approved UAS Facility Map grid ceiling (%.0f ft). Requires manual FAA safety review.", plannedAlt, uasfmCeiling)))
            } else if uasfmCeiling == 0.0 {
                rules.append(RuleResult(
                    ruleId: "AIR-UASFM-002", category: category, status: .noGo,
                    title: "Zero-Altitude UASFM Grid Cell",
                    inputValueFormatted: "0 ft Ceiling",
                    thresholdFormatted: "> 0 ft",
                    explanation: "Flight location falls in a 0 ft UASFM grid cell (immediate runway approach or security perimeter). Automated LAANC not permitted."))
            } else {
                rules.append(RuleResult(
                    ruleId: "AIR-UASFM-003", category: category, status: .go,
                    title: "UAS Facility Map Ceiling",
                    inputValueFormatted: String(format: "%.0f ft / %.0f ft Ceiling", plannedAlt, uasfmCeiling),
                    thresholdFormatted: String(format: "<= %.0f ft", uasfmCeiling),
                    explanation: String(format: "Planned altitude conforms with auto-approved UASFM grid ceiling (%.0f ft AGL).", uasfmCeiling)))
            }
        }

        // 4. Special Use Airspace
        if airspace.specialUseAirspaceActive {
            rules.append(RuleResult(
                ruleId: "AIR-SUA-001", category: category, status: .caution,
                title: "Special Use Airspace Active",
                inputValueFormatted: airspace.specialUseName ?? "Active MOA / Alert Area",
                thresholdFormatted: "Inactive / Clear",
                explanation: String(format: "Location intersects active Special Use Airspace (%@). Maintain extreme visual scan for high-speed military traffic.", airspace.specialUseName ?? "Active MOA")))
        }

        let worstStatus = rules.max { $0.status.priority < $1.status.priority }?.status ?? .go
        let summary: String
        switch worstStatus {
        case .noGo: summary = "Airspace restriction or authorization violation detected"
        case .caution: summary = "Aviation notices or Special Use Airspace in vicinity"
        case .go: summary = "No active airspace restrictions detected"
        case .dataUnavailable: summary = "Airspace telemetry incomplete"
        }

        return CategoryAssessment(category: category, status: worstStatus, ruleResults: rules, summary: summary)
    }
}
