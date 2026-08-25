//
//  LocationInfo.swift
//  UASready
//
//  Ported from domain/model/LocationInfo.kt
//

import Foundation

struct LocationInfo: Codable, Sendable, Equatable {
    var latitude: Double
    var longitude: Double
    var elevationFt: Double = 0.0
    var displayName: String = "Acquiring GPS..."
    var accuracyMeters: Float = 0.0
    var isGpsDerived: Bool = false
    var ctafFrequency: String? = nil
    var ctafType: String? = nil
    var nearestAirportIdent: String? = nil
    var nearestAirportName: String? = nil
    var nearestAirportDistanceNm: Double? = nil

    var formattedCoordinates: String {
        if latitude == 0.0 && longitude == 0.0 {
            return "Searching for satellites..."
        }
        return String(format: "%.4f° N, %.4f° W", latitude, abs(longitude))
    }

    var ctafDisplay: String {
        if let freq = ctafFrequency, let ident = nearestAirportIdent, let dist = nearestAirportDistanceNm {
            return "CTAF \(freq) MHz • \(ident) (\(String(format: "%.1f", dist)) NM)"
        } else if let freq = ctafFrequency, let ident = nearestAirportIdent {
            return "CTAF \(freq) MHz • \(ident)"
        } else if let freq = ctafFrequency {
            return "CTAF \(freq) MHz"
        } else {
            return "CTAF 122.800 MHz (Multicom/Unicom)"
        }
    }

    static func defaultLocation() -> LocationInfo {
        LocationInfo(
            latitude: 33.8753,
            longitude: -117.5664,
            elevationFt: 0.0,
            displayName: "Corona, CA",
            accuracyMeters: 0.0,
            isGpsDerived: false,
            ctafFrequency: "120.6",
            ctafType: "TOWER",
            nearestAirportIdent: "KONT",
            nearestAirportName: "Ontario International Airport",
            nearestAirportDistanceNm: 0.3
        )
    }
}
