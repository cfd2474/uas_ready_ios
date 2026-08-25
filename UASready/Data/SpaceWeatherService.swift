//
//  SpaceWeatherService.swift
//  UASready
//
//  Ported from data/repository/SpaceWeatherRepository.kt — NOAA SWPC planetary K-index.
//

import Foundation

enum SpaceWeatherServiceError: Error {
    case httpError(Int)
    case emptyResponse
    case noValidKp
}

struct SpaceWeatherService {
    private static let primaryURL = "https://services.swpc.noaa.gov/products/noaa-planetary-k-index.json"
    private static let fallbackURL = "https://services.swpc.noaa.gov/json/planetary_k_index_1m.json"

    func getSpaceWeather() async -> Result<SpaceWeather, Error> {
        let primary = await fetch(from: Self.primaryURL)
        if case .success = primary { return primary }
        let fallback = await fetch(from: Self.fallbackURL)
        if case .success = fallback { return fallback }
        return primary
    }

    private func fetch(from urlString: String) async -> Result<SpaceWeather, Error> {
        guard let url = URL(string: urlString) else { return .failure(SpaceWeatherServiceError.emptyResponse) }
        var request = URLRequest(url: url)
        request.setValue("UASReady-iOS-App/1.0 (Public Safety sUAS)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 12

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return .failure(SpaceWeatherServiceError.httpError(http.statusCode))
            }
            guard let jsonArray = (try? JSONSerialization.jsonObject(with: data)) as? [Any], !jsonArray.isEmpty else {
                return .failure(SpaceWeatherServiceError.emptyResponse)
            }

            var parsedKps: [Double] = []
            for element in jsonArray {
                if let obj = element as? [String: Any] {
                    // Keys can be "Kp", "kp", or "kp_index"
                    let kp: Double?
                    if let v = (obj["Kp"] as? NSNumber)?.doubleValue { kp = v }
                    else if let v = (obj["kp"] as? NSNumber)?.doubleValue { kp = v }
                    else if let v = (obj["kp_index"] as? NSNumber)?.doubleValue { kp = v }
                    else if let s = obj["kp_index"] as? String, let v = Double(s) { kp = v }
                    else { kp = nil }
                    if let kp = kp { parsedKps.append(kp) }
                } else if let arr = element as? [Any], arr.count >= 2 {
                    // Products endpoint: header row is strings; data rows have Kp at index 1
                    if let v = (arr[1] as? NSNumber)?.doubleValue {
                        parsedKps.append(v)
                    } else if let s = arr[1] as? String, let v = Double(s) {
                        parsedKps.append(v)
                    }
                }
            }

            guard let currentKp = parsedKps.last else {
                return .failure(SpaceWeatherServiceError.noValidKp)
            }
            let recentWindow = Array(parsedKps.suffix(8))
            let maxRecentKp = recentWindow.max() ?? currentKp

            let stormScale = SpaceWeather.calculateStormScale(currentKp)
            let gnssRisk = SpaceWeather.calculateGnssRisk(currentKp)

            let spaceWeather = SpaceWeather(
                currentKpIndex: currentKp,
                forecastMaxKpIndex: maxRecentKp,
                geomagneticStormScale: stormScale,
                gnssRiskLevel: gnssRisk,
                activeAlerts: stormScale != .none
                    ? ["NOAA SWPC Geomagnetic Storm Alert: \(stormScale.name) (Kp \(String(format: "%.1f", currentKp)))"]
                    : [],
                timestampEpochMs: nowMs(),
                sourceName: "NOAA Space Weather Prediction Center (SWPC)",
                isStale: false
            )
            return .success(spaceWeather)
        } catch {
            return .failure(error)
        }
    }
}
