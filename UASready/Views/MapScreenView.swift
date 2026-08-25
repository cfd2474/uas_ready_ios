//
//  MapScreenView.swift
//  UASready
//
//  Tactical aeronautical airspace map, ported from ui/screens/MapScreen.kt using MapKit.
//  Shows colored airspace sector overlays within 30 NM, tap-to-inspect intersection
//  layers, basemap style switching, and a bottom GNSS/CTAF telemetry bar.
//

import SwiftUI
import MapKit

/// Result of tapping the map: the tapped point plus every airspace layer containing it.
private struct AirspaceInspection: Identifiable {
    let id = UUID()
    let coordinate: CLLocationCoordinate2D
    let zones: [AirspaceZone]
}

private enum BasemapStyle: String, CaseIterable, Identifiable {
    case standard = "Street"
    case hybrid = "Hybrid"
    case imagery = "Satellite"

    var id: String { rawValue }

    var mapStyle: MapStyle {
        switch self {
        case .standard: return .standard(elevation: .flat)
        case .hybrid: return .hybrid
        case .imagery: return .imagery
        }
    }
}

extension AirspaceZoneType {
    /// Sector color scheme matching the Android tactical map legend.
    var overlayColor: Color {
        switch self {
        case .restrictedZone: return .red
        case .authorizationZone: return .blue
        case .warningZone: return .orange
        case .altitudeZone: return .cyan
        case .specialUse: return Color(red: 1.0, green: 0.55, blue: 0.0)
        }
    }

    var badgeText: String {
        switch self {
        case .restrictedZone: return "RESTRICTED"
        case .authorizationZone: return "AUTHORIZATION"
        case .warningZone: return "WARNING"
        case .altitudeZone: return "ALTITUDE"
        case .specialUse: return "SPECIAL USE"
        }
    }
}

struct MapScreenView: View {
    @Bindable var model: AppModel

    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var basemap: BasemapStyle = .standard
    @State private var inspection: AirspaceInspection?

    private var launchCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: model.currentLocation.latitude,
                               longitude: model.currentLocation.longitude)
    }

    private var zones: [AirspaceZone] {
        model.airspaceInfo?.zones.filter { $0.polygonCoordinates.count >= 3 } ?? []
    }

    var body: some View {
        NavigationStack {
            MapReader { proxy in
                Map(position: $cameraPosition) {
                    // Airspace sector overlays
                    ForEach(zones) { zone in
                        let coords = zone.polygonCoordinates.map {
                            CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1])
                        }
                        MapPolygon(coordinates: coords)
                            .foregroundStyle(zone.type.overlayColor.opacity(0.18))
                            .stroke(zone.type.overlayColor, lineWidth: 2)
                    }

                    // Launch point
                    Annotation("Launch Point", coordinate: launchCoordinate) {
                        ZStack {
                            Circle().fill(.green.opacity(0.25)).frame(width: 34, height: 34)
                            QuadcopterTopShape()
                                .frame(width: 14, height: 14)
                                .foregroundStyle(.green)
                                .padding(5)
                                .background(Circle().fill(.white))
                        }
                    }

                    UserAnnotation()
                }
                .mapStyle(basemap.mapStyle)
                .mapControls {
                    MapUserLocationButton()
                    MapCompass()
                    MapScaleView()
                }
                .onTapGesture { screenPoint in
                    guard let coordinate = proxy.convert(screenPoint, from: .local) else { return }
                    let overlapping = zones.filter {
                        $0.contains(lat: coordinate.latitude, lon: coordinate.longitude)
                    }
                    inspection = AirspaceInspection(coordinate: coordinate, zones: overlapping)
                }
            }
            .overlay(alignment: .top) { disclaimerBanner }
            .overlay(alignment: .bottom) { telemetryBar }
            .sheet(item: $inspection) { inspect in
                InspectionSheet(inspection: inspect)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .navigationTitle("Airspace Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("Basemap", selection: $basemap) {
                        ForEach(BasemapStyle.allCases) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
            .onAppear { centerOnLaunchPoint() }
            .onChange(of: model.currentLocation) { centerOnLaunchPoint() }
            .task {
                // Ensure airspace zones are loaded if the user lands here first.
                if model.airspaceInfo == nil && !model.isLiveLoading {
                    await model.fetchLiveData()
                }
            }
        }
    }

    private func centerOnLaunchPoint() {
        // ~30 NM radius view (≈ 1 degree of latitude).
        cameraPosition = .region(MKCoordinateRegion(
            center: launchCoordinate,
            span: MKCoordinateSpan(latitudeDelta: 1.0, longitudeDelta: 1.0)))
    }

    // MARK: - Overlays

    private var disclaimerBanner: some View {
        Text("Aeronautical Airspace within 30 NM radius")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.top, 8)
    }

    private var telemetryBar: some View {
        HStack(spacing: 16) {
            if let gnss = model.estimatedGnss {
                Label("\(gnss.lockedSatellitesCount) sats", systemImage: "antenna.radiowaves.left.and.right")
                Label(String(format: "HDOP %.1f", gnss.estimatedHdop), systemImage: "scope")
            }
            Label(model.currentLocation.ctafDisplay, systemImage: "dot.radiowaves.left.and.right")
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .font(.caption2.weight(.medium))
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
    }
}

#Preview {
    let model = AppModel()
    // Mock zones around the default Corona, CA location for visual verification.
    let circle: (Double, Double, Double) -> [[Double]] = { lat, lon, radiusDeg in
        (0..<24).map { i in
            let a = 2 * Double.pi * Double(i) / 24
            return [lat + radiusDeg * cos(a), lon + radiusDeg * sin(a) / cos(lat * .pi / 180)]
        }
    }
    model.airspaceInfo = AirspaceInfo(
        primaryClass: .classC,
        controlledAirspaceAuthorizationRequired: true,
        zones: [
            AirspaceZone(id: "z1", name: "Ontario (KONT) Class C", type: .authorizationZone,
                         centerLat: 34.0560, centerLon: -117.6012, radiusMeters: 9260,
                         description: "KONT Class C Surface to 5,000 ft MSL",
                         polygonCoordinates: circle(34.0560, -117.6012, 0.083)),
            AirspaceZone(id: "z2", name: "Chino (KCNO) Class D", type: .authorizationZone,
                         centerLat: 33.9747, centerLon: -117.6366, radiusMeters: 8890,
                         description: "KCNO Class D Surface to 2,700 ft MSL",
                         polygonCoordinates: circle(33.9747, -117.6366, 0.080)),
            AirspaceZone(id: "z3", name: "Prado Dam Wildlife Area", type: .warningZone,
                         centerLat: 33.8920, centerLon: -117.6350, radiusMeters: 4500,
                         description: "Environmental / Wildlife Warning Area",
                         polygonCoordinates: circle(33.8920, -117.6350, 0.040)),
            AirspaceZone(id: "z4", name: "R-2535 Restricted Area", type: .restrictedZone,
                         centerLat: 33.79, centerLon: -117.45, radiusMeters: 5000,
                         description: "Military restricted airspace",
                         polygonCoordinates: circle(33.79, -117.45, 0.045))
        ])
    model.estimatedGnss = GnssEstimation.estimate(latitude: 33.87, elevationFt: 500, kpIndex: 2)
    return MapScreenView(model: model)
}

/// Multi-layer airspace intersection drawer shown after tapping the map.
private struct InspectionSheet: View {
    let inspection: AirspaceInspection

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(inspection.zones.isEmpty
                     ? "UNCONTROLLED AIRSPACE"
                     : "AIRSPACE INTERSECTIONS (\(inspection.zones.count) LAYERS)")
                    .font(.headline)
                Text(String(format: "%.4f°N, %.4f°W",
                            inspection.coordinate.latitude,
                            abs(inspection.coordinate.longitude)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if inspection.zones.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Class G (Uncontrolled)", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                    Text("No controlled airspace sectors intersect this point. Operations up to 400 ft AGL do not require prior FAA authorization.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(inspection.zones) { zone in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(zone.type.badgeText)
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 8).padding(.vertical, 3)
                                        .background(zone.type.overlayColor, in: Capsule())
                                    Spacer(minLength: 0)
                                    if let ceiling = zone.ceilingFt {
                                        Text(String(format: "SFC–%.0f ft", ceiling))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Text(zone.name)
                                    .font(.subheadline.weight(.semibold))
                                if !zone.description.isEmpty {
                                    Text(zone.description)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
    }
}
