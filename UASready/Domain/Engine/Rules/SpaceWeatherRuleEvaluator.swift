//
//  SpaceWeatherRuleEvaluator.swift
//  UASready
//
//  Ported from domain/engine/rules/SpaceWeatherRuleEvaluator.kt
//

import Foundation

struct SpaceWeatherRuleEvaluator: CategoryRuleEvaluator {
    let category: AssessmentCategory = .spaceWeather

    func evaluate(_ context: AssessmentContext) -> CategoryAssessment {
        guard let spaceWeather = context.spaceWeather else {
            return CategoryAssessment(
                category: category,
                status: .dataUnavailable,
                ruleResults: [RuleResult(
                    ruleId: "SP-MISSING", category: category, status: .dataUnavailable,
                    title: "Space Weather Telemetry Unavailable",
                    inputValueFormatted: "No Telemetry",
                    thresholdFormatted: "NOAA SWPC Required",
                    explanation: "Unable to retrieve NOAA SWPC planetary K-index data. GNSS positioning safety margin cannot be verified.")],
                summary: "Missing NOAA space weather telemetry"
            )
        }

        var rules: [RuleResult] = []
        let aircraft = context.aircraft
        let currentKp = spaceWeather.currentKpIndex
        let forecastKp = spaceWeather.forecastMaxKpIndex
        let maxKp = max(currentKp, forecastKp)

        // 1. Planetary Kp Index & GNSS Reliability
        if maxKp >= 6.0 {
            rules.append(RuleResult(
                ruleId: "SP-KP-001", category: category, status: .noGo,
                title: "Severe Geomagnetic Activity (Kp >= 6)",
                inputValueFormatted: String(format: "Kp %.1f (%@)", maxKp, spaceWeather.geomagneticStormScale.name),
                thresholdFormatted: "< Kp 5.0",
                explanation: String(format: "Planetary K-index of %.1f indicates major geomagnetic storm activity (%@). Severe risk of ionospheric scintillation, GNSS signal degradation, and magnetic compass disruption.", maxKp, spaceWeather.geomagneticStormScale.name)))
        } else if maxKp >= 4.0 {
            rules.append(RuleResult(
                ruleId: "SP-KP-002", category: category, status: .caution,
                title: "Elevated Geomagnetic Activity (Kp 4-5)",
                inputValueFormatted: String(format: "Kp %.1f (%@)", maxKp, spaceWeather.geomagneticStormScale.name),
                thresholdFormatted: "< Kp 4.0 Nominal",
                explanation: String(format: "Elevated geomagnetic activity (Kp %.1f). Expect possible satellite geometry (HDOP/VDOP) fluctuations and minor compass drift.", maxKp)))
        } else {
            rules.append(RuleResult(
                ruleId: "SP-KP-003", category: category, status: .go,
                title: "Space Weather & GNSS Positioning",
                inputValueFormatted: String(format: "Kp %.1f (Nominal)", maxKp),
                thresholdFormatted: "< Kp 4.0",
                explanation: "Quiet geomagnetic conditions. Optimal GNSS constellation geometry and compass stability."))
        }

        // 2. Aircraft Specific Kp Tolerance
        let aircraftLimit = aircraft.limitations.maxKpIndexTolerance
        if maxKp > Double(aircraftLimit) {
            rules.append(RuleResult(
                ruleId: "SP-AC-001", category: category, status: .noGo,
                title: "Kp Exceeds Aircraft GNSS Envelope",
                inputValueFormatted: String(format: "Kp %.1f", maxKp),
                thresholdFormatted: String(format: "Max Kp %d (%@)", aircraftLimit, aircraft.displayName),
                explanation: String(format: "Current/forecast Kp (%.1f) exceeds %@'s maximum operating threshold (Kp %d).", maxKp, aircraft.displayName, aircraftLimit),
                applicableAircraft: aircraft.displayName))
        }

        // 3. GNSS Satellite Navigation Solution & HDOP Safety Assessment
        let gnss = context.gnss ?? GnssEstimation.estimate(
            latitude: context.location.latitude,
            elevationFt: context.location.elevationFt,
            kpIndex: maxKp,
            terrainProfile: context.terrainProfile
        )

        let terrainNote: String
        if gnss.terrainOccludedSatellitesCount > 0, let tp = gnss.terrainProfile {
            terrainNote = " (\(gnss.terrainOccludedSatellitesCount) sats occluded by \(tp.terrainClassification), \(tp.maxObstructionDeg)° max ridge mask)"
        } else {
            terrainNote = ""
        }

        // Rule: Satellites in navigation solution
        if gnss.lockedSatellitesCount >= 12 {
            rules.append(RuleResult(
                ruleId: "SP-GNSS-SATS", category: category, status: .go,
                title: "GNSS Satellites Visible",
                inputValueFormatted: "\(gnss.lockedSatellitesCount) Sats Visible",
                thresholdFormatted: ">= 12 Sats (3D Fix)",
                explanation: "\(gnss.lockedSatellitesCount) multi-GNSS satellites visible in navigation solution\(terrainNote). 3D fix verified; stable home point confirmed."))
        } else if (8...11).contains(gnss.lockedSatellitesCount) {
            rules.append(RuleResult(
                ruleId: "SP-GNSS-SATS", category: category, status: .caution,
                title: "Marginal GNSS Satellites Visible (8-11 Sats)",
                inputValueFormatted: "\(gnss.lockedSatellitesCount) Sats Visible",
                thresholdFormatted: "12+ Sats for Full Nominal",
                explanation: "\(gnss.lockedSatellitesCount) satellites visible. Marginal constellation geometry; verify home point manually and avoid GNSS-dependent precision automated mapping."))
        } else {
            rules.append(RuleResult(
                ruleId: "SP-GNSS-SATS", category: category, status: .noGo,
                title: "Insufficient GNSS Satellites Visible (<= 7 Sats)",
                inputValueFormatted: "\(gnss.lockedSatellitesCount) Sats Visible",
                thresholdFormatted: "Min 8 Sats Required",
                explanation: "Only \(gnss.lockedSatellitesCount) satellites visible in navigation solution (<= 7)\(terrainNote). Severe risk of GPS loss-of-lock, ATTI mode fallback, or uncommanded fly-away."))
        }

        // Rule: Horizontal Dilution of Precision (HDOP)
        let hdopStr = formatHdop(gnss.estimatedHdop)
        if gnss.estimatedHdop <= 1.5 {
            rules.append(RuleResult(
                ruleId: "SP-GNSS-HDOP", category: category, status: .go,
                title: "Horizontal Dilution of Precision (HDOP)",
                inputValueFormatted: "HDOP \(hdopStr)",
                thresholdFormatted: "<= 1.5",
                explanation: "Optimal satellite geometry with HDOP \(hdopStr) (<= 1.5). Centimeter-to-sub-meter horizontal positioning precision."))
        } else if gnss.estimatedHdop <= 2.5 {
            rules.append(RuleResult(
                ruleId: "SP-GNSS-HDOP", category: category, status: .caution,
                title: "Degraded HDOP Precision (1.5 - 2.5)",
                inputValueFormatted: "HDOP \(hdopStr)",
                thresholdFormatted: "<= 1.5 Nominal",
                explanation: "HDOP is elevated at \(hdopStr). Positional accuracy reduced; maintain safe separation from structures and trees."))
        } else {
            rules.append(RuleResult(
                ruleId: "SP-GNSS-HDOP", category: category, status: .noGo,
                title: "Excessive HDOP Error (> 2.5)",
                inputValueFormatted: "HDOP \(hdopStr)",
                thresholdFormatted: "<= 2.5 Max Safe",
                explanation: "HDOP of \(hdopStr) exceeds safe navigation criteria (> 2.5). Satellite triangulation geometry is severely compromised."))
        }

        let worstStatus = rules.max { $0.status.priority < $1.status.priority }?.status ?? .go
        let summary: String
        switch worstStatus {
        case .noGo: summary = "Severe space weather / geomagnetic storm hazard to GNSS"
        case .caution: summary = "Elevated Kp index may degrade GNSS accuracy"
        case .go: summary = "Normal GNSS and space weather conditions"
        case .dataUnavailable: summary = "Space weather telemetry incomplete"
        }

        return CategoryAssessment(category: category, status: worstStatus, ruleResults: rules, summary: summary)
    }

    /// HDOP is always pre-rounded to one decimal, matching Kotlin's `${estimatedHdop}` output ("1.2", "2.0").
    private func formatHdop(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}
