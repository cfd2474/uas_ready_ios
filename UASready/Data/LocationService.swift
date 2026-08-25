//
//  LocationService.swift
//  UASready
//
//  Ported from data/location/DeviceLocationManager.kt using CoreLocation.
//

import Foundation
import CoreLocation
import MapKit

@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var locationContinuation: CheckedContinuation<CLLocation?, Never>?
    private var authContinuation: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    var hasLocationPermission: Bool {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: return true
        default: return false
        }
    }

    /// Requests authorization if not yet determined, then returns an enriched LocationInfo (or nil).
    func getCurrentLocation() async -> LocationInfo? {
        if manager.authorizationStatus == .notDetermined {
            await requestAuthorization()
        }
        guard hasLocationPermission else { return nil }

        guard let location = await requestSingleUpdate() else { return nil }
        return await locationToLocationInfo(location)
    }

    private func requestAuthorization() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            authContinuation = continuation
            manager.requestWhenInUseAuthorization()
        }
    }

    private func requestSingleUpdate() async -> CLLocation? {
        await withCheckedContinuation { (continuation: CheckedContinuation<CLLocation?, Never>) in
            locationContinuation = continuation
            manager.requestLocation()
        }
    }

    private func locationToLocationInfo(_ location: CLLocation) async -> LocationInfo {
        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude
        let altMeters = location.verticalAccuracy >= 0 ? location.altitude : 206.0
        let elevationFt = altMeters * 3.28084
        let accuracy = location.horizontalAccuracy >= 0 ? Float(location.horizontalAccuracy) : 5.0

        let displayName = await reverseGeocode(lat: lat, lon: lon)
        CtafLookup.shared.initialize()
        let ctaf = CtafLookup.shared.findNearestCtaf(lat: lat, lon: lon)

        return LocationInfo(
            latitude: lat,
            longitude: lon,
            elevationFt: elevationFt,
            displayName: displayName,
            accuracyMeters: accuracy,
            isGpsDerived: true,
            ctafFrequency: ctaf?.frequencyMhz,
            ctafType: ctaf?.type,
            nearestAirportIdent: ctaf?.ident,
            nearestAirportName: ctaf?.name,
            nearestAirportDistanceNm: ctaf?.distanceNm
        )
    }

    private func reverseGeocode(lat: Double, lon: Double) async -> String {
        let fallback = String(format: "%.4f° N, %.4f° W", lat, abs(lon))
        let location = CLLocation(latitude: lat, longitude: lon)
        guard let request = MKReverseGeocodingRequest(location: location) else { return fallback }

        let mapItems: [MKMapItem] = await withCheckedContinuation { continuation in
            request.getMapItems { items, _ in
                continuation.resume(returning: items ?? [])
            }
        }

        guard let representations = mapItems.first?.addressRepresentations else { return fallback }
        // cityWithContext yields "City, ST" in the US (e.g. "Corona, CA").
        return representations.cityWithContext ?? representations.cityName ?? fallback
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus != .notDetermined {
            authContinuation?.resume()
            authContinuation = nil
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        locationContinuation?.resume(returning: locations.last)
        locationContinuation = nil
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationContinuation?.resume(returning: nil)
        locationContinuation = nil
    }
}
