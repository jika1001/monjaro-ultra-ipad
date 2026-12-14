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
    let recenterToken: Int
    let onSelectCamera: (TrafficCameraItem) -> Void

    private var styleURL: URL {
        let raw = useFiordStyle
            ? "https://tiles.openfreemap.org/styles/liberty"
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
        context.coordinator.lastRecenterToken = recenterToken
        context.coordinator.pendingCameras = cameras
        context.coordinator.syncAnnotations(on: mapView, cameras: cameras, force: true)
        return mapView
    }

    func updateUIView(_ mapView: MLNMapView, context: Context) {
        context.coordinator.pendingCameras = cameras

        if context.coordinator.lastStyleIsFiord != useFiordStyle {
            context.coordinator.lastStyleIsFiord = useFiordStyle
            context.coordinator.resetAnnotationsCache()
            mapView.styleURL = styleURL
        }

        context.coordinator.syncAnnotations(on: mapView, cameras: cameras, force: false)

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
        var lastStyleIsFiord: Bool = false
        var lastRecenterToken: Int = 0
        var lastFocusedId: String? = nil
        var pendingCameras: [TrafficCameraItem] = []
        private var lastCameraIds: [String] = []
        private var cameraByTitle: [String: TrafficCameraItem] = [:]

        init(onSelectCamera: @escaping (TrafficCameraItem) -> Void) {
            self.onSelectCamera = onSelectCamera
        }

        func resetAnnotationsCache() {
            lastCameraIds = []
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            syncAnnotations(on: mapView, cameras: pendingCameras, force: true)
        }

        func syncAnnotations(on mapView: MLNMapView, cameras: [TrafficCameraItem], force: Bool) {
            let ids = cameras.map(\.id)
            guard force || ids != lastCameraIds else { return }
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
