//
//  Pilot.swift
//  UASready
//
//  Ported from domain/model/Pilot.kt
//

import Foundation

enum PilotAuthorityType: String, Codable, Sendable, CaseIterable {
    case part107 = "PART_107"
    case publicCoa = "PUBLIC_COA"

    var displayName: String {
        switch self {
        case .part107: return "Licensed Pilot"
        case .publicCoa: return "Non-licensed/Not permitted for night flight"
        }
    }

    var authorityDescription: String {
        switch self {
        case .part107:
            return "FAA Part 107 Remote Pilot. Cleared for day and night operations (with anti-collision strobe)."
        case .publicCoa:
            return "Operating without Part 107 license. Daylight window only (30 min before sunrise to 30 min after sunset)."
        }
    }
}

struct Pilot: Codable, Sendable, Equatable {
    var activeAuthority: PilotAuthorityType = .part107

    static func getDefault() -> Pilot { Pilot() }
}
