//
//  WeatherService.swift
//  UASready
//
//  Ported from data/repository/WeatherRepository.kt — Open-Meteo / NOAA live telemetry.
//

import Foundation

enum WeatherServiceError: Error {
    case httpError(Int)
    case emptyResponse
    case decodingError
}

struct WeatherService {

    /// Fetches current observation + hourly forecast from Open-Meteo.
    func getWeatherData(latitude: Double, longitude: Double) async -> Result<(WeatherObservation, WeatherForecast), Error> {
        let urlString = "https://api.open-meteo.com/v1/forecast?" +
            "latitude=\(latitude)&longitude=\(longitude)" +
            "&current=temperature_2m,relative_humidity_2m,apparent_temperature,precipitation,weather_code,surface_pressure,wind_speed_10m,wind_direction_10m,wind_gusts_10m,visibility" +
            "&hourly=temperature_2m,precipitation_probability,precipitation,weather_code,visibility,wind_speed_10m,wind_gusts_10m,wind_direction_10m" +
            "&wind_speed_unit=mph&precipitation_unit=inch&temperature_unit=fahrenheit&forecast_days=2"

        guard let url = URL(string: urlString) else { return .failure(WeatherServiceError.decodingError) }
        var request = URLRequest(url: url)
        request.setValue("UASReady-iOS-App/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return .failure(WeatherServiceError.httpError(http.statusCode))
            }
            guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                return .failure(WeatherServiceError.decodingError)
            }

            guard let current = json["current"] as? [String: Any] else {
                return .failure(WeatherServiceError.decodingError)
            }

            let tempF = current.double("temperature_2m") ?? 0
            let apparentTempF = current.double("apparent_temperature") ?? tempF
            let windSpeedMph = current.double("wind_speed_10m") ?? 0
            let windGustMph = current.double("wind_gusts_10m") ?? windSpeedMph * 1.3
            let windDir = current.int("wind_direction_10m") ?? 0
            let humidity = current.int("relative_humidity_2m") ?? 0
            let precipIn = current.double("precipitation") ?? 0
            let weatherCode = current.int("weather_code") ?? 0
            let rawVisibilityMeters = current.double("visibility") ?? 16000.0
            let visibilitySM = min(10.0, rawVisibilityMeters / 1609.34)
            let pressureHpa = current.double("surface_pressure") ?? 0
            let pressureInHg = pressureHpa * 0.02953

            let precipType = Self.mapWeatherCodeToPrecipType(weatherCode)
            let conditionsDesc = Self.mapWeatherCodeToDescription(weatherCode)
            let tstormProb = precipType == .thunderstorm ? 85 : 0

            let now = nowMs()
            let observation = WeatherObservation(
                temperatureF: tempF,
                apparentTemperatureF: apparentTempF,
                windSpeedMph: windSpeedMph,
                windGustMph: windGustMph,
                windDirectionDegrees: windDir,
                visibilityStatuteMiles: visibilitySM,
                cloudCoverPercent: weatherCode > 2 ? 75 : 20,
                cloudCeilingFt: (51...99).contains(weatherCode) ? 1200.0 : nil,
                precipitationProbabilityPercent: precipIn > 0 ? 90 : 5,
                precipitationRateInchesPerHour: precipIn,
                precipitationType: precipType,
                relativeHumidityPercent: humidity,
                pressureInHg: pressureInHg,
                thunderstormProbabilityPercent: tstormProb,
                conditionsDescription: conditionsDesc,
                timestampEpochMs: now,
                sourceName: "Open-Meteo / NOAA Live Telemetry",
                isStale: false
            )

            // Parse hourly forecast
            guard let hourly = json["hourly"] as? [String: Any],
                  let times = hourly["time"] as? [String],
                  let temps = hourly.doubleArray("temperature_2m"),
                  let windSpeeds = hourly.doubleArray("wind_speed_10m"),
                  let windGusts = hourly.doubleArray("wind_gusts_10m"),
                  let windDirs = hourly.intArray("wind_direction_10m"),
                  let precipProbs = hourly.intArray("precipitation_probability"),
                  let precipRates = hourly.doubleArray("precipitation"),
                  let weatherCodes = hourly.intArray("weather_code") else {
                return .failure(WeatherServiceError.decodingError)
            }
            let visibilities = hourly.doubleArray("visibility")

            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
            formatter.timeZone = TimeZone(identifier: "UTC")

            var intervals: [HourlyForecastInterval] = []
            let count = min(times.count, 24)
            for i in 0..<count {
                let timeEpoch: Int64
                if let date = formatter.date(from: times[i]) {
                    timeEpoch = Int64(date.timeIntervalSince1970 * 1000)
                } else {
                    timeEpoch = now + Int64(i) * 3600 * 1000
                }
                let hCode = weatherCodes[safe: i] ?? 0
                let hPrecipType = Self.mapWeatherCodeToPrecipType(hCode)
                let hVisMeters = visibilities?[safe: i] ?? 16000.0
                let hVisSM = min(10.0, hVisMeters / 1609.34)
                let hPrecipProb = precipProbs[safe: i] ?? 0

                intervals.append(HourlyForecastInterval(
                    timestampEpochMs: timeEpoch,
                    temperatureF: temps[safe: i] ?? 0,
                    windSpeedMph: windSpeeds[safe: i] ?? 0,
                    windGustMph: windGusts[safe: i] ?? 0,
                    windDirectionDegrees: windDirs[safe: i] ?? 0,
                    visibilityStatuteMiles: hVisSM,
                    cloudCeilingFt: (51...99).contains(hCode) ? 1500.0 : nil,
                    precipitationProbabilityPercent: hPrecipProb,
                    precipitationRateInchesPerHour: precipRates[safe: i] ?? 0,
                    precipitationType: hPrecipType,
                    thunderstormProbabilityPercent: hPrecipType == .thunderstorm ? 80 : (hPrecipProb / 3),
                    conditionsDescription: Self.mapWeatherCodeToDescription(hCode)))
            }

            let forecast = WeatherForecast(
                intervals: intervals,
                generatedAtEpochMs: now,
                sourceName: "Open-Meteo / NOAA 24-Hour Forecast")

            return .success((observation, forecast))
        } catch {
            return .failure(error)
        }
    }

    static func mapWeatherCodeToPrecipType(_ code: Int) -> PrecipitationType {
        switch code {
        case 0, 1, 2, 3: return .none
        case 51, 53, 55, 56, 57: return .drizzle
        case 61, 63, 65, 80, 81, 82: return .rain
        case 66, 67: return .freezingRain
        case 71, 73, 75, 77, 85, 86: return .snow
        case 95, 96, 99: return .thunderstorm
        default: return .none
        }
    }

    static func mapWeatherCodeToDescription(_ code: Int) -> String {
        switch code {
        case 0: return "Clear Sky"
        case 1: return "Mainly Clear"
        case 2: return "Partly Cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55: return "Drizzle"
        case 61, 63: return "Moderate Rain"
        case 65: return "Heavy Rain"
        case 66, 67: return "Freezing Rain"
        case 71, 73, 75: return "Snow Fall"
        case 80, 81, 82: return "Rain Showers"
        case 95: return "Thunderstorm"
        case 96, 99: return "Severe Thunderstorm with Hail"
        default: return "Fair"
        }
    }
}

// MARK: - JSON helpers

private extension Dictionary where Key == String, Value == Any {
    func double(_ key: String) -> Double? { (self[key] as? NSNumber)?.doubleValue }
    func int(_ key: String) -> Int? { (self[key] as? NSNumber)?.intValue }
    func doubleArray(_ key: String) -> [Double]? {
        (self[key] as? [Any])?.map { ($0 as? NSNumber)?.doubleValue ?? 0 }
    }
    func intArray(_ key: String) -> [Int]? {
        (self[key] as? [Any])?.map { ($0 as? NSNumber)?.intValue ?? 0 }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
