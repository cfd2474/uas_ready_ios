//
//  FlightWindow.swift
//  UASready
//
//  Ported from domain/model/FlightWindow.kt
//

import Foundation

struct FlightWindow: Codable, Sendable, Equatable {
    let startEpochMs: Int64
    let endEpochMs: Int64

    var durationMinutes: Int64 {
        max(0, endEpochMs - startEpochMs) / (60 * 1000)
    }

    /// Generates sampling timestamps throughout the flight window to evaluate forecast conditions.
    func getSamplingIntervals(intervalMinutes: Int = 30) -> [Int64] {
        if endEpochMs <= startEpochMs { return [startEpochMs] }
        var intervals: [Int64] = []
        let stepMs = Int64(intervalMinutes) * 60 * 1000
        var current = startEpochMs
        while current < endEpochMs {
            intervals.append(current)
            current += stepMs
        }
        if !intervals.contains(endEpochMs) {
            intervals.append(endEpochMs)
        }
        return intervals
    }

    static func defaultTwoHours(fromMs: Int64 = nowMs()) -> FlightWindow {
        FlightWindow(startEpochMs: fromMs, endEpochMs: fromMs + 2 * 60 * 60 * 1000)
    }
}
