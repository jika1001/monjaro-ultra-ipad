import SwiftUI
import MapKit
import UIKit
import WebKit

enum MapEngineMode: String, CaseIterable, Identifiable {
    case mapboxNight = "Mapbox"
    case mapboxSat = "Satellite"
    case tactical = "3D Vector"
    case apple = "Apple"
    var id: String { rawValue }
}

/// Right 67% Full-Bleed Tesla V12 Map Canvas with live MKLocalSearch, ETA routing,
/// 3D / Satellite switching, and Tesla-style top-right status bar.
struct TeslaMapCanvasView: View {
    @EnvironmentObject var obd: OBD2Manager
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var radar: TrafficCameraManager
    @EnvironmentObject var cockpit: CockpitIntelligenceManager
    @Binding var focusedCamera: TrafficCameraItem?
    let onOpenRadar: () -> Void
    @Environment(\.openURL) private var openURL

    @State private var cameraPosition: MapCameraPosition = .userLocation(followsHeading: true, fallback: .automatic)
    @State private var useSatellite: Bool = false
    @State private var mapEngine: MapEngineMode = .mapboxNight
    @State private var searchQuery: String = ""
    @State private var searchResults: [MKMapItem] = []
    @State private var selectedItem: MKMapItem? = nil
    @State private var activeRoute: MKRoute? = nil
    @State private var mapboxRoute: MapboxRouteResult? = nil
    @State private var isSearching: Bool = false
    @State private var now = Date()
    @State private var selectedRadar: TrafficCameraItem? = nil
    @State private var recenterToken: Int = 0

    private let clockTimer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    private var currentNativeLayerStyle: NativeMapLayerStyle {
        switch mapEngine {
        case .mapboxNight: return useSatellite ? .mapboxDay : .mapboxNight
        case .mapboxSat: return .mapboxSatellite
        case .tactical: return useSatellite ? .openFreeMapLiberty : .openFreeMapDark
        case .apple: return .mapboxNight
        }
    }

    var body: some View {
        ZStack {
            // Edge-to-Edge 100% Native 120Hz Map Engines (Mapbox Night / Mapbox Satellite / 3D Vector / Apple Maps)
            if mapEngine != .apple {
                TacticalMapLibreView(
                    userCoordinate: location.coordinate,
                    headingDegrees: location.headingDegrees,
                    cameras: radar.showCamerasOnMap ? radar.cameras : [],
                    focusedCamera: focusedCamera,
                    routeCoordinates: activeRouteCoordinates,
                    destinationCoordinate: selectedItem?.placemark.coordinate,
                    mapStyle: currentNativeLayerStyle,
                    recenterToken: recenterToken,
                    onSelectCamera: { cam in selectedRadar = cam }
                )
                .ignoresSafeArea()
            } else {
            Map(position: $cameraPosition) {
                UserAnnotation()
                if let selected = selectedItem {
                    Marker(selected.name ?? "الوجهة", coordinate: selected.placemark.coordinate)
                        .tint(LiquidGlass.iceBlue)
                }
                if let parked = cockpit.parkedSpot {
                    Marker("موقع المونجارو", systemImage: "car.fill", coordinate: parked.coordinate)
                        .tint(LiquidGlass.emerald)
                }
                if let route = activeRoute {
                    MapPolyline(route.polyline)
                        .stroke(LiquidGlass.iceBlue, lineWidth: 6)
                }
                if radar.showCamerasOnMap {
                    ForEach(radar.cameras) { cam in
                        Annotation(cam.type.arabicTitle, coordinate: cam.coordinate) {
                            Button { selectedRadar = cam } label: {
                                ZStack {
                                    Circle().fill(cam.type.tintColor).frame(width: 28, height: 28)
                                        .shadow(color: cam.type.tintColor.opacity(0.6), radius: 5)
                                    if let limit = cam.speedLimit {
                                        Text("\(limit)").font(.system(size: 10, weight: .black, design: .rounded)).foregroundColor(.white)
                                    } else {
                                        Image(systemName: cam.type.sfSymbol).font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                                    }
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .mapStyle(useSatellite ? .hybrid(elevation: .realistic, pointsOfInterest: .all, showsTraffic: true) : .standard(elevation: .realistic, emphasis: .automatic, pointsOfInterest: .all, showsTraffic: true))
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            }

            // MARK: - Top Overlay: Floating Search Pill (Left) + Native Engine Switcher & Status Bar (Right)
            VStack {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(LiquidGlass.iceBlue)

                            TextField("إلى أين؟ ابحث عن مكان أو عنوان...", text: $searchQuery)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(LiquidGlass.textPrimary)
                                .submitLabel(.search)
                                .onSubmit { performSearch(query: searchQuery) }

                            if !searchQuery.isEmpty || selectedItem != nil {
                                Button {
                                    clearRouteAndSearch()
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(LiquidGlass.textMuted)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(.ultraThinMaterial)
                        .background(LiquidGlass.surface.opacity(0.78))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)

                        // Quick 1-Tap Local Destination Chips
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                quickChip("البيت", icon: "house.fill") {
                                    if let h = cockpit.homePlace {
                                        let item = MKMapItem(placemark: MKPlacemark(coordinate: h.coordinate))
                                        item.name = "البيت"
                                        selectDestination(item)
                                    } else {
                                        cockpit.saveHome(at: location.coordinate)
                                    }
                                }
                                quickChip("الشغل", icon: "briefcase.fill") {
                                    if let w = cockpit.workPlace {
                                        let item = MKMapItem(placemark: MKPlacemark(coordinate: w.coordinate))
                                        item.name = "الشغل"
                                        selectDestination(item)
                                    } else {
                                        cockpit.saveWork(at: location.coordinate)
                                    }
                                }
                                ForEach(radar.quickPlaces.prefix(3)) { place in
                                    quickChip(place.title, icon: place.icon) { performSearch(query: place.query) }
                                }
                            }
                        }

                        // Search Results Dropdown
                        if !searchResults.isEmpty {
                            ScrollView {
                                VStack(spacing: 0) {
                                    ForEach(Array(searchResults.prefix(5)), id: \.self) { item in
                                        Button {
                                            selectDestination(item)
                                        } label: {
                                            HStack(spacing: 10) {
                                                Image(systemName: "mappin.circle.fill")
                                                    .foregroundColor(LiquidGlass.iceBlue)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(item.name ?? "موقع")
                                                        .font(.system(size: 14, weight: .semibold))
                                                        .foregroundColor(LiquidGlass.textPrimary)
                                                        .lineLimit(1)
                                                    if let sub = item.placemark.title {
                                                        Text(sub)
                                                            .font(.system(size: 11))
                                                            .foregroundColor(LiquidGlass.textMuted)
                                                            .lineLimit(1)
                                                    }
                                                }
                                                Spacer()
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                        }
                                        .buttonStyle(.plain)
                                        Divider().background(Color.white.opacity(0.08))
                                    }
                                }
                            }
                            .frame(maxHeight: 220)
                            .background(.ultraThinMaterial)
                            .background(LiquidGlass.surface.opacity(0.88))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1)
                            )
                        }

                        // Active Route ETA & Arabic Turn-by-Turn Banner (Mapbox Live Traffic + Apple Fallback)
                        if let dest = selectedItem, (mapboxRoute != nil || activeRoute != nil) {
                            let durSec = mapboxRoute?.durationSeconds ?? activeRoute?.expectedTravelTime ?? 0
                            let distM = mapboxRoute?.distanceMeters ?? activeRoute?.distance ?? 0
                            let mins = max(1, Int(durSec / 60))
                            let km = distM / 1000.0
                            VStack(alignment: .leading, spacing: 8) {
                                if let mb = mapboxRoute {
                                    HStack(spacing: 10) {
                                        Image(systemName: mb.maneuverSymbol)
                                            .font(.system(size: 20, weight: .bold))
                                            .foregroundColor(LiquidGlass.iceBlue)
                                            .frame(width: 34, height: 34)
                                            .background(LiquidGlass.iceBlue.opacity(0.18))
                                            .clipShape(Circle())
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(mb.nextInstruction)
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundColor(LiquidGlass.textPrimary)
                                                .lineLimit(2)
                                            if mb.nextStepDistanceMeters > 0 {
                                                Text("بعد \(radar.formattedDistance(mb.nextStepDistanceMeters))")
                                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                                    .foregroundColor(LiquidGlass.iceBlue)
                                            }
                                        }
                                    }
                                    Divider().background(Color.white.opacity(0.10))
                                }
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(dest.name ?? "الوجهة")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(LiquidGlass.textPrimary)
                                            .lineLimit(1)
                                        Text(String(format: "%d دقيقة  •  %.1f كم", mins, km))
                                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                                            .foregroundColor(LiquidGlass.emerald)
                                    }
                                    Spacer()
                                    Button {
                                        let lat = dest.placemark.coordinate.latitude
                                        let lon = dest.placemark.coordinate.longitude
                                        if let url = URL(string: "waze://?ll=\(lat),\(lon)&navigate=yes") {
                                            openURL(url)
                                        }
                                    } label: {
                                        Text("Waze")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(.black)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(LiquidGlass.iceBlue)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .glassCard(cornerRadius: 16, padding: 12)
                        }
                    }
                    .frame(maxWidth: 340)

                    Spacer()

                    // Native 120Hz Engine Switcher + 1-Tap Native Waze/2GIS Launchers
                    HStack(spacing: 4) {
                        ForEach(MapEngineMode.allCases) { mode in
                            let active = mapEngine == mode
                            Button { withAnimation(.easeInOut(duration: 0.2)) { mapEngine = mode } } label: {
                                Text(mode.rawValue)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(active ? .black : LiquidGlass.textPrimary)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(active ? LiquidGlass.iceBlue : Color.clear)
                                    .clipShape(Capsule())
                            }.buttonStyle(.plain)
                        }
                        Divider().frame(height: 14).background(Color.white.opacity(0.18)).padding(.horizontal, 2)
                        Button {
                            let lat = selectedItem?.placemark.coordinate.latitude ?? location.coordinate.latitude
                            let lon = selectedItem?.placemark.coordinate.longitude ?? location.coordinate.longitude
                            let nav = selectedItem != nil ? "&navigate=yes" : ""
                            if let u = URL(string: "waze://?ll=\(lat),\(lon)\(nav)") { openURL(u) }
                        } label: {
                            HStack(spacing: 3) {
                                Text("Waze")
                                Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(LiquidGlass.iceBlue)
                            .padding(.horizontal, 8).padding(.vertical, 6)
                        }.buttonStyle(.plain)
                        Button {
                            let lat = selectedItem?.placemark.coordinate.latitude ?? location.coordinate.latitude
                            let lon = selectedItem?.placemark.coordinate.longitude ?? location.coordinate.longitude
                            if let u = URL(string: "dgis://2gis.ru/geo/\(lon),\(lat)") { openURL(u) }
                        } label: {
                            HStack(spacing: 3) {
                                Text("2GIS")
                                Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(LiquidGlass.emerald)
                            .padding(.horizontal, 8).padding(.vertical, 6)
                        }.buttonStyle(.plain)
                    }
                    .padding(4)
                    .background(.ultraThinMaterial)
                    .background(LiquidGlass.surface.opacity(0.78))
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1))

                    // Tesla Top-Right Status Pill (Clock + Car Name + Battery + Signal)
                    HStack(spacing: 12) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(obd.state == .connected ? LiquidGlass.emerald : (obd.state == .demo ? LiquidGlass.iceBlue : LiquidGlass.textMuted.opacity(0.5)))
                                .frame(width: 8, height: 8)
                            Text("MONJARO").lineLimit(1).fixedSize(horizontal: true, vertical: false)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .tracking(1.0)
                                .foregroundColor(LiquidGlass.textMuted)
                        }

                        Divider().frame(height: 14).background(Color.white.opacity(0.18))

                        if let temp = cockpit.tempC {
                            HStack(spacing: 4) {
                                Image(systemName: cockpit.weatherSymbol)
                                    .font(.system(size: 12))
                                    .foregroundColor(LiquidGlass.amber)
                                Text("\(temp)°")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundColor(LiquidGlass.textPrimary)
                            }
                            Divider().frame(height: 14).background(Color.white.opacity(0.18))
                        }

                        Text(now, style: .time)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(LiquidGlass.textPrimary)

                        let batt = ipadBatteryPercent()
                        if batt >= 0 {
                            HStack(spacing: 4) {
                                Image(systemName: "battery.100")
                                    .font(.system(size: 12))
                                    .foregroundColor(batt <= 20 ? LiquidGlass.amber : LiquidGlass.emerald)
                                Text("\(batt)%")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(LiquidGlass.textPrimary)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.ultraThinMaterial)
                    .background(LiquidGlass.surface.opacity(0.75))
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1))
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)

                Spacer()

                if let alertCam = radar.activeAlertCamera ?? selectedRadar {
                    HStack(spacing: 12) {
                        Image(systemName: alertCam.type.sfSymbol)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(alertCam.type.tintColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(alertCam.type.arabicTitle + (alertCam.speedLimit.map { " • الحد \($0)" } ?? ""))
                                .font(.system(size: 14, weight: .bold)).foregroundColor(LiquidGlass.textPrimary)
                            Text((radar.activeAlertCamera != nil ? "\(radar.activeAlertRelativeDir) • \(radar.formattedDistance(radar.activeAlertDistance))" : alertCam.label) + (alertCam.directionText.map { " • العدسة: \($0)" } ?? ""))
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(LiquidGlass.iceBlue)
                        }
                        Spacer()
                        Button { selectedRadar = nil; radar.activeAlertCamera = nil } label: {
                            Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundColor(LiquidGlass.textPrimary).frame(width: 28, height: 28).background(Color.white.opacity(0.12)).clipShape(Circle())
                        }.buttonStyle(.plain)
                        Button { selectedRadar = nil; onOpenRadar() } label: {
                            Text("تفاصيل").font(.system(size: 12, weight: .bold)).foregroundColor(.black)
                                .padding(.horizontal, 12).padding(.vertical, 6).background(LiquidGlass.iceBlue).clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.ultraThinMaterial).background(LiquidGlass.surface.opacity(0.88))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(alertCam.type.tintColor.opacity(0.8), lineWidth: 1.5))
                    .padding(.horizontal, 24).padding(.bottom, 8)
                }

                // Bottom-Right Floating Map Controls
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        mapControlButton(icon: "dot.radiowaves.left.and.right", active: radar.showCamerasOnMap) { onOpenRadar() }
                        mapControlButton(icon: useSatellite ? "moon.fill" : "sun.max.fill", active: useSatellite) {
                            useSatellite.toggle()
                        }
                        mapControlButton(icon: "location.north.fill", active: true) {
                            recenterToken += 1
                            withAnimation {
                                cameraPosition = .userLocation(followsHeading: true, fallback: .automatic)
                            }
                        }
                    }
                    .padding(.trailing, 16)
                    .padding(.bottom, 18)
                }
            }
        }
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            radar.updateForLocation(coordinate: location.coordinate, heading: location.headingDegrees, speedKmh: max(obd.speedKmh, location.gpsSpeedKmh))
            cockpit.ingestTelemetry(coordinate: location.coordinate, speedKmh: max(obd.speedKmh, location.gpsSpeedKmh))
        }
        .onChange(of: location.coordinate.latitude) { _, _ in
            radar.updateForLocation(coordinate: location.coordinate, heading: location.headingDegrees, speedKmh: max(obd.speedKmh, location.gpsSpeedKmh))
            cockpit.ingestTelemetry(coordinate: location.coordinate, speedKmh: max(obd.speedKmh, location.gpsSpeedKmh))
        }
        .onChange(of: focusedCamera) { _, cam in
            guard let cam else { return }
            selectedRadar = cam
            withAnimation {
                cameraPosition = .region(MKCoordinateRegion(center: cam.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)))
            }
        }
        .onReceive(clockTimer) { now = $0 }
    }

    private func ipadBatteryPercent() -> Int {
        let lvl = UIDevice.current.batteryLevel
        return lvl >= 0 ? Int((lvl * 100).rounded()) : -1
    }

    private func quickChip(_ label: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(LiquidGlass.iceBlue)
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(LiquidGlass.textPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial)
            .background(LiquidGlass.surface.opacity(0.72))
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.9))
        }
        .buttonStyle(.plain)
    }

    private func mapControlButton(icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(active ? LiquidGlass.iceBlue : LiquidGlass.textPrimary)
                .frame(width: 46, height: 46)
                .background(.ultraThinMaterial)
                .background(LiquidGlass.surface.opacity(0.78))
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
    }

    private func performSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        let userLoc = CLLocation(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = trimmed
        req.resultTypes = .pointOfInterest
        req.region = MKCoordinateRegion(
            center: location.coordinate,
            latitudinalMeters: 12_000,
            longitudinalMeters: 12_000
        )
        MKLocalSearch(request: req).start { response, _ in
            Task { @MainActor in
                isSearching = false
                let items = response?.mapItems ?? []
                searchResults = items.sorted { a, b in
                    let la = CLLocation(latitude: a.placemark.coordinate.latitude, longitude: a.placemark.coordinate.longitude)
                    let lb = CLLocation(latitude: b.placemark.coordinate.latitude, longitude: b.placemark.coordinate.longitude)
                    return la.distance(from: userLoc) < lb.distance(from: userLoc)
                }
            }
        }
    }

    private func selectDestination(_ item: MKMapItem) {
        selectedItem = item
        searchResults = []
        searchQuery = item.name ?? ""
        mapboxRoute = nil
        activeRoute = nil

        let origin = location.coordinate
        let destCoord = item.placemark.coordinate

        Task {
            if let mb = await MapboxConfig.fetchTrafficRoute(from: origin, to: destCoord) {
                await MainActor.run { mapboxRoute = mb }
            }
        }

        let req = MKDirections.Request()
        req.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        req.destination = item
        req.transportType = .automobile

        MKDirections(request: req).calculate { response, _ in
            Task { @MainActor in
                if let route = response?.routes.first {
                    activeRoute = route
                    withAnimation {
                        cameraPosition = .rect(route.polyline.boundingMapRect)
                    }
                } else {
                    withAnimation {
                        cameraPosition = .region(MKCoordinateRegion(
                            center: destCoord,
                            span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
                        ))
                    }
                }
            }
        }
    }

    private var activeRouteCoordinates: [CLLocationCoordinate2D] {
        if let mb = mapboxRoute, mb.coordinates.count >= 2 {
            return mb.coordinates
        }
        guard let poly = activeRoute?.polyline, poly.pointCount > 0 else { return [] }
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: poly.pointCount)
        poly.getCoordinates(&coords, range: NSRange(location: 0, length: poly.pointCount))
        return coords
    }

    private func clearRouteAndSearch() {
        searchQuery = ""
        searchResults = []
        selectedItem = nil
        activeRoute = nil
        mapboxRoute = nil
        withAnimation {
            cameraPosition = .userLocation(followsHeading: true, fallback: .automatic)
        }
    }
}


private struct MainMapWebView: UIViewRepresentable {
    let url: URL
    var darkInvert: Bool = true
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.defaultWebpagePreferences.preferredContentMode = .desktop
        let darkCSS = darkInvert
            ? "html{filter:invert(90%) hue-rotate(180deg) brightness(94%) contrast(94%)!important;background:#080b10!important;} img,video,svg{filter:none!important;}"
            : "html,body{background:#080b10!important;}"
        let cleanJS = """
        (function(){
          var s = document.createElement('style');
          s.innerHTML = '[class*="download"],[class*="banner"],[class*="promo"],[class*="upsell"],[class*="get-app"],[class*="open-app"],a[href*="waze.com/ul"],.wz-livemap-promo,.wm-attribution-control,[role="dialog"],[class*="modal"],[class*="Modal"]{display:none!important;opacity:0!important;height:0!important;pointer-events:none!important;} \(darkCSS)';
          (document.head || document.documentElement).appendChild(s);
          function nuke(){
            document.querySelectorAll('a,button,div').forEach(function(el){
              var t = (el.innerText || '').trim();
              if (t === 'Open the app' || t === 'Download Waze' || t === 'Continue to website' || t === 'Get the app' || t === 'Log in to 2GIS' || t.indexOf('friends are right on the map') !== -1) {
                var p = el.closest('[role="dialog"],div[class*="modal"],div[class*="Modal"],div[class*="popup"],div[class]') || el;
                if (p && p.offsetHeight < 650) p.style.display = 'none';
              }
            });
          }
          nuke();
          new MutationObserver(nuke).observe(document.documentElement, {childList: true, subtree: true});
        })();
        """
        cfg.userContentController.addUserScript(WKUserScript(source: cleanJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 1.0)
        wv.load(URLRequest(url: url))
        return wv
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
