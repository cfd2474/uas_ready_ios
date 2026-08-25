//
//  StatusStyle.swift
//  UASready
//
//  Shared visual styling for the GO / CAUTION / NO-GO / DATA UNAVAILABLE verdicts.
//

import SwiftUI

extension AssessmentStatus {
    var color: Color {
        switch self {
        case .go: return Color.green
        case .caution: return Color.orange
        case .noGo: return Color.red
        case .dataUnavailable: return Color.gray
        }
    }

    var shortLabel: String {
        switch self {
        case .go: return "GO"
        case .caution: return "CAUTION"
        case .noGo: return "NO-GO"
        case .dataUnavailable: return "DATA UNAVAILABLE"
        }
    }

    var systemImage: String {
        switch self {
        case .go: return "checkmark.seal.fill"
        case .caution: return "exclamationmark.triangle.fill"
        case .noGo: return "xmark.octagon.fill"
        case .dataUnavailable: return "wifi.slash"
        }
    }
}

extension AssessmentCategory {
    var systemImage: String {
        switch self {
        case .weather: return "cloud.sun.fill"
        case .aircraftLimits: return "drone.fill"
        case .spaceWeather: return "antenna.radiowaves.left.and.right"
        case .airspace: return "map.fill"
        case .pilotQualifications: return "person.text.rectangle.fill"
        case .daylight: return "sun.horizon.fill"
        case .dataFreshness: return "dot.radiowaves.up.forward"
        }
    }
}
