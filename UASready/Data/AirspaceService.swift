//
//  AirspaceService.swift
//  UASready
//
//  Ported from data/repository/AirspaceRepository.kt.
//  Resolves controlled/restricted airspace via FAA ArcGIS + regional sectors.
//  Defaults to uncontrolled Class G when nothing intersects (matches Android behavior).
//

import Foundation

struct AirspaceService {

    private struct AeronauticalSector {
        let name: String
        let code: String
        let airportName: String
        let lat: Double
        let lon: Double
        let radiusMeters: Double
        let type: AirspaceZoneType
        let airClass: AirspaceClass
        let desc: String
    }

    func getAirspaceInfo(latitude: Double, longitude: Double) async -> Result<AirspaceInfo, Error> {
        let now = nowMs()
        var zones: [AirspaceZone] = []
        var sourceName = "Aeronautical Airspace Service"
        var primaryClass: AirspaceClass = .classG
        var authRequired = false
        let uasfmCeiling: Double? = 400.0

        // 1. Query official FAA ArcGIS Aeronautical GeoJSON API (no key required).
        let faaUrl = "https://services.arcgis.com/P3ePLMYs2RVChkJx/arcgis/rest/services/Airspace_Boundary/FeatureServer/0/query?where=1%3D1&geometry=\(longitude),\(latitude)&geometryType=esriGeometryPoint&inSR=4326&spatialRel=esriSpatialRelIntersects&distance=55560&units=esriSRUnit_Meter&outFields=NAME,CLASS,LOCAL_TYPE,LOW_ALT,HIGH_ALT&returnGeometry=true&f=geojson"
        if let url = URL(string: faaUrl) {
            var request = URLRequest(url: url)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("UASReady-iOS-App/1.0", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 4
            if let (data, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse, http.statusCode == 200,
               let geoJson = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
               let features = geoJson["features"] as? [[String: Any]] {
                for (i, feature) in features.enumerated() {
                    let props = feature["properties"] as? [String: Any] ?? [:]
                    let name = (props["NAME"] as? String) ?? "Controlled Airspace"
                    let airClassStr = ((props["CLASS"] as? String) ?? "").uppercased()

                    let geom = feature["geometry"] as? [String: Any]
                    let geomType = geom?["type"] as? String
                    var polyPoints: [[Double]] = [] // [lat, lon]

                    let zoneType: AirspaceZoneType
                    if airClassStr.contains("B") || airClassStr.contains("C") || airClassStr.contains("D") {
                        zoneType = .authorizationZone
                    } else if airClassStr.contains("E") {
                        zoneType = .warningZone
                    } else if name.range(of: "RESTRICTED", options: .caseInsensitive) != nil ||
                              name.range(of: "PROHIBITED", options: .caseInsensitive) != nil {
                        zoneType = .restrictedZone
                    } else {
                        zoneType = .authorizationZone
                    }

                    if geomType == "Polygon", let coords = geom?["coordinates"] as? [[[Double]]], let ring = coords.first {
                        polyPoints = ring.compactMap { $0.count >= 2 ? [$0[1], $0[0]] : nil }
                    } else if geomType == "MultiPolygon", let coords = geom?["coordinates"] as? [[[[Double]]]],
                              let ring = coords.first?.first {
                        polyPoints = ring.compactMap { $0.count >= 2 ? [$0[1], $0[0]] : nil }
                    }

                    if !polyPoints.isEmpty {
                        if isPointInsidePolygon(lat: latitude, lon: longitude, poly: polyPoints) {
                            authRequired = true
                            if airClassStr.contains("B") { primaryClass = .classB }
                            else if airClassStr.contains("C") { primaryClass = .classC }
                            else if airClassStr.contains("D") { primaryClass = .classD }
                            else if airClassStr.contains("E") { primaryClass = .classESurface }
                            else { primaryClass = .classD }
                        }
                        zones.append(AirspaceZone(
                            id: "FAA-ARC-\(i)", name: name, type: zoneType,
                            centerLat: polyPoints.map { $0[0] }.reduce(0, +) / Double(polyPoints.count),
                            centerLon: polyPoints.map { $0[1] }.reduce(0, +) / Double(polyPoints.count),
                            radiusMeters: 5000.0, floorFt: 0.0, ceilingFt: 400.0,
                            description: "FAA Live Airspace: \(name) (\(airClassStr))",
                            polygonCoordinates: polyPoints))
                    }
                }
                if !zones.isEmpty { sourceName = "FAA ArcGIS Aeronautical Service" }
            }
        }

        // 2. Fallback regional aeronautical sectors within a 30 NM radius.
        let regionalSectors = Self.regionalAeronauticalSectors
        for sec in regionalSectors {
            let distKm = calculateDistanceNm(lat1: latitude, lon1: longitude, lat2: sec.lat, lon2: sec.lon) * 1.852
            if distKm <= 55.0 {
                let distToCenterNm = calculateDistanceNm(lat1: latitude, lon1: longitude, lat2: sec.lat, lon2: sec.lon)
                let radiusNm = sec.radiusMeters * 0.000539957
                let zoneId = "AERO-\(sec.name.replacingOccurrences(of: " ", with: "_"))"
                if !zones.contains(where: { $0.id == zoneId }) {
                    let poly = generateCirclePolygon(centerLat: sec.lat, centerLon: sec.lon, radiusMeters: sec.radiusMeters)
                    if distToCenterNm <= radiusNm && sec.type == .authorizationZone {
                        authRequired = true
                        primaryClass = sec.airClass
                    }
                    zones.append(AirspaceZone(
                        id: zoneId, name: sec.name, type: sec.type,
                        centerLat: sec.lat, centerLon: sec.lon, radiusMeters: sec.radiusMeters,
                        floorFt: 0.0, ceilingFt: 400.0, description: sec.desc, polygonCoordinates: poly))
                }
            }
        }

        let airspace = AirspaceInfo(
            primaryClass: primaryClass,
            controlledAirspaceAuthorizationRequired: authRequired,
            uasFacilityMapMaxAltitudeFt: uasfmCeiling,
            activeTfrs: [],
            zones: zones,
            notams: [NoticeToAirmen(
                id: "NOTAM-SUAS-GEN",
                text: "Unmanned aircraft must yield right-of-way to all manned aircraft operations (14 CFR § 107.37)",
                issuedEpochMs: now - 24 * 3600 * 1000)],
            specialUseAirspaceActive: false,
            nearestAirportCode: nil,
            nearestAirportDistanceNm: nil,
            timestampEpochMs: now,
            sourceName: sourceName,
            isStale: false
        )
        return .success(airspace)
    }

    // MARK: - Geometry helpers

    private func generateCirclePolygon(centerLat: Double, centerLon: Double, radiusMeters: Double, numPoints: Int = 24) -> [[Double]] {
        var points: [[Double]] = []
        let earthRadius = 6378137.0
        let latRad = centerLat * .pi / 180.0
        let lonRad = centerLon * .pi / 180.0
        let dOverR = radiusMeters / earthRadius
        for i in 0..<numPoints {
            let bearing = 2 * Double.pi * Double(i) / Double(numPoints)
            let pointLatRad = asin(sin(latRad) * cos(dOverR) + cos(latRad) * sin(dOverR) * cos(bearing))
            let pointLonRad = lonRad + atan2(sin(bearing) * sin(dOverR) * cos(latRad), cos(dOverR) - sin(latRad) * sin(pointLatRad))
            points.append([pointLatRad * 180.0 / .pi, pointLonRad * 180.0 / .pi])
        }
        return points
    }

    private func calculateDistanceNm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2) +
            cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        let distanceKm = 6371.0 * c
        return distanceKm * 0.539957
    }

    private func isPointInsidePolygon(lat: Double, lon: Double, poly: [[Double]]) -> Bool {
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

    private static let regionalAeronauticalSectors: [AeronauticalSector] = [
        AeronauticalSector(name: "Ontario (KONT) Class C Surface Area", code: "KONT", airportName: "Ontario Intl", lat: 34.0560, lon: -117.6012, radiusMeters: 9260.0, type: .authorizationZone, airClass: .classC, desc: "KONT Class C Surface to 5,000 ft MSL"),
        AeronauticalSector(name: "Riverside (KRAL) Class D Airspace", code: "KRAL", airportName: "Riverside Muni", lat: 33.9519, lon: -117.4451, radiusMeters: 7778.0, type: .authorizationZone, airClass: .classD, desc: "KRAL Class D Surface to 3,300 ft MSL"),
        AeronauticalSector(name: "Chino (KCNO) Class D Airspace", code: "KCNO", airportName: "Chino Airport", lat: 33.9747, lon: -117.6366, radiusMeters: 8890.0, type: .authorizationZone, airClass: .classD, desc: "KCNO Class D Surface to 2,700 ft MSL"),
        AeronauticalSector(name: "March ARB (KRIV) Class C Airspace", code: "KRIV", airportName: "March ARB", lat: 33.8807, lon: -117.2592, radiusMeters: 9260.0, type: .authorizationZone, airClass: .classC, desc: "KRIV Class C Surface to 5,000 ft MSL"),
        AeronauticalSector(name: "Fullerton (KFUL) Class D Airspace", code: "KFUL", airportName: "Fullerton Muni", lat: 33.8720, lon: -117.9799, radiusMeters: 7408.0, type: .authorizationZone, airClass: .classD, desc: "KFUL Class D Surface to 2,600 ft MSL"),
        AeronauticalSector(name: "John Wayne (KSNA) Class C Airspace", code: "KSNA", airportName: "John Wayne", lat: 33.6757, lon: -117.8682, radiusMeters: 9260.0, type: .authorizationZone, airClass: .classC, desc: "KSNA Class C Surface to 5,400 ft MSL"),
        AeronauticalSector(name: "Long Beach (KLGB) Class D Airspace", code: "KLGB", airportName: "Long Beach", lat: 33.8177, lon: -118.1516, radiusMeters: 8148.0, type: .authorizationZone, airClass: .classD, desc: "KLGB Class D Surface to 3,000 ft MSL"),
        AeronauticalSector(name: "Los Angeles (KLAX) Class B Surface Sector", code: "KLAX", airportName: "LAX Intl", lat: 33.9425, lon: -118.4081, radiusMeters: 11112.0, type: .authorizationZone, airClass: .classB, desc: "KLAX Class B Surface to 10,000 ft MSL"),
        AeronauticalSector(name: "San Diego (KSAN) Class B Surface Sector", code: "KSAN", airportName: "San Diego Intl", lat: 32.7336, lon: -117.1897, radiusMeters: 11112.0, type: .authorizationZone, airClass: .classB, desc: "KSAN Class B Surface to 10,000 ft MSL"),
        AeronauticalSector(name: "Prado Dam Wildlife Sensitive Area", code: "PRADO", airportName: "Prado Basin", lat: 33.8920, lon: -117.6350, radiusMeters: 4500.0, type: .warningZone, airClass: .classG, desc: "Environmental / Wildlife Warning Area")
    ]
}
