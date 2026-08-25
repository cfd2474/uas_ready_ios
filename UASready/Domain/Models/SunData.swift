//
//  SunData.swift
//  UASready
//
//  Ported from domain/model/SunData.kt
//

import Foundation

struct SunData: Codable, Sendable {
    let civilDawnEpochMs: Int64
    let sunriseEpochMs: Int64
    let sunsetEpochMs: Int64
    let civilDuskEpochMs: Int64
    let isDaylight: Bool
    let daylightRemainingMinutes: Int64
    var isCivilTwilight: Bool = false
    var sourceName: String = "NOAA Solar Calculator"

    /// Full darkness (after civil dusk or before civil dawn).
    func isDarknessAt(_ timeMs: Int64) -> Bool {
        timeMs < civilDawnEpochMs || timeMs > civilDuskEpochMs
    }

    /// Civil twilight (between dawn & sunrise, or sunset & dusk).
    func isCivilTwilightAt(_ timeMs: Int64) -> Bool {
        (timeMs >= civilDawnEpochMs && timeMs < sunriseEpochMs) ||
        (timeMs >= sunsetEpochMs && timeMs <= civilDuskEpochMs)
    }

    /// Daylight (between sunrise and sunset).
    func isDaylightAt(_ timeMs: Int64) -> Bool {
        timeMs >= sunriseEpochMs && timeMs <= sunsetEpochMs
    }
}
