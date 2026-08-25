//
//  Weather.swift
//  UASready
//
//  Ported from domain/model/Weather.kt
//

import Foundation

enum PrecipitationType: String, Codable, Sendable {
    case none = "NONE"
    case rain = "RAIN"
    case drizzle = "DRIZZLE"
    case snow = "SNOW"
    case freezingRain = "FREEZING_RAIN"
    case sleet = "SLEET"
    case hail = "HAIL"
    case thunderstorm = "THUNDERSTORM"

    /// Mirrors Kotlin enum `.name` used in explanation strings.
    var name: String { rawValue }
}

struct WeatherObservation: Codable, Sendable {
    let temperatureF: Double
    let apparentTemperatureF: Double
    let windSpeedMph: Double
    let windGustMph: Double
    let windDirectionDegrees: Int
    let visibilityStatuteMiles: Double
    let cloudCoverPercent: Int
    let cloudCeilingFt: Double?   // nil if clear sky or unlimited
    let precipitationProbabilityPercent: Int
    let precipitationRateInchesPerHour: Double
    var precipitationType: PrecipitationType = .none
    let relativeHumidityPercent: Int
    let pressureInHg: Double
    var thunderstormProbabilityPercent: Int = 0
    let conditionsDescription: String
    let timestampEpochMs: Int64
    var sourceName: String = "NOAA/NWS Live"
    var isStale: Bool = false
}

struct HourlyForecastInterval: Codable, Sendable {
    let timestampEpochMs: Int64
    let temperatureF: Double
    let windSpeedMph: Double
    let windGustMph: Double
    let windDirectionDegrees: Int
    let visibilityStatuteMiles: Double
    let cloudCeilingFt: Double?
    let precipitationProbabilityPercent: Int
    let precipitationRateInchesPerHour: Double
    var precipitationType: PrecipitationType = .none
    var thunderstormProbabilityPercent: Int = 0
    let conditionsDescription: String
}

struct WeatherForecast: Codable, Sendable {
    let intervals: [HourlyForecastInterval]
    let generatedAtEpochMs: Int64
    var sourceName: String = "NOAA/NWS Hourly Forecast"
}
