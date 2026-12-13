import Foundation
import CoreLocation
import MapKit

@MainActor
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var coordinate = CLLocationCoordinate2D(latitude: 25.3463, longitude: 55.4209) // Sharjah / Dubai default
    @Published var gpsSpeedKmh: Int = 0
    @Published var headingDegrees: Double = 0
    @Published var hasFix: Bool = false
    @Published var altitudeMeters: Int = 0

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
    }

    func requestAndStart() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        manager.startUpdatingHeading()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            self.coordinate = loc.coordinate
            self.hasFix = true
            self.altitudeMeters = Int(loc.altitude.rounded())
            if loc.speed >= 0 {
                self.gpsSpeedKmh = Int((loc.speed * 3.6).rounded())
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let deg = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor in
            self.headingDegrees = deg
        }
    }
}
