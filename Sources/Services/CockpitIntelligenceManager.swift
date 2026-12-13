import Foundation
import CoreLocation
import CoreMotion
import SwiftUI

struct PrayerTimingItem: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let time: String
}

struct SavedPlace: Codable, Equatable {
    let latitude: Double
    let longitude: Double
    let savedAt: Date
    let label: String
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

@MainActor
final class CockpitIntelligenceManager: ObservableObject {
    @Published var lateralG: Double = 0.0
    @Published var longitudinalG: Double = 0.0
    @Published var peakG: Double = 0.0
    @Published var isBraking: Bool = false

    @Published var tempC: Int? = nil
    @Published var weatherSymbol: String = "sun.max.fill"
    @Published var weatherDesc: String = ""
    @Published var windKmh: Int = 0
    @Published var prayerTimings: [PrayerTimingItem] = []
    @Published var nextPrayerSummary: String = ""
    private var fetchedPrayerToday: Bool = false

    @Published var tripDistanceKm: Double = 0.0
    @Published var maxSpeedKmh: Int = 0
    @Published var avgSpeedKmh: Int = 0
    @Published var tripStartTime: Date = Date()
    @Published var dragState: String = "توقف تماماً لتفعيل التوقيت"
    @Published var dragElapsedSec: Double = 0.0
    @Published var bestZeroToHundredSec: Double? = nil
    @Published var isDragArmed: Bool = false

    @Published var parkedSpot: SavedPlace? = nil
    @Published var homePlace: SavedPlace? = nil
    @Published var workPlace: SavedPlace? = nil

    private let motionManager = CMMotionManager()
    private var lastTripLocation: CLLocation? = nil
    private var lastWeatherLocation: CLLocation? = nil
    private var lastWeatherTime: Date? = nil
    private var lastSpeedKmh: Int = 0
    private var dragStartTime: Date? = nil
    private var dragTimer: Timer? = nil

    private let parkedKey = "monjaro_ultra_parked_v1"
    private let homeKey = "monjaro_ultra_home_v1"
    private let workKey = "monjaro_ultra_work_v1"
    private let bestDragKey = "monjaro_ultra_best_drag_v1"

    init() {
        loadSavedPlaces()
        startMotionUpdates()
    }

    private func startMotionUpdates() {
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let acc = motion?.userAcceleration else { return }
            let lat = max(-1.5, min(1.5, acc.x))
            let lon = max(-1.5, min(1.5, acc.z))
            self.lateralG = self.lateralG * 0.72 + lat * 0.28
            self.longitudinalG = self.longitudinalG * 0.72 + lon * 0.28
            let mag = sqrt(self.lateralG * self.lateralG + self.longitudinalG * self.longitudinalG)
            if mag > self.peakG { self.peakG = mag }
            self.isBraking = self.longitudinalG < -0.16
        }
    }

    func ingestTelemetry(coordinate: CLLocationCoordinate2D, speedKmh: Int) {
        let loc = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        if let prev = lastTripLocation {
            let delta = loc.distance(from: prev)
            if delta >= 4 && delta <= 400 { tripDistanceKm += delta / 1000.0 }
        }
        lastTripLocation = loc
        if speedKmh > maxSpeedKmh { maxSpeedKmh = speedKmh }
        let elapsedHours = max(1.0 / 3600.0, Date().timeIntervalSince(tripStartTime) / 3600.0)
        avgSpeedKmh = tripDistanceKm > 0.05 ? Int((tripDistanceKm / elapsedHours).rounded()) : 0
        if lastSpeedKmh - speedKmh >= 4 { isBraking = true }
        lastSpeedKmh = speedKmh

        if isDragArmed {
            if dragStartTime == nil {
                if speedKmh >= 5 {
                    dragStartTime = Date()
                    dragState = "جاري التسارع..."
                    dragTimer?.invalidate()
                    dragTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                        Task { @MainActor in
                            guard let self, let start = self.dragStartTime else { return }
                            self.dragElapsedSec = Date().timeIntervalSince(start)
                        }
                    }
                }
            } else if speedKmh >= 100 {
                let finalTime = Date().timeIntervalSince(dragStartTime!)
                dragElapsedSec = finalTime
                dragTimer?.invalidate()
                dragStartTime = nil
                isDragArmed = false
                dragState = String(format: "النتيجة: %.2f ثانية", finalTime)
                if bestZeroToHundredSec == nil || finalTime < bestZeroToHundredSec! {
                    bestZeroToHundredSec = finalTime
                    UserDefaults.standard.set(finalTime, forKey: bestDragKey)
                }
            }
        }

        let weatherMoved = lastWeatherLocation.map { loc.distance(from: $0) > 10_000 } ?? true
        let weatherExpired = lastWeatherTime.map { Date().timeIntervalSince($0) > 900 } ?? true
        if weatherMoved || weatherExpired {
            lastWeatherLocation = loc
            lastWeatherTime = Date()
            Task { await fetchLiveWeather(at: coordinate) }
            if !fetchedPrayerToday { fetchedPrayerToday = true; Task { await fetchPrayerTimes(at: coordinate) } }
        }
    }

    func armDragTimer(currentSpeed: Int) {
        dragTimer?.invalidate(); dragStartTime = nil; dragElapsedSec = 0
        if currentSpeed > 5 {
            isDragArmed = false
            dragState = "توقف تماماً (0 كم/س) لتفعيل التوقيت"
        } else {
            isDragArmed = true
            dragState = "مفعّل — انطلق الآن!"
        }
    }

    func resetTrip() {
        tripDistanceKm = 0; maxSpeedKmh = 0; avgSpeedKmh = 0; peakG = 0
        tripStartTime = Date(); lastTripLocation = nil
    }

    func fetchLiveWeather(at coord: CLLocationCoordinate2D) async {
        guard let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(coord.latitude)&longitude=\(coord.longitude)&current=temperature_2m,weather_code,wind_speed_10m") else { return }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let current = json["current"] as? [String: Any] else { return }
            if let t = current["temperature_2m"] as? Double { tempC = Int(t.rounded()) }
            if let w = current["wind_speed_10m"] as? Double { windKmh = Int(w.rounded()) }
            if let code = current["weather_code"] as? Int {
                switch code {
                case 0: weatherSymbol = "sun.max.fill"; weatherDesc = "صافي"
                case 1, 2: weatherSymbol = "cloud.sun.fill"; weatherDesc = "غائم جزئياً"
                case 3: weatherSymbol = "cloud.fill"; weatherDesc = "غائم"
                case 45, 48: weatherSymbol = "cloud.fog.fill"; weatherDesc = "ضباب"
                case 51...67, 80...82: weatherSymbol = "cloud.rain.fill"; weatherDesc = "أمطار"
                default: weatherSymbol = "sun.max.fill"; weatherDesc = "معتدل"
                }
            }
        } catch {}
    }

    func fetchPrayerTimes(at coord: CLLocationCoordinate2D) async {
        guard let url = URL(string: "https://api.aladhan.com/v1/timings?latitude=\(coord.latitude)&longitude=\(coord.longitude)&method=16") else { return }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let d = json["data"] as? [String: Any],
                  let timings = d["timings"] as? [String: String] else { return }
            let pairs: [(String, String)] = [
                ("الفجر", timings["Fajr"] ?? ""),
                ("الظهر", timings["Dhuhr"] ?? ""),
                ("العصر", timings["Asr"] ?? ""),
                ("المغرب", timings["Maghrib"] ?? ""),
                ("العشاء", timings["Isha"] ?? "")
            ]
            var ordered: [PrayerTimingItem] = []
            for pair in pairs {
                ordered.append(PrayerTimingItem(name: pair.0, time: String(pair.1.prefix(5))))
            }
            prayerTimings = ordered
            let df = DateFormatter(); df.dateFormat = "HH:mm"
            let nowStr = df.string(from: Date())
            if let next = ordered.first(where: { $0.time > nowStr }) ?? ordered.first {
                nextPrayerSummary = "\(next.name) \(next.time)"
            }
        } catch {}
    }

    func saveParkingSpot(at coord: CLLocationCoordinate2D) {
        let s = SavedPlace(latitude: coord.latitude, longitude: coord.longitude, savedAt: Date(), label: "موقع ركن المونجارو")
        parkedSpot = s; persist(s, key: parkedKey)
    }
    func clearParkingSpot() { parkedSpot = nil; UserDefaults.standard.removeObject(forKey: parkedKey) }
    func saveHome(at coord: CLLocationCoordinate2D) {
        let p = SavedPlace(latitude: coord.latitude, longitude: coord.longitude, savedAt: Date(), label: "البيت")
        homePlace = p; persist(p, key: homeKey)
    }
    func saveWork(at coord: CLLocationCoordinate2D) {
        let p = SavedPlace(latitude: coord.latitude, longitude: coord.longitude, savedAt: Date(), label: "الشغل")
        workPlace = p; persist(p, key: workKey)
    }

    private func persist(_ place: SavedPlace, key: String) {
        if let d = try? JSONEncoder().encode(place) { UserDefaults.standard.set(d, forKey: key) }
    }
    private func loadSavedPlaces() {
        if let d = UserDefaults.standard.data(forKey: parkedKey), let p = try? JSONDecoder().decode(SavedPlace.self, from: d) { parkedSpot = p }
        if let d = UserDefaults.standard.data(forKey: homeKey), let p = try? JSONDecoder().decode(SavedPlace.self, from: d) { homePlace = p }
        if let d = UserDefaults.standard.data(forKey: workKey), let p = try? JSONDecoder().decode(SavedPlace.self, from: d) { workPlace = p }
        let b = UserDefaults.standard.double(forKey: bestDragKey)
        if b > 0 { bestZeroToHundredSec = b }
    }
}
