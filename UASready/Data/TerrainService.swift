//
//  TerrainService.swift
//  UASready
//
//  Ported from data/repository/TerrainRepository.kt — radial DEM viewshed sampling
//  via the Open-Meteo elevation API to estimate GNSS horizon occlusion.
//

import Foundation

enum TerrainServiceError: Error {
    case httpError(Int)
    case incompleteResponse
}

struct TerrainService {
    private static let earthRadiusMeters = 6371000.0
    private static let azimuths = [0, 45, 90, 135, 180, 225, 270, 315] // N, NE, E, SE, S, SW, W, NW
    private static let radialDistancesMeters = [1500.0, 3000.0]

    func getTerrainProfile(latitude: Double, longitude: Double) async -> Result<TerrainObstructionProfile, Error> {
        // 1. Generate radial sampling points (center + 8 directions x 2 distances = 17 points)
        var samplePoints: [(Double, Double)] = [(latitude, longitude)] // Index 0 is the launch location
        var azimuthMap: [(Int, Double)] = [] // (azimuth, distance)

        for az in Self.azimuths {
            for dist in Self.radialDistancesMeters {
                samplePoints.append(destinationPoint(latDeg: latitude, lonDeg: longitude,
                                                     distanceMeters: dist, bearingDeg: Double(az)))
                azimuthMap.append((az, dist))
            }
        }

        let latsParam = samplePoints.map { String(format: "%.5f", $0.0) }.joined(separator: ",")
        let lonsParam = samplePoints.map { String(format: "%.5f", $0.1) }.joined(separator: ",")
        let urlString = "https://api.open-meteo.com/v1/elevation?latitude=\(latsParam)&longitude=\(lonsParam)"

        guard let url = URL(string: urlString) else {
            return .failure(TerrainServiceError.incompleteResponse)
        }
        var request = URLRequest(url: url)
        request.setValue("UASReady-Preflight/1.2", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 4

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return .failure(TerrainServiceError.httpError(http.statusCode))
            }
            guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let elevations = (json["elevation"] as? [Any])?.compactMap({ ($0 as? NSNumber)?.doubleValue }),
                  elevations.count >= samplePoints.count else {
                return .failure(TerrainServiceError.incompleteResponse)
            }

            let centerElevationMeters = elevations[0]
            var sectorAngles: [Int: Double] = [:]
            for az in Self.azimuths { sectorAngles[az] = 0.0 }

            // 2. Horizon mask per sector: worst positive elevation angle across radial distances.
            for (i, entry) in azimuthMap.enumerated() {
                let (az, dist) = entry
                let deltaElev = elevations[i + 1] - centerElevationMeters
                let angleDeg = atan2(deltaElev, dist) * 180.0 / .pi
                sectorAngles[az] = max(sectorAngles[az] ?? 0.0, max(0.0, angleDeg))
            }

            let profile = TerrainObstructionProfile.fromSectorAngles(
                launchElevationMeters: centerElevationMeters,
                sectorMaskAngles: sectorAngles)
            return .success(profile)
        } catch {
            return .failure(error)
        }
    }

    /// Great-circle destination point from a start coordinate, distance, and bearing.
    private func destinationPoint(latDeg: Double, lonDeg: Double, distanceMeters: Double, bearingDeg: Double) -> (Double, Double) {
        let latRad = latDeg * .pi / 180.0
        let lonRad = lonDeg * .pi / 180.0
        let bearingRad = bearingDeg * .pi / 180.0
        let angularDist = distanceMeters / Self.earthRadiusMeters

        let destLatRad = asin(sin(latRad) * cos(angularDist) + cos(latRad) * sin(angularDist) * cos(bearingRad))
        let destLonRad = lonRad + atan2(
            sin(bearingRad) * sin(angularDist) * cos(latRad),
            cos(angularDist) - sin(latRad) * sin(destLatRad))

        return (destLatRad * 180.0 / .pi, destLonRad * 180.0 / .pi)
    }
}
