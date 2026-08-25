//
//  AppModel.swift
//  UASready
//
//  Observable app state + telemetry orchestration.
//  Ported from ui/viewmodel/MainViewModel.kt (core MVP subset).
//

import Foundation
import Observation
import SwiftUI

/// App appearance mode, mirroring Android's AppThemeMode (AUTO / DARK / LIGHT).
enum AppThemeMode: String, Codable, CaseIterable, Identifiable {
    case auto = "AUTO"
    case light = "LIGHT"
    case dark = "DARK"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "System (Auto)"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// nil defers to the system appearance.
    var colorScheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
@Observable
final class AppModel {
    // Fleet & pilot
    var selectedAircraft: Aircraft = Aircraft.getDefault()
    var allAircraft: [Aircraft] = Aircraft.presets
    var currentPilot: Pilot = Pilot.getDefault()
    var isPilotSelectionPending: Bool = true
    /// First-run step 1 of 2: primary airframe must be confirmed before pilot selection.
    var isAircraftSelectionPending: Bool = true

    // Appearance
    var themeMode: AppThemeMode = .auto

    // Flight parameters
    var currentLocation: LocationInfo = LocationInfo.defaultLocation()
    var flightWindow: FlightWindow = FlightWindow.defaultTwoHours()
    var plannedAltitudeAglFt: Double = 400.0

    // Telemetry results
    var isLiveLoading: Bool = false
    var liveErrorMessage: String?
    var assessmentResult: AssessmentResult?
    var weatherObservation: WeatherObservation?
    var weatherForecast: WeatherForecast?
    var spaceWeather: SpaceWeather?
    var airspaceInfo: AirspaceInfo?
    var estimatedGnss: GnssEstimation?
    var terrainProfile: TerrainObstructionProfile?
    var sunData: SunData?
    var lastTelemetryUpdateEpochMs: Int64 = nowMs()

    // Services
    private let weatherService = WeatherService()
    private let spaceWeatherService = SpaceWeatherService()
    private let solarService = SolarService()
    private let airspaceService = AirspaceService()
    private let terrainService = TerrainService()
    private let locationService = LocationService()
    private let engine = AssessmentEngine()

    // Persistence keys (mirrors Android's uas_ready_aircraft_prefs / uas_ready_setup_prefs)
    private static let customAircraftKey = "custom_aircraft_list"
    private static let selectedAircraftKey = "selected_aircraft_id"
    private static let pilotAuthorityKey = "pilot_authority"
    private static let themeModeKey = "theme_mode"

    /// Auto-refreshes telemetry when its age reaches 10 minutes (checked every 10 s, as on Android).
    private var autoRefreshTask: Task<Void, Never>?

    init() {
        CtafLookup.shared.initialize()
        loadCustomAircraft()
        restoreSelectedAircraft()
        restorePilotAndTheme()
        startAutoRefresh()
    }

    /// Sets the operating authority. On first run this completes onboarding and kicks off the first fetch;
    /// afterwards (from Settings) it re-runs the assessment under the new authority.
    func setPilotAuthority(_ authority: PilotAuthorityType) {
        let wasPending = isPilotSelectionPending
        currentPilot = Pilot(activeAuthority: authority)
        isPilotSelectionPending = false
        UserDefaults.standard.set(authority.rawValue, forKey: Self.pilotAuthorityKey)
        if wasPending {
            Task { await refreshGpsLocation(silent: true); await fetchLiveData() }
        } else {
            Task { await fetchLiveData() }
        }
    }

    func setThemeMode(_ mode: AppThemeMode) {
        themeMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Self.themeModeKey)
    }

    /// Completes first-run step 1: confirms the primary airframe and advances to pilot selection.
    func confirmFirstTimeAircraft(id: String) {
        if let aircraft = allAircraft.first(where: { $0.id == id }) {
            selectedAircraft = aircraft
            UserDefaults.standard.set(aircraft.id, forKey: Self.selectedAircraftKey)
        }
        isAircraftSelectionPending = false
    }

    private func restorePilotAndTheme() {
        if let rawAuthority = UserDefaults.standard.string(forKey: Self.pilotAuthorityKey),
           let authority = PilotAuthorityType(rawValue: rawAuthority) {
            currentPilot = Pilot(activeAuthority: authority)
            isPilotSelectionPending = false
            // Initial setup already completed on a previous launch.
            isAircraftSelectionPending = false
        }
        if let rawTheme = UserDefaults.standard.string(forKey: Self.themeModeKey),
           let mode = AppThemeMode(rawValue: rawTheme) {
            themeMode = mode
        }
    }

    private func startAutoRefresh() {
        autoRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard let self else { return }
                if !self.isPilotSelectionPending && !self.isLiveLoading {
                    let elapsed = nowMs() - self.lastTelemetryUpdateEpochMs
                    if elapsed >= 10 * 60 * 1000 {
                        await self.fetchLiveData()
                    }
                }
            }
        }
    }

    func selectAircraft(id: String) {
        guard let aircraft = allAircraft.first(where: { $0.id == id }) else { return }
        selectedAircraft = aircraft
        UserDefaults.standard.set(aircraft.id, forKey: Self.selectedAircraftKey)
        if !isPilotSelectionPending { Task { await fetchLiveData() } }
    }

    /// Adds (or replaces by id) a custom aircraft profile, selects it, and persists.
    func saveCustomAircraft(_ aircraft: Aircraft) {
        if let index = allAircraft.firstIndex(where: { $0.id == aircraft.id }) {
            allAircraft[index] = aircraft
        } else {
            allAircraft.append(aircraft)
        }
        selectedAircraft = aircraft
        persistCustomAircraft()
        UserDefaults.standard.set(aircraft.id, forKey: Self.selectedAircraftKey)
        if !isPilotSelectionPending { Task { await fetchLiveData() } }
    }

    /// Deletes a custom profile; reverts selection to the default preset if it was selected.
    func deleteCustomAircraft(id: String) {
        guard allAircraft.contains(where: { $0.id == id && $0.isCustom }) else { return }
        allAircraft.removeAll { $0.id == id }
        persistCustomAircraft()
        if selectedAircraft.id == id {
            selectedAircraft = Aircraft.getDefault()
            UserDefaults.standard.set(selectedAircraft.id, forKey: Self.selectedAircraftKey)
            if !isPilotSelectionPending { Task { await fetchLiveData() } }
        }
    }

    private func persistCustomAircraft() {
        let customList = allAircraft.filter { $0.isCustom }
        if let data = try? JSONEncoder().encode(customList) {
            UserDefaults.standard.set(data, forKey: Self.customAircraftKey)
        }
    }

    private func loadCustomAircraft() {
        guard let data = UserDefaults.standard.data(forKey: Self.customAircraftKey),
              let customList = try? JSONDecoder().decode([Aircraft].self, from: data) else { return }
        allAircraft.append(contentsOf: customList)
    }

    private func restoreSelectedAircraft() {
        guard let savedId = UserDefaults.standard.string(forKey: Self.selectedAircraftKey),
              let saved = allAircraft.first(where: { $0.id == savedId }) else { return }
        selectedAircraft = saved
    }

    func updateFlightWindow(startMs: Int64, endMs: Int64) {
        flightWindow = FlightWindow(startEpochMs: startMs, endEpochMs: endMs)
        if !isPilotSelectionPending { Task { await fetchLiveData() } }
    }

    /// Attempts to acquire a GPS fix; enriches location with reverse geocode + CTAF.
    func refreshGpsLocation(silent: Bool = false) async {
        if let gpsLoc = await locationService.getCurrentLocation() {
            currentLocation = gpsLoc
        }
    }

    /// Fetches all live telemetry feeds and runs the deterministic assessment engine.
    func fetchLiveData() async {
        isLiveLoading = true
        liveErrorMessage = nil

        if let gpsLoc = await locationService.getCurrentLocation() {
            currentLocation = gpsLoc
        }

        let lat = currentLocation.latitude
        let lon = currentLocation.longitude

        // Concurrent telemetry fetches.
        async let weatherAsync = weatherService.getWeatherData(latitude: lat, longitude: lon)
        async let spaceAsync = spaceWeatherService.getSpaceWeather()
        async let airspaceAsync = airspaceService.getAirspaceInfo(latitude: lat, longitude: lon)
        async let terrainAsync = terrainService.getTerrainProfile(latitude: lat, longitude: lon)
        let sun = solarService.calculateSunData(latitude: lat, longitude: lon)

        let weatherResult = await weatherAsync
        let spaceResult = await spaceAsync
        let airspaceResult = await airspaceAsync
        let terrainResult = await terrainAsync

        let weatherPair = try? weatherResult.get()
        let space = try? spaceResult.get()
        let airspace = try? airspaceResult.get()
        let terrain = try? terrainResult.get()

        let gnss: GnssEstimation? = space.map {
            GnssEstimation.estimate(
                latitude: lat,
                elevationFt: currentLocation.elevationFt,
                kpIndex: $0.currentKpIndex,
                terrainProfile: terrain)
        }

        // Roll a stale flight window forward to a fresh two-hour window.
        let now = nowMs()
        let activeWindow = flightWindow.startEpochMs < now - 60_000
            ? FlightWindow.defaultTwoHours(fromMs: now)
            : flightWindow

        let hasInternet = weatherResult.isSuccess || spaceResult.isSuccess

        let context = AssessmentContext(
            aircraft: selectedAircraft,
            pilot: currentPilot,
            weather: weatherPair?.0,
            forecast: weatherPair?.1,
            spaceWeather: space,
            airspace: airspace,
            sunData: sun,
            flightWindow: activeWindow,
            location: currentLocation,
            gnss: gnss,
            terrainProfile: terrain,
            plannedAltitudeAglFt: plannedAltitudeAglFt,
            hasInternetConnection: hasInternet
        )

        let assessment = engine.assess(context)

        // Publish results.
        assessmentResult = assessment
        weatherObservation = weatherPair?.0
        weatherForecast = weatherPair?.1
        self.spaceWeather = space
        airspaceInfo = airspace
        estimatedGnss = gnss
        terrainProfile = terrain
        sunData = sun
        flightWindow = activeWindow
        lastTelemetryUpdateEpochMs = nowMs()
        liveErrorMessage = weatherResult.isFailure ? "Live Weather Fetch Failed" : nil
        isLiveLoading = false
    }
}

private extension Result {
    var isSuccess: Bool { if case .success = self { return true }; return false }
    var isFailure: Bool { !isSuccess }
}
