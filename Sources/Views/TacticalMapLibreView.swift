import SwiftUI
import MapLibre
import CoreLocation

/// Native 120Hz Metal 3D Tactical Command-Center Map powered by MapLibre Native iOS + OpenFreeMap Dark.
/// Zero WebView, zero ads, zero API key — inspired by open-source tactical maps (WorldMonitor / OpenFreeMap).
struct MapboxRouteResult {
    let coordinates: [CLLocationCoordinate2D]
    let distanceMeters: Double
    let durationSeconds: Double
    let nextInstruction: String
    let nextStepDistanceMeters: Double
    let maneuverSymbol: String
}

enum MapboxConfig {
    static var publicToken: String {
        (Bundle.main.object(forInfoDictionaryKey: "MapboxAccessToken") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static func styleFileURL(styleId: String) -> URL? {
        let token = publicToken
        guard !token.isEmpty else { return nil }
        let safeName = styleId.replacingOccurrences(of: "/", with: "_")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("monjaro_\(safeName).json")
        let tileURL = "https://api.mapbox.com/styles/v1/mapbox/\(styleId)/tiles/512/{z}/{x}/{y}@2x?access_token=\(token)"
        let json = """
        {
          "version": 8,
          "name": "Monjaro \(styleId)",
          "sources": {
            "mapbox-raster": {
              "type": "raster",
              "tiles": ["\(tileURL)"],
              "tileSize": 512,
              "maxzoom": 20
            }
          },
          "layers": [
            {
              "id": "background",
              "type": "background",
              "paint": { "background-color": "#080b10" }
            },
            {
              "id": "mapbox-tiles",
              "type": "raster",
              "source": "mapbox-raster",
              "minzoom": 0,
              "maxzoom": 22
            }
          ]
        }
        """
        do {
            try json.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    static func fetchTrafficRoute(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async -> MapboxRouteResult? {
        let token = publicToken
        guard !token.isEmpty else { return nil }
        let coordsStr = "\(from.longitude),\(from.latitude);\(to.longitude),\(to.latitude)"
        let urlStr = "https://api.mapbox.com/directions/v5/mapbox/driving-traffic/\(coordsStr)?geometries=geojson&overview=full&steps=true&language=ar&access_token=\(token)"
        guard let url = URL(string: urlStr) else { return nil }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        req.setValue("MonjaroUltra-iPad/3.2", forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let routes = json["routes"] as? [[String: Any]],
                  let first = routes.first,
                  let geom = first["geometry"] as? [String: Any],
                  let rawCoords = geom["coordinates"] as? [[Double]] else { return nil }
            let coords = rawCoords.compactMap { pair -> CLLocationCoordinate2D? in
                guard pair.count >= 2 else { return nil }
                return CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
            }
            guard coords.count >= 2 else { return nil }
            let dist = (first["distance"] as? Double) ?? 0
            let dur = (first["duration"] as? Double) ?? 0
            var nextInst = "اتبع المسار المحدد"
            var nextDist: Double = 0
            var symbol = "arrow.up"
            if let legs = first["legs"] as? [[String: Any]],
               let firstLeg = legs.first,
               let steps = firstLeg["steps"] as? [[String: Any]] {
                let targetStep = steps.count > 1 ? steps[1] : steps.first
                if let step = targetStep {
                    nextDist = (step["distance"] as? Double) ?? 0
                    if let maneuver = step["maneuver"] as? [String: Any] {
                        if let inst = maneuver["instruction"] as? String, !inst.isEmpty { nextInst = inst }
                        let modifier = (maneuver["modifier"] as? String ?? "").lowercased()
                        let mType = (maneuver["type"] as? String ?? "").lowercased()
                        if mType.contains("roundabout") || mType.contains("rotary") { symbol = "arrow.triangle.turn.up.right.circle.fill" }
                        else if modifier.contains("left") { symbol = "arrow.turn.up.left" }
                        else if modifier.contains("right") { symbol = "arrow.turn.up.right" }
                        else if modifier.contains("uturn") { symbol = "arrow.uturn.down" }
                        else { symbol = "arrow.up" }
                    }
                }
            }
            return MapboxRouteResult(coordinates: coords, distanceMeters: dist, durationSeconds: dur, nextInstruction: nextInst, nextStepDistanceMeters: nextDist, maneuverSymbol: symbol)
        } catch {
            return nil
        }
    }
}

enum NativeMapLayerStyle: String, Equatable {
    case mapboxNight = "navigation-night-v1"
    case mapboxDay = "navigation-day-v1"
    case mapboxSatellite = "satellite-streets-v12"
    case openFreeMapDark = "ofm-dark"
    case openFreeMapLiberty = "ofm-liberty"
}

struct TacticalMapLibreView: UIViewRepresentable {
    let userCoordinate: CLLocationCoordinate2D
    let headingDegrees: Double
    let cameras: [TrafficCameraItem]
    let focusedCamera: TrafficCameraItem?
    let routeCoordinates: [CLLocationCoordinate2D]
    let destinationCoordinate: CLLocationCoordinate2D?
    let mapStyle: NativeMapLayerStyle
    let recenterToken: Int
    let onSelectCamera: (TrafficCameraItem) -> Void

    private var styleURL: URL {
        switch mapStyle {
        case .mapboxNight:
            return MapboxConfig.styleFileURL(styleId: "navigation-night-v1") ?? URL(string: "https://tiles.openfreemap.org/styles/dark")!
        case .mapboxDay:
            return MapboxConfig.styleFileURL(styleId: "navigation-day-v1") ?? URL(string: "https://tiles.openfreemap.org/styles/liberty")!
        case .mapboxSatellite:
            return MapboxConfig.styleFileURL(styleId: "satellite-streets-v12") ?? URL(string: "https://tiles.openfreemap.org/styles/dark")!
        case .openFreeMapDark:
            return URL(string: "https://tiles.openfreemap.org/styles/dark")!
        case .openFreeMapLiberty:
            return URL(string: "https://tiles.openfreemap.org/styles/liberty")!
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelectCamera: onSelectCamera)
    }

    func makeUIView(context: Context) -> MLNMapView {
        let mapView = MLNMapView(frame: .zero, styleURL: styleURL)
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.userTrackingMode = .followWithHeading
        mapView.showsUserHeadingIndicator = true
        mapView.compassView.isHidden = false
        mapView.logoView.isHidden = true
        mapView.attributionButton.alpha = 0.35
        mapView.backgroundColor = UIColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 1.0)

        let camera = MLNMapCamera(
            lookingAtCenter: userCoordinate,
            altitude: 1400,
            pitch: 56,
            heading: headingDegrees
        )
        mapView.setCamera(camera, animated: false)
        context.coordinator.lastMapStyle = mapStyle
        context.coordinator.lastRecenterToken = recenterToken
        context.coordinator.pendingCameras = cameras
        context.coordinator.pendingRoute = routeCoordinates
        context.coordinator.pendingDest = destinationCoordinate
        context.coordinator.syncAnnotations(on: mapView, cameras: cameras, force: true)
        context.coordinator.syncRoute(on: mapView, coords: routeCoordinates, dest: destinationCoordinate, force: true)
        return mapView
    }

    func updateUIView(_ mapView: MLNMapView, context: Context) {
        context.coordinator.pendingCameras = cameras
        context.coordinator.pendingRoute = routeCoordinates
        context.coordinator.pendingDest = destinationCoordinate

        if context.coordinator.lastStyleIsFiord != useFiordStyle {
            context.coordinator.lastMapStyle = mapStyle
            context.coordinator.resetAnnotationsCache()
            mapView.styleURL = styleURL
        }

        context.coordinator.syncAnnotations(on: mapView, cameras: cameras, force: false)
        context.coordinator.syncRoute(on: mapView, coords: routeCoordinates, dest: destinationCoordinate, force: false)

        if context.coordinator.lastRecenterToken != recenterToken {
            context.coordinator.lastRecenterToken = recenterToken
            mapView.userTrackingMode = .followWithHeading
            let cam = MLNMapCamera(
                lookingAtCenter: userCoordinate,
                altitude: 1400,
                pitch: 56,
                heading: headingDegrees
            )
            mapView.setCamera(cam, withDuration: 0.65, animationTimingFunction: CAMediaTimingFunction(name: .easeInEaseOut))
        }

        if let target = focusedCamera, context.coordinator.lastFocusedId != target.id {
            context.coordinator.lastFocusedId = target.id
            let cam = MLNMapCamera(
                lookingAtCenter: target.coordinate,
                altitude: 900,
                pitch: 58,
                heading: headingDegrees
            )
            mapView.setCamera(cam, withDuration: 0.75, animationTimingFunction: CAMediaTimingFunction(name: .easeInEaseOut))
        }
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        let onSelectCamera: (TrafficCameraItem) -> Void
        var lastMapStyle: NativeMapLayerStyle = .mapboxNight
        var lastRecenterToken: Int = 0
        var lastFocusedId: String? = nil
        var pendingCameras: [TrafficCameraItem] = []
        var pendingRoute: [CLLocationCoordinate2D] = []
        var pendingDest: CLLocationCoordinate2D? = nil
        private var lastCameraIds: [String] = []
        private var lastRouteKey: String = ""
        private var routePolyline: MLNPolyline? = nil
        private var destAnnotation: MLNPointAnnotation? = nil
        private var cameraAnnotations: [MLNPointAnnotation] = []
        private var cameraByTitle: [String: TrafficCameraItem] = [:]

        init(onSelectCamera: @escaping (TrafficCameraItem) -> Void) {
            self.onSelectCamera = onSelectCamera
        }

        func resetAnnotationsCache() {
            lastCameraIds = []
            lastRouteKey = ""
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            if lastMapStyle == .openFreeMapDark || lastMapStyle == .openFreeMapLiberty { add3DBuildingsLayer(to: style) }
            syncAnnotations(on: mapView, cameras: pendingCameras, force: true)
            syncRoute(on: mapView, coords: pendingRoute, dest: pendingDest, force: true)
        }

        private func add3DBuildingsLayer(to style: MLNStyle) {
            guard style.layer(withIdentifier: "monjaro-3d-buildings") == nil,
                  let source = style.sources.first(where: { $0 is MLNVectorTileSource }) else { return }
            let layer = MLNFillExtrusionStyleLayer(identifier: "monjaro-3d-buildings", source: source)
            layer.sourceLayerIdentifier = "building"
            layer.minimumZoomLevel = 13.5
            layer.fillExtrusionColor = NSExpression(forConstantValue: lastMapStyle == .openFreeMapLiberty ? UIColor(red: 0.75, green: 0.80, blue: 0.88, alpha: 1.0) : UIColor(red: 0.14, green: 0.21, blue: 0.30, alpha: 1.0))
            layer.fillExtrusionOpacity = NSExpression(forConstantValue: 0.72)
            layer.fillExtrusionHeight = NSExpression(format: "CAST(render_height, 'NSNumber')")
            layer.fillExtrusionBase = NSExpression(format: "CAST(render_min_height, 'NSNumber')")
            style.addLayer(layer)
        }

        func syncRoute(on mapView: MLNMapView, coords: [CLLocationCoordinate2D], dest: CLLocationCoordinate2D?, force: Bool) {
            let key = "\(coords.count)_\(dest?.latitude ?? 0)_\(dest?.longitude ?? 0)"
            guard force || key != lastRouteKey else { return }
            lastRouteKey = key

            if let old = routePolyline { mapView.removeAnnotation(old); routePolyline = nil }
            if let oldDest = destAnnotation { mapView.removeAnnotation(oldDest); destAnnotation = nil }

            if coords.count >= 2 {
                var mutableCoords = coords
                let poly = MLNPolyline(coordinates: &mutableCoords, count: UInt(mutableCoords.count))
                routePolyline = poly
                mapView.addAnnotation(poly)
                mapView.setVisibleCoordinates(&mutableCoords, count: UInt(mutableCoords.count), edgePadding: UIEdgeInsets(top: 120, left: 60, bottom: 110, right: 60), animated: true)
            }
            if let d = dest {
                let ann = MLNPointAnnotation()
                ann.coordinate = d
                ann.title = "__MONJARO_DEST__"
                destAnnotation = ann
                mapView.addAnnotation(ann)
            }
        }

        func syncAnnotations(on mapView: MLNMapView, cameras: [TrafficCameraItem], force: Bool) {
            let ids = cameras.map(\.id)
            guard force || ids != lastCameraIds else { return }
            lastCameraIds = ids

            if !cameraAnnotations.isEmpty {
                mapView.removeAnnotations(cameraAnnotations)
                cameraAnnotations.removeAll()
            }
            cameraByTitle.removeAll()

            var newAnnotations: [MLNPointAnnotation] = []
            for cam in cameras.prefix(150) {
                let ann = MLNPointAnnotation()
                ann.coordinate = cam.coordinate
                let badge = cam.speedLimit.map { "\($0)" } ?? cam.type.shortFilterTitle
                ann.title = "\(cam.id)|\(badge)|\(cam.type.rawValue)"
                ann.subtitle = cam.label
                cameraByTitle[ann.title ?? ""] = cam
                newAnnotations.append(ann)
            }
            cameraAnnotations = newAnnotations
            mapView.addAnnotations(newAnnotations)
        }

        func mapView(_ mapView: MLNMapView, strokeColorForShapeAnnotation annotation: MLNShape) -> UIColor {
            UIColor(LiquidGlass.iceBlue)
        }

        func mapView(_ mapView: MLNMapView, lineWidthForPolylineAnnotation annotation: MLNPolyline) -> CGFloat {
            6.0
        }

        func mapView(_ mapView: MLNMapView, alphaForShapeAnnotation annotation: MLNShape) -> CGFloat {
            0.92
        }

        func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            guard annotation is MLNPointAnnotation, let rawTitle = annotation.title ?? nil else { return nil }

            if rawTitle == "__MONJARO_DEST__" {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "monjaro_dest")
                    ?? MLNAnnotationView(reuseIdentifier: "monjaro_dest")
                view.frame = CGRect(x: 0, y: 0, width: 32, height: 32)
                view.subviews.forEach { $0.removeFromSuperview() }
                let pin = UIView(frame: CGRect(x: 4, y: 4, width: 24, height: 24))
                pin.layer.cornerRadius = 12
                pin.backgroundColor = UIColor(LiquidGlass.iceBlue)
                pin.layer.borderColor = UIColor.white.cgColor
                pin.layer.borderWidth = 3.0
                view.addSubview(pin)
                return view
            }

            guard let cam = cameraByTitle[rawTitle] else { return nil }

            let reuseId = "tactical_\(cam.type.rawValue)_\(cam.speedLimit ?? 0)"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId)
                ?? MLNAnnotationView(reuseIdentifier: reuseId)

            view.frame = CGRect(x: 0, y: 0, width: 28, height: 28)
            view.subviews.forEach { $0.removeFromSuperview() }

            let ring = UIView(frame: CGRect(x: 0, y: 0, width: 28, height: 28))
            ring.layer.cornerRadius = 14
            let uiColor = UIColor(cam.type.tintColor)
            ring.backgroundColor = uiColor.withAlphaComponent(0.22)
            ring.layer.borderColor = uiColor.cgColor
            ring.layer.borderWidth = 1.6
            view.addSubview(ring)

            let core = UILabel(frame: CGRect(x: 3, y: 3, width: 22, height: 22))
            core.layer.cornerRadius = 11
            core.clipsToBounds = true
            core.backgroundColor = cam.speedLimit != nil ? UIColor.white : uiColor
            core.textAlignment = .center
            core.font = UIFont.systemFont(ofSize: cam.speedLimit != nil ? 10 : 9, weight: .black)
            core.textColor = cam.speedLimit != nil ? UIColor.black : UIColor.white
            core.text = cam.speedLimit.map { "\($0)" } ?? (cam.type == .toll ? "S" : "!")
            view.addSubview(core)

            return view
        }

        func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation) {
            if let rawTitle = annotation.title ?? nil, let cam = cameraByTitle[rawTitle] {
                onSelectCamera(cam)
            }
        }
    }
}
