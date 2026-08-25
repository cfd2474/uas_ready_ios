//
//  AssessmentEngine.swift
//  UASready
//
//  Ported from domain/engine/AssessmentContext.kt, AssessmentRule.kt, AssessmentEngine.kt
//

import Foundation

/// Encapsulates the complete flight parameters and environmental data fed into the rules engine.
struct AssessmentContext {
    let aircraft: Aircraft
    let pilot: Pilot
    let weather: WeatherObservation?
    let forecast: WeatherForecast?
    let spaceWeather: SpaceWeather?
    let airspace: AirspaceInfo?
    let sunData: SunData?
    let flightWindow: FlightWindow
    let location: LocationInfo
    var gnss: GnssEstimation? = nil
    var terrainProfile: TerrainObstructionProfile? = nil
    var plannedAltitudeAglFt: Double = 400.0
    var hasInternetConnection: Bool = true
}

/// Each evaluator operates independently over the context.
protocol CategoryRuleEvaluator {
    var category: AssessmentCategory { get }
    func evaluate(_ context: AssessmentContext) -> CategoryAssessment
}

/// Deterministic, transparent rules engine orchestrator for UASReady.
struct AssessmentEngine {
    let evaluators: [CategoryRuleEvaluator]

    init(evaluators: [CategoryRuleEvaluator] = [
        WeatherRuleEvaluator(),
        AircraftRuleEvaluator(),
        AirspaceRuleEvaluator(),
        PilotAuthorityRuleEvaluator(),
        SpaceWeatherRuleEvaluator(),
        DaylightRuleEvaluator(),
        DataFreshnessRuleEvaluator()
    ]) {
        self.evaluators = evaluators
    }

    /// Executes the transparent rules engine on the given flight assessment context.
    func assess(_ context: AssessmentContext) -> AssessmentResult {
        let categoryAssessments = evaluators.map { $0.evaluate(context) }

        // Deterministic priority aggregation: DATA_UNAVAILABLE > NO_GO > CAUTION > GO
        let overallStatus = categoryAssessments
            .map { $0.status }
            .max { $0.priority < $1.priority } ?? .go

        let primaryHeadline: String
        switch overallStatus {
        case .dataUnavailable: primaryHeadline = "DATA UNAVAILABLE — TELEMETRY INCOMPLETE"
        case .noGo: primaryHeadline = "NO-GO — SAFETY CRITERIA VIOLATED"
        case .caution: primaryHeadline = "CAUTION — ADVISORY CONDITIONS DETECTED"
        case .go: primaryHeadline = "GO — ALL CRITERIA SATISFIED"
        }

        var primaryReasons: [String] = []
        switch overallStatus {
        case .go:
            primaryReasons.append("Weather, airspace, space weather, aircraft limits, and pilot qualifications satisfy all operational safety standards.")
        default:
            // Weather and Aircraft categories intentionally evaluate some of the same limits,
            // which can produce verbatim-identical explanations — list each reason only once.
            var seen = Set<String>()
            for cat in categoryAssessments where cat.status == overallStatus {
                for rule in cat.ruleResults where rule.status == overallStatus {
                    if seen.insert(rule.explanation).inserted {
                        primaryReasons.append(rule.explanation)
                    }
                }
            }
        }

        return AssessmentResult(
            overallStatus: overallStatus,
            primaryHeadline: primaryHeadline,
            primaryReasons: primaryReasons,
            categoryAssessments: categoryAssessments,
            evaluatedAtEpochMs: nowMs(),
            flightWindow: context.flightWindow,
            aircraft: context.aircraft,
            pilot: context.pilot,
            location: context.location
        )
    }
}
