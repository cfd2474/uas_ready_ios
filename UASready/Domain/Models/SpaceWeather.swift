//
//  SpaceWeather.swift
//  UASready
//
//  Ported from domain/model/SpaceWeather.kt
//

import Foundation

enum GeomagneticStormScale: String, Codable, Sendable {
    case none = "NONE"
    case g1Minor = "G1_MINOR"      // Kp = 5
    case g2Moderate = "G2_MODERATE" // Kp = 6
    case g3Strong = "G3_STRONG"    // Kp = 7
    case g4Severe = "G4_SEVERE"    // Kp = 8
    case g5Extreme = "G5_EXTREME"  // Kp = 9

    var name: String { rawValue }
}

enum GnssRiskLevel: String, Codable, Sendable {
    case low = "LOW"
    case moderate = "MODERATE"
    case high = "HIGH"
    case severe = "SEVERE"

    var name: String { rawValue }
}

struct SpaceWeather: Codable, Sendable {
    let currentKpIndex: Double
    let forecastMaxKpIndex: Double
    let geomagneticStormScale: GeomagneticStormScale
    let gnssRiskLevel: GnssRiskLevel
    var activeAlerts: [String] = []
    let timestampEpochMs: Int64
    var sourceName: String = "NOAA SWPC Live"
    var isStale: Bool = false

    static func calculateStormScale(_ kp: Double) -> GeomagneticStormScale {
        switch kp {
        case let k where k >= 9.0: return .g5Extreme
        case let k where k >= 8.0: return .g4Severe
        case let k where k >= 7.0: return .g3Strong
        case let k where k >= 6.0: return .g2Moderate
        case let k where k >= 5.0: return .g1Minor
        default: return .none
        }
    }

    static func calculateGnssRisk(_ kp: Double) -> GnssRiskLevel {
        switch kp {
        case let k where k >= 7.0: return .severe
        case let k where k >= 5.5: return .high
        case let k where k >= 4.0: return .moderate
        default: return .low
        }
    }
}
