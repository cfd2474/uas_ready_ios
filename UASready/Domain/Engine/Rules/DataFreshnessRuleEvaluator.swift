//
//  DataFreshnessRuleEvaluator.swift
//  UASready
//
//  Ported from domain/engine/rules/DataFreshnessRuleEvaluator.kt
//

import Foundation

struct DataFreshnessRuleEvaluator: CategoryRuleEvaluator {
    let category: AssessmentCategory = .dataFreshness

    func evaluate(_ context: AssessmentContext) -> CategoryAssessment {
        var rules: [RuleResult] = []

        // 1. Internet Connectivity Gate
        if !context.hasInternetConnection {
            rules.append(RuleResult(
                ruleId: "DAT-NET-001", category: category, status: .dataUnavailable,
                title: "No Internet Connection",
                inputValueFormatted: "Offline",
                thresholdFormatted: "Active Connection Mandatory",
                explanation: "UASReady requires an active data connection to certify flight safety. Offline cached evaluations are strictly disabled for aviation safety."))
            return CategoryAssessment(
                category: category, status: .dataUnavailable, ruleResults: rules,
                summary: "Active internet connection required")
        }

        // 2. Weather Freshness
        if let weather = context.weather {
            let ageMin = (nowMs() - weather.timestampEpochMs) / (60 * 1000)
            if weather.isStale || ageMin > 10 {
                rules.append(RuleResult(
                    ruleId: "DAT-WX-001", category: category, status: .caution,
                    title: "Stale Weather Telemetry",
                    inputValueFormatted: String(format: "%d min old", ageMin),
                    thresholdFormatted: "< 10 min",
                    explanation: String(format: "Weather observation data is %d minutes old (stale threshold > 10 min). Local conditions may have changed.", ageMin)))
            } else {
                rules.append(RuleResult(
                    ruleId: "DAT-WX-002", category: category, status: .go,
                    title: "Weather Data Freshness",
                    inputValueFormatted: String(format: "%d min ago (%@)", ageMin, weather.sourceName),
                    thresholdFormatted: "< 10 min",
                    explanation: "Weather observation telemetry is fresh and authoritative."))
            }
        } else {
            rules.append(RuleResult(
                ruleId: "DAT-WX-003", category: category, status: .dataUnavailable,
                title: "Missing Weather Telemetry",
                inputValueFormatted: "Unavailable",
                thresholdFormatted: "Required",
                explanation: "Live weather telemetry is missing."))
        }

        // 3. Space Weather Freshness
        if let spaceWeather = context.spaceWeather {
            let ageMin = (nowMs() - spaceWeather.timestampEpochMs) / (60 * 1000)
            if spaceWeather.isStale || ageMin > 180 {
                rules.append(RuleResult(
                    ruleId: "DAT-SP-001", category: category, status: .caution,
                    title: "Stale Space Weather Data",
                    inputValueFormatted: String(format: "%d min old", ageMin),
                    thresholdFormatted: "< 180 min",
                    explanation: "Planetary K-index observation has not updated recently."))
            } else {
                rules.append(RuleResult(
                    ruleId: "DAT-SP-002", category: category, status: .go,
                    title: "Space Weather Freshness",
                    inputValueFormatted: String(format: "%d min ago", ageMin),
                    thresholdFormatted: "< 180 min",
                    explanation: "NOAA SWPC planetary Kp observation telemetry is fresh."))
            }
        } else {
            rules.append(RuleResult(
                ruleId: "DAT-SP-003", category: category, status: .dataUnavailable,
                title: "Missing Space Weather Telemetry",
                inputValueFormatted: "Unavailable",
                thresholdFormatted: "Required",
                explanation: "Live space weather telemetry is missing."))
        }

        let worstStatus = rules.max { $0.status.priority < $1.status.priority }?.status ?? .go
        let summary: String
        switch worstStatus {
        case .noGo: summary = "Critical telemetry sources failed or stale"
        case .caution: summary = "One or more telemetry sources are older than recommended"
        case .go: summary = "All telemetry feeds are live and fresh"
        case .dataUnavailable: summary = "Critical telemetry missing or offline"
        }

        return CategoryAssessment(category: category, status: worstStatus, ruleResults: rules, summary: summary)
    }
}
