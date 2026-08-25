//
//  Time.swift
//  UASready
//
//  Epoch-millisecond helpers mirroring Kotlin's System.currentTimeMillis()
//  so the rules engine arithmetic ports over byte-for-byte.
//

import Foundation

/// Current wall-clock time as epoch milliseconds (matches Kotlin `System.currentTimeMillis()`).
func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000.0) }

extension Int64 {
    /// Interprets `self` as epoch milliseconds and formats as `HH:mm` in the device's local timezone.
    func asClockTime() -> String {
        let date = Date(timeIntervalSince1970: Double(self) / 1000.0)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
