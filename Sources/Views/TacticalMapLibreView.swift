import SwiftUI
import MapLibre
import CoreLocation

/// Native 120Hz Metal 3D Tactical Command-Center Map powered by MapLibre Native iOS + OpenFreeMap Dark.
/// Zero WebView, zero ads, zero API key — inspired by open-source tactical maps (WorldMonitor / OpenFreeMap).
struct TacticalMapLibreView: UIViewRepresentable {
    let userCoordinate: CLLocationCoordinate2D
    let headingDegrees: Double
    let cameras: [TrafficCameraItem]
    let focusedCamera: TrafficCameraItem?
    let useFiordStyle: Bool
    let onSelectCamera: (TrafficCameraItem) -> Void

    private var styleURL: URL {
        let raw = useFiordStyle
            ? "https://tiles.openfreemap.org/styles/fiord"
            : "https://tiles.openfreemap.org/styles/dark"
        return URL(string: raw)!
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
        context.coordinator.lastStyleIsFiord = useFiordStyle
        context.coordinator.syncAnnotations(on: mapView, cameras: cameras)
        return mapView
    }

    func updateUIView(_ mapView: MLNMapView, context: Context) {
        if context.coordinator.lastStyleIsFiord != useFiordStyle {
            context.coordinator.lastStyleIsFiord = useFiordStyle
            mapView.styleURL = styleURL
        }

        context.coordinator.syncAnnotations(on: mapView, cameras: cameras)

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
        var lastStyleIsFiord: Bool = false
        var lastFocusedId: String? = nil
        private var lastCameraIds: [String] = []
        private var cameraByTitle: [String: TrafficCameraItem] = [:]

        init(onSelectCamera: @escaping (TrafficCameraItem) -> Void) {
            self.onSelectCamera = onSelectCamera
        }

        func syncAnnotations(on mapView: MLNMapView, cameras: [TrafficCameraItem]) {
            let ids = cameras.map(\.id)
            guard ids != lastCameraIds else { return }
            lastCameraIds = ids

            if let existing = mapView.annotations {
                mapView.removeAnnotations(existing)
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
            mapView.addAnnotations(newAnnotations)
        }

        func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            guard annotation is MLNPointAnnotation,
                  let rawTitle = annotation.title ?? nil,
                  let cam = cameraByTitle[rawTitle] else { return nil }

            let reuseId = "tactical_\(cam.type.rawValue)_\(cam.speedLimit ?? 0)"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: reuseId)
                ?? MLNAnnotationView(reuseIdentifier: reuseId)

            view.frame = CGRect(x: 0, y: 0, width: 34, height: 34)
            view.subviews.forEach { $0.removeFromSuperview() }

            let ring = UIView(frame: CGRect(x: 0, y: 0, width: 34, height: 34))
            ring.layer.cornerRadius = 17
            let uiColor = UIColor(cam.type.tintColor)
            ring.backgroundColor = uiColor.withAlphaComponent(0.24)
            ring.layer.borderColor = uiColor.cgColor
            ring.layer.borderWidth = 2.0
            view.addSubview(ring)

            let core = UILabel(frame: CGRect(x: 4, y: 4, width: 26, height: 26))
            core.layer.cornerRadius = 13
            core.clipsToBounds = true
            core.backgroundColor = cam.speedLimit != nil ? UIColor.white : uiColor
            core.textAlignment = .center
            core.font = UIFont.systemFont(ofSize: cam.speedLimit != nil ? 11 : 10, weight: .black)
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
