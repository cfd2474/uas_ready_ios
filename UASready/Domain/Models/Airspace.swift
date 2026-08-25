//
//  Airspace.swift
//  UASready
//
//  Ported from domain/model/Airspace.kt
//

import Foundation

enum AirspaceClass: String, Codable, Sendable {
    case classB = "CLASS_B"
    case classC = "CLASS_C"
    case classD = "CLASS_D"
    case classESurface = "CLASS_E_SURFACE"
    case classE = "CLASS_E"
    case classG = "CLASS_G"
    case specialUse = "SPECIAL_USE"
}

enum AirspaceZoneType: String, Codable, Sendable {
    case restrictedZone = "RESTRICTED_ZONE"        // Red: TFRs, Prohibited P-areas, Strict No-Fly
    case authorizationZone = "AUTHORIZATION_ZONE"  // Blue: Class B, C, D (LAANC required)
    case warningZone = "WARNING_ZONE"              // Amber: 5 NM airport vicinity, Class E surface
    case altitudeZone = "ALTITUDE_ZONE"            // Cyan: UAS Facility Map altitude grids
    case specialUse = "SPECIAL_USE"                // Orange: MOA, Alert areas
}

struct AirspaceZone: Identifiable, Codable, Sendable {
    let id: String
    let name: String
    let type: AirspaceZoneType
    let centerLat: Double
    let centerLon: Double
    let radiusMeters: Double
    var floorFt: Double = 0.0
    var ceilingFt: Double? = nil
    var description: String = ""
    var polygonCoordinates: [[Double]] = [] // list of [lat, lon] pairs

    /// Ray-casting point-in-polygon test against `polygonCoordinates`.
    func contains(lat: Double, lon: Double) -> Bool {
        let poly = polygonCoordinates
        if poly.count < 3 { return false }
        var inside = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let latI = poly[i][0], lonI = poly[i][1]
            let latJ = poly[j][0], lonJ = poly[j][1]
            if ((latI > lat) != (latJ > lat)) &&
                (lon < (lonJ - lonI) * (lat - latI) / (latJ - latI) + lonI) {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
}

struct TemporaryFlightRestriction: Identifiable, Codable, Sendable {
    let id: String
    let description: String
    let type: String // VIP, Hazard, Security, Stadium
    let minAltitudeFt: Double
    let maxAltitudeFt: Double
    let effectiveStartEpochMs: Int64
    let effectiveEndEpochMs: Int64
    let radiusNm: Double
    var centerLat: Double? = nil
    var centerLon: Double? = nil

    func isActiveAt(_ timeMs: Int64) -> Bool {
        timeMs >= effectiveStartEpochMs && timeMs <= effectiveEndEpochMs
    }
}

struct NoticeToAirmen: Identifiable, Codable, Sendable {
    let id: String
    let text: String
    let issuedEpochMs: Int64
    var expiresEpochMs: Int64? = nil
    var isCritical: Bool = false
}

struct AirspaceInfo: Codable, Sendable {
    var primaryClass: AirspaceClass = .classG
    var controlledAirspaceAuthorizationRequired: Bool = false
    var uasFacilityMapMaxAltitudeFt: Double? = nil
    var activeTfrs: [TemporaryFlightRestriction] = []
    var zones: [AirspaceZone] = []
    var notams: [NoticeToAirmen] = []
    var specialUseAirspaceActive: Bool = false
    var specialUseName: String? = nil
    var nearestAirportCode: String? = nil
    var nearestAirportDistanceNm: Double? = nil
    var timestampEpochMs: Int64 = nowMs()
    var sourceName: String = "FAA Live Airspace"
    var isStale: Bool = false

    func hasActiveTfr(_ timeMs: Int64 = nowMs()) -> Bool {
        activeTfrs.contains { $0.isActiveAt(timeMs) }
    }
}
