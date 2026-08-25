//
//  Assessment.swift
//  UASready
//
//  Ported from domain/model/Assessment.kt
//

import Foundation

enum AssessmentStatus: String, Codable, Sendable {
    case go = "GO"
    case caution = "CAUTION"
    case noGo = "NO_GO"
    case dataUnavailable = "DATA_UNAVAILABLE"

    /// Deterministic priority aggregation: DATA_UNAVAILABLE > NO_GO > CAUTION > GO
    var priority: Int {
        switch self {
        case .dataUnavailable: return 4 // Critical: missing connectivity/data must block a false GO
        case .noGo: return 3
        case .caution: return 2
        case .go: return 1
        }
    }
}

enum AssessmentCategory: String, Codable, Sendable, CaseIterable {
    case weather = "WEATHER"
    case aircraftLimits = "AIRCRAFT_LIMITS"
    case spaceWeather = "SPACE_WEATHER"
    case airspace = "AIRSPACE"
    case pilotQualifications = "PILOT_QUALIFICATIONS"
    case daylight = "DAYLIGHT"
    case dataFreshness = "DATA_FRESHNESS"

    var displayName: String {
        switch self {
        case .weather: return "Weather Conditions"
        case .aircraftLimits: return "Aircraft Operational Envelope"
        case .spaceWeather: return "Space Weather & GNSS"
        case .airspace: return "Airspace & FAA Restrictions"
        case .pilotQualifications: return "Pilot Operating Authority"
        case .daylight: return "Solar & Daylight Timing"
        case .dataFreshness: return "Data Freshness & Telemetry"
        }
    }
}

struct RuleResult: Identifiable, Codable, Sendable {
    let id: UUID
    let ruleId: String
    let category: AssessmentCategory
    let status: AssessmentStatus
    let title: String
    let inputValueFormatted: String
    let thresholdFormatted: String
    let explanation: String
    var applicableAircraft: String? = nil
    var applicableAuthority: String? = nil
    var isForecastDerived: Bool = false
    var forecastTimeOffsetMinutes: Int64? = nil

    init(
        ruleId: String,
        category: AssessmentCategory,
        status: AssessmentStatus,
        title: String,
        inputValueFormatted: String,
        thresholdFormatted: String,
        explanation: String,
        applicableAircraft: String? = nil,
        applicableAuthority: String? = nil,
        isForecastDerived: Bool = false,
        forecastTimeOffsetMinutes: Int64? = nil
    ) {
        self.id = UUID()
        self.ruleId = ruleId
        self.category = category
        self.status = status
        self.title = title
        self.inputValueFormatted = inputValueFormatted
        self.thresholdFormatted = thresholdFormatted
        self.explanation = explanation
        self.applicableAircraft = applicableAircraft
        self.applicableAuthority = applicableAuthority
        self.isForecastDerived = isForecastDerived
        self.forecastTimeOffsetMinutes = forecastTimeOffsetMinutes
    }
}

struct CategoryAssessment: Identifiable, Codable, Sendable {
    var id: String { category.rawValue }
    let category: AssessmentCategory
    let status: AssessmentStatus
    let ruleResults: [RuleResult]
    let summary: String
}

struct AssessmentResult: Codable, Sendable {
    let overallStatus: AssessmentStatus
    let primaryHeadline: String
    let primaryReasons: [String]
    let categoryAssessments: [CategoryAssessment]
    let evaluatedAtEpochMs: Int64
    let flightWindow: FlightWindow
    let aircraft: Aircraft
    let pilot: Pilot
    let location: LocationInfo

    var allRuleResults: [RuleResult] {
        categoryAssessments.flatMap { $0.ruleResults }
    }
    var noGoRules: [RuleResult] { allRuleResults.filter { $0.status == .noGo } }
    var cautionRules: [RuleResult] { allRuleResults.filter { $0.status == .caution } }
    var goRules: [RuleResult] { allRuleResults.filter { $0.status == .go } }
}
