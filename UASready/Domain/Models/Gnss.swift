//
//  Gnss.swift
//  UASready
//
//  Ported from domain/model/GnssModel.kt
//

import Foundation

struct TerrainObstructionProfile: Codable, Sendable {
    let launchElevationMeters: Double
    let sectorMaskAngles: [Int: Double] // Azimuth (0,45,...,315) -> horizon angle degrees
    let averageHorizonMaskDeg: Double
    let maxObstructionDeg: Double
    let worstObstructionAzimuth: Int
    let terrainOcclusionPercent: Int
    let terrainClassification: String

    var launchElevationFt: Double { launchElevationMeters * 3.28084 }

    static func fromSectorAngles(
        launchElevationMeters: Double,
        sectorMaskAngles: [Int: Double]
    ) -> TerrainObstructionProfile {
        let angles = Array(sectorMaskAngles.values)
        let avg = angles.isEmpty ? 0.0 : angles.reduce(0, +) / Double(angles.count)
        let maxEntry = sectorMaskAngles.max { $0.value < $1.value }
        let maxDeg = maxEntry?.value ?? 0.0
        let worstAz = maxEntry?.key ?? 0

        // Standard receiver elevation mask is 10°. Any obstruction > 10° occludes sky fraction.
        var totalOcclusionFraction = 0.0
        for angle in angles {
            let excess = Swift.max(0.0, angle - 10.0)
            totalOcclusionFraction += (excess / 80.0) // 80° maximum effective sky span (10° to 90°)
        }
        let avgOcclusionFraction = angles.isEmpty ? 0.0 : totalOcclusionFraction / Double(angles.count)
        let occlusionPercent = min(90, max(0, Int((avgOcclusionFraction * 100.0).rounded())))

        let classification: String
        switch maxDeg {
        case let d where d <= 12.0: classification = "Open Horizon"
        case let d where d <= 25.0: classification = "Moderate Ridge / Hill"
        case let d where d <= 40.0: classification = "Steep Terrain / Valley"
        default: classification = "Deep Canyon / Gorge"
        }

        return TerrainObstructionProfile(
            launchElevationMeters: launchElevationMeters,
            sectorMaskAngles: sectorMaskAngles,
            averageHorizonMaskDeg: (avg * 10.0).rounded() / 10.0,
            maxObstructionDeg: (maxDeg * 10.0).rounded() / 10.0,
            worstObstructionAzimuth: worstAz,
            terrainOcclusionPercent: occlusionPercent,
            terrainClassification: classification
        )
    }

    static func defaultOpenSky(elevationFt: Double = 500.0) -> TerrainObstructionProfile {
        let openSectors: [Int: Double] = [
            0: 3.0, 45: 3.0, 90: 3.0, 135: 3.0,
            180: 3.0, 225: 3.0, 270: 3.0, 315: 3.0
        ]
        return fromSectorAngles(launchElevationMeters: elevationFt / 3.28084, sectorMaskAngles: openSectors)
    }
}

struct GnssEstimation: Codable, Sendable {
    let visibleSatellitesCount: Int
    let lockedSatellitesCount: Int
    var terrainOccludedSatellitesCount: Int = 0
    let estimatedHdop: Double
    let signalIntegrityPercent: Int
    var has3dFix: Bool = true
    var isHomePointStable: Bool = true
    var terrainProfile: TerrainObstructionProfile? = nil
    var constellationsTracked: [String] = ["GPS", "GLONASS", "Galileo", "BeiDou"]

    static func estimate(
        latitude: Double,
        elevationFt: Double,
        kpIndex: Double,
        terrainProfile: TerrainObstructionProfile? = nil
    ) -> GnssEstimation {
        // 1. Base multi-constellation satellite density
        let latRad = abs(latitude) * .pi / 180.0
        let baseSatellites = 28.0 + 4.0 * sin(latRad * 2)

        // 2. Geometric horizon advantage by elevation
        let elevationBonus = min(3.0, max(-3.0, (elevationFt - 500.0) / 2500.0))
        let rawVisible = min(38, max(16, Int((baseSatellites + elevationBonus).rounded())))

        // 3. Terrain shading / viewshed horizon occlusion
        let terrainOcclusionRate = Double(terrainProfile?.terrainOcclusionPercent ?? 0) / 100.0
        let terrainOccludedCount = max(0, Int((Double(rawVisible) * terrainOcclusionRate).rounded()))
        let unoccludedVisible = max(4, rawVisible - terrainOccludedCount)

        // 4. Ionospheric scintillation attenuation based on NOAA SWPC planetary Kp index
        let scintillationLossRate: Double
        switch kpIndex {
        case let k where k < 3.0: scintillationLossRate = 0.0
        case let k where k < 4.0: scintillationLossRate = (k - 2.0) * 0.05
        case let k where k < 5.0: scintillationLossRate = 0.10 + (k - 4.0) * 0.10
        case let k where k < 6.0: scintillationLossRate = 0.20 + (k - 5.0) * 0.15
        case let k where k < 7.0: scintillationLossRate = 0.35 + (k - 6.0) * 0.20
        case let k where k < 8.0: scintillationLossRate = 0.55 + (k - 7.0) * 0.15
        default: scintillationLossRate = 0.70 + min(0.20, (kpIndex - 8.0) * 0.15)
        }

        let lockedCount = max(0, Int((Double(unoccludedVisible) * (1.0 - scintillationLossRate)).rounded()))

        // 5. Horizontal Dilution of Precision (HDOP)
        let terrainHdopInflation: Double
        if let tp = terrainProfile, tp.maxObstructionDeg > 20.0 {
            terrainHdopInflation = ((tp.maxObstructionDeg - 20.0) / 30.0) * 0.6
        } else {
            terrainHdopInflation = 0.0
        }

        let baseHdop: Double
        switch lockedCount {
        case let c where c >= 22: baseHdop = 0.7 + (kpIndex * 0.05)
        case let c where c >= 16: baseHdop = 0.9 + (kpIndex * 0.08)
        case let c where c >= 12: baseHdop = 1.2 + (kpIndex * 0.10)
        case let c where c >= 8: baseHdop = 1.7 + (kpIndex * 0.15)
        case let c where c >= 5: baseHdop = 2.6 + (kpIndex * 0.20)
        default: baseHdop = 4.5 + (kpIndex * 0.30)
        }

        let estimatedHdop = min(9.9, max(0.6, baseHdop + terrainHdopInflation))
        let roundedHdop = (estimatedHdop * 10.0).rounded() / 10.0

        let integrity = min(100, max(10, Int((((1.0 - scintillationLossRate) * (1.0 - terrainOcclusionRate * 0.5)) * 100.0).rounded())))
        let has3dFix = lockedCount >= 4
        let homePointStable = lockedCount >= 10 && roundedHdop <= 2.0

        return GnssEstimation(
            visibleSatellitesCount: rawVisible,
            lockedSatellitesCount: lockedCount,
            terrainOccludedSatellitesCount: terrainOccludedCount,
            estimatedHdop: roundedHdop,
            signalIntegrityPercent: integrity,
            has3dFix: has3dFix,
            isHomePointStable: homePointStable,
            terrainProfile: terrainProfile
        )
    }
}
