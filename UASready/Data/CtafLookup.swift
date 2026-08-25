//
//  CtafLookup.swift
//  UASready
//
//  Ported from data/repository/CtafLookupHelper.kt — offline spatial airport CTAF/TWR lookup.
//

import Foundation

struct AirportCtaf {
    let ident: String
    let name: String
    let lat: Double
    let lon: Double
    let frequencyMhz: String
    let type: String
}

struct AirportCtafResult {
    let ident: String
    let name: String
    let frequencyMhz: String
    let type: String
    let distanceNm: Double
}

/// Loads the bundled 3,916-airport database once and resolves the nearest airport via Haversine.
final class CtafLookup: @unchecked Sendable {
    static let shared = CtafLookup()

    private var cachedAirports: [AirportCtaf]?
    private let lock = NSLock()

    private init() {}

    func initialize() {
        lock.lock(); defer { lock.unlock() }
        if cachedAirports != nil { return }
        guard let url = Bundle.main.url(forResource: "airports_ctaf", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let array = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            print("CtafLookup: Failed to load airports_ctaf.json")
            return
        }
        var list: [AirportCtaf] = []
        list.reserveCapacity(array.count)
        for obj in array {
            guard let id = obj["id"] as? String,
                  let name = obj["name"] as? String,
                  let lat = (obj["lat"] as? NSNumber)?.doubleValue,
                  let lon = (obj["lon"] as? NSNumber)?.doubleValue,
                  let freq = obj["freq"] as? String,
                  let type = obj["type"] as? String else { continue }
            list.append(AirportCtaf(ident: id, name: name, lat: lat, lon: lon, frequencyMhz: freq, type: type))
        }
        cachedAirports = list
        print("CtafLookup: Loaded \(list.count) airports with CTAF/TWR frequencies")
    }

    func findNearestCtaf(lat: Double, lon: Double) -> AirportCtafResult? {
        lock.lock()
        let airports = cachedAirports
        lock.unlock()
        guard let airports = airports, !airports.isEmpty, !(lat == 0.0 && lon == 0.0) else { return nil }

        var nearest: AirportCtaf?
        var minDistanceNm = Double.greatestFiniteMagnitude

        for apt in airports {
            let dLat = (apt.lat - lat) * .pi / 180.0
            let dLon = (apt.lon - lon) * .pi / 180.0
            let a = pow(sin(dLat / 2), 2) +
                cos(lat * .pi / 180.0) * cos(apt.lat * .pi / 180.0) * pow(sin(dLon / 2), 2)
            let c = 2 * atan2(sqrt(a), sqrt(1 - a))
            let distNm = 3440.065 * c
            if distNm < minDistanceNm {
                minDistanceNm = distNm
                nearest = apt
            }
        }

        guard let n = nearest else { return nil }
        return AirportCtafResult(ident: n.ident, name: n.name, frequencyMhz: n.frequencyMhz, type: n.type, distanceNm: minDistanceNm)
    }
}
