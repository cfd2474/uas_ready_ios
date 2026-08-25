//
//  SolarService.swift
//  UASready
//
//  Ported from data/repository/SolarRepository.kt — NOAA solar ephemeris algorithm.
//

import Foundation

struct SolarService {

    func calculateSunData(latitude: Double, longitude: Double, dateEpochMs: Int64 = nowMs()) -> SunData {
        let date = Date(timeIntervalSince1970: Double(dateEpochMs) / 1000.0)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current

        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? 1

        // Local midnight epoch (00:00:00.000 local time on the evaluation day)
        let localMidnight = calendar.startOfDay(for: date)
        let localMidnightEpochMs = Int64(localMidnight.timeIntervalSince1970 * 1000.0)

        // Local timezone offset in minutes from UTC (including DST if active)
        let tzOffsetMinutes = Double(TimeZone.current.secondsFromGMT(for: date)) / 60.0

        // Standard NOAA Equation of Time and Solar Declination
        let bDeg = (360.0 / 365.0) * Double(dayOfYear - 81)
        let bRad = bDeg * .pi / 180.0

        // Equation of Time (minutes)
        let eotMinutes = 9.87 * sin(2.0 * bRad) - 7.53 * cos(bRad) - 1.5 * sin(bRad)

        // Solar Declination (degrees)
        let declinationDeg = 23.45 * sin(bRad)
        let declinationRad = declinationDeg * .pi / 180.0
        let latRad = latitude * .pi / 180.0

        // Solar Noon in LOCAL minutes from local midnight
        let solarNoonLocalMinutes = 720.0 - (4.0 * longitude) - eotMinutes + tzOffsetMinutes

        // Official Sunrise/Sunset: zenith = 90.833 degrees
        let sunriseDeltaMin = hourAngleMinutes(latRad: latRad, decRad: declinationRad, zenithDeg: 90.833)
        let sunriseLocalMin = solarNoonLocalMinutes - sunriseDeltaMin
        let sunsetLocalMin = solarNoonLocalMinutes + sunriseDeltaMin

        // Civil Twilight: zenith = 96.0 degrees
        let civilDeltaMin = hourAngleMinutes(latRad: latRad, decRad: declinationRad, zenithDeg: 96.0)
        let dawnLocalMin = solarNoonLocalMinutes - civilDeltaMin
        let duskLocalMin = solarNoonLocalMinutes + civilDeltaMin

        let dawnEpochMs = localMidnightEpochMs + Int64(dawnLocalMin * 60 * 1000)
        let sunriseEpochMs = localMidnightEpochMs + Int64(sunriseLocalMin * 60 * 1000)
        let sunsetEpochMs = localMidnightEpochMs + Int64(sunsetLocalMin * 60 * 1000)
        let duskEpochMs = localMidnightEpochMs + Int64(duskLocalMin * 60 * 1000)

        let isDaylight = dateEpochMs >= sunriseEpochMs && dateEpochMs <= sunsetEpochMs
        let isTwilight = (dateEpochMs >= dawnEpochMs && dateEpochMs < sunriseEpochMs) ||
                         (dateEpochMs >= sunsetEpochMs && dateEpochMs <= duskEpochMs)
        let daylightRemainingMin: Int64 = dateEpochMs < sunsetEpochMs
            ? max(0, (sunsetEpochMs - dateEpochMs) / (60 * 1000))
            : 0

        return SunData(
            civilDawnEpochMs: dawnEpochMs,
            sunriseEpochMs: sunriseEpochMs,
            sunsetEpochMs: sunsetEpochMs,
            civilDuskEpochMs: duskEpochMs,
            isDaylight: isDaylight,
            daylightRemainingMinutes: daylightRemainingMin,
            isCivilTwilight: isTwilight,
            sourceName: "NOAA Astronomical Algorithm"
        )
    }

    private func hourAngleMinutes(latRad: Double, decRad: Double, zenithDeg: Double) -> Double {
        let zenithRad = zenithDeg * .pi / 180.0
        let cosH = (cos(zenithRad) - (sin(latRad) * sin(decRad))) / (cos(latRad) * cos(decRad))
        let clampedCosH = min(1.0, max(-1.0, cosH))
        let hDeg = acos(clampedCosH) * 180.0 / .pi
        // 1 degree of hour angle = 4 minutes of time
        return hDeg * 4.0
    }
}
