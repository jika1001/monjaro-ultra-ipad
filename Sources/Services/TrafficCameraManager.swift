import Foundation
import CoreLocation
import AVFoundation
import AudioToolbox
import SwiftUI

enum TrafficCameraType: String, CaseIterable, Codable, Identifiable {
    case speed, redLight, averageSpeed, surveillance, toll, hazard
    var id: String { rawValue }

    var arabicTitle: String {
        switch self {
        case .speed: return "رادار سرعة"
        case .redLight: return "كاميرا إشارة"
        case .averageSpeed: return "رادار سرعة متوسطة"
        case .surveillance: return "كاميرا مراقبة"
        case .toll: return "بوابة سالك / درب"
        case .hazard: return "دورية / تنبيه طريق"
        }
    }

    var shortFilterTitle: String {
        switch self {
        case .speed: return "سرعة"
        case .redLight: return "إشارة"
        case .averageSpeed: return "متوسط"
        case .surveillance: return "مراقبة"
        case .toll: return "سالك"
        case .hazard: return "تنبيهات"
        }
    }

    var sfSymbol: String {
        switch self {
        case .speed: return "camera.metering.spot"
        case .redLight: return "light.beacon.max.fill"
        case .averageSpeed: return "gauge.with.dots.needle.67percent"
        case .surveillance: return "video.fill"
        case .toll: return "road.lanes"
        case .hazard: return "exclamationmark.triangle.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .speed: return LiquidGlass.crimson
        case .redLight: return LiquidGlass.amber
        case .averageSpeed: return Color.orange
        case .surveillance: return LiquidGlass.iceBlue
        case .toll: return Color.purple
        case .hazard: return Color(red: 0.25, green: 0.56, blue: 1.0)
        }
    }
}

struct TrafficCameraItem: Identifiable, Hashable, Codable {
    let id: String
    let latitude: Double
    let longitude: Double
    let type: TrafficCameraType
    let speedLimit: Int?
    let directionText: String?
    let label: String
    let source: String

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct CloudQuickPlace: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let query: String
    let icon: String
}

struct CloudConfigPayload: Codable {
    let version: String
    let announcement: String?
    let alertRadiusMeters: Double?
    let quickPlaces: [CloudQuickPlace]?
    let customRadars: [TrafficCameraItem]?
}

@MainActor
final class TrafficCameraManager: ObservableObject {
    @Published var cameras: [TrafficCameraItem] = []
    @Published var isLoading: Bool = false
    @Published var lastStatus: String = "جاهز لفحص الكاميرات والرادارات القريبة"
    @Published var showCamerasOnMap: Bool = true
    @Published var voiceAlertsEnabled: Bool = true
    @Published var alertDistanceMeters: Double = 850
    @Published var activeAlertCamera: TrafficCameraItem? = nil
    @Published var activeAlertDistance: Double = 0
    @Published var activeAlertRelativeDir: String = ""

    @Published var cloudVersion: String = "2.1.0"
    @Published var cloudAnnouncement: String? = nil
    @Published var lastCloudSync: Date? = nil
    @Published var isSyncingCloud: Bool = false
    @Published var quickPlaces: [CloudQuickPlace] = [
        CloudQuickPlace(id: "fuel", title: "محطة بنزين", query: "Gas Station", icon: "fuelpump.fill"),
        CloudQuickPlace(id: "coffee", title: "كافيه", query: "Coffee", icon: "cup.and.saucer.fill"),
        CloudQuickPlace(id: "parking", title: "موقف", query: "Parking", icon: "parkingsign.circle.fill")
    ]

    private var osmCameras: [TrafficCameraItem] = []
    private var wazeAlerts: [TrafficCameraItem] = []
    private var cloudCameras: [TrafficCameraItem] = []
    private var userMarkers: [TrafficCameraItem] = []
    private var lastFetchLocation: CLLocation? = nil
    private var lastFetchTime: Date? = nil
    private var spokenHistory: [String: Date] = [:]
    private let synthesizer = AVSpeechSynthesizer()

    private let cloudConfigURL = "https://raw.githubusercontent.com/jika1001/monjaro-ultra-ipad/main/cloud_config.json"
    private let cacheKey = "monjaro_ultra_camera_cache_v1"
    private let userMarkersKey = "monjaro_ultra_user_markers_v1"

    init() {
        loadCachedCameras()
        Task { await syncCloudConfig() }
    }

    func updateForLocation(coordinate: CLLocationCoordinate2D, heading: Double, speedKmh: Int) {
        let currentLoc = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let movedEnough = lastFetchLocation.map { currentLoc.distance(from: $0) > 3500 } ?? true
        let cooldownPassed = lastFetchTime.map { Date().timeIntervalSince($0) > 25 } ?? true
        if movedEnough && cooldownPassed && !isLoading {
            Task { await fetchNearbyCameras(around: coordinate) }
        }
        evaluateProximityAlert(userLocation: currentLoc, heading: heading, speedKmh: speedKmh)
    }

    func forceRefresh(around coordinate: CLLocationCoordinate2D) {
        Task {
            await syncCloudConfig()
            await fetchNearbyCameras(around: coordinate)
        }
    }

    func fetchNearbyCameras(around coord: CLLocationCoordinate2D) async {
        isLoading = true
        lastFetchTime = Date()
        lastStatus = "جاري مسح الرادارات والكاميرات حولك..."

        let query = """
        [out:json][timeout:14];
        (
          node["highway"="speed_camera"](around:15000,\(coord.latitude),\(coord.longitude));
          node["enforcement"~"maxspeed|traffic_signals|average_speed|red_light"](around:15000,\(coord.latitude),\(coord.longitude));
          node["barrier"="toll_booth"](around:15000,\(coord.latitude),\(coord.longitude));
          node["highway"="toll_gantry"](around:15000,\(coord.latitude),\(coord.longitude));
          way["highway"="toll_gantry"](around:15000,\(coord.latitude),\(coord.longitude));
        )->.radars;
        (
          node["man_made"="surveillance"]["surveillance:type"="camera"](around:3000,\(coord.latitude),\(coord.longitude));
        )->.cams;
        .radars out center 220;
        .cams out body 50;
        """

        let endpoints = [
            "https://overpass-api.de/api/interpreter",
            "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
            "https://overpass.kumi.systems/api/interpreter"
        ]

        var fetched: [TrafficCameraItem]? = nil
        for endpoint in endpoints {
            if let result = await queryOverpass(endpoint: endpoint, query: query), !result.isEmpty {
                fetched = result
                break
            }
        }

        isLoading = false
        let liveWaze = await fetchWazeLiveAlerts(around: coord)
        if !liveWaze.isEmpty {
            wazeAlerts = liveWaze
        }
        if let result = fetched, !result.isEmpty {
            lastFetchLocation = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
            osmCameras = result
            saveCachedCameras()
        }
        rebuildMergedCameras()
        lastStatus = cameras.isEmpty
            ? "لم يتم العثور على رادارات قريبة — تأكد من الإنترنت"
            : "تم رصد \(cameras.count) كاميرا وتنبيه (OSM: \(osmCameras.count) • Waze: \(wazeAlerts.count))"
    }

    private func fetchWazeLiveAlerts(around coord: CLLocationCoordinate2D) async -> [TrafficCameraItem] {
        let d = 0.18
        let top = coord.latitude + d, bot = coord.latitude - d, left = coord.longitude - d, right = coord.longitude + d
        let urls = [
            "https://www.waze.com/live-map/api/georss?top=\(top)&bottom=\(bot)&left=\(left)&right=\(right)&env=row&types=alerts",
            "https://www.waze.com/row-rtserver/web/TGeoRSS?ma=200&mj=100&mu=0&left=\(left)&right=\(right)&bottom=\(bot)&top=\(top)&_=\(Int(Date().timeIntervalSince1970))"
        ]
        for urlStr in urls {
            guard let url = URL(string: urlStr) else { continue }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
            req.setValue("https://www.waze.com/live-map", forHTTPHeaderField: "Referer")
            req.setValue("https://www.waze.com", forHTTPHeaderField: "Origin")
            req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let alerts = json["alerts"] as? [[String: Any]], !alerts.isEmpty else { continue }
                var out: [TrafficCameraItem] = []
                for a in alerts {
                    guard let uuid = a["uuid"] as? String,
                          let loc = a["location"] as? [String: Any],
                          let lat = loc["y"] as? Double, let lon = loc["x"] as? Double,
                          let rawType = a["type"] as? String else { continue }
                    let street = (a["street"] as? String) ?? (a["city"] as? String) ?? ""
                    let sub = (a["subtype"] as? String) ?? ""
                    let camType: TrafficCameraType
                    let title: String
                    switch rawType {
                    case "POLICE":
                        camType = .hazard
                        title = sub.contains("HIDING") ? "دورية شرطة مخفية (Waze)" : "دورية شرطة (Waze)"
                    case "ACCIDENT":
                        camType = .redLight
                        title = "حادث مروري (Waze)"
                    case "CAMERA", "SPEED_CAMERA":
                        camType = .speed
                        title = "كاميرا سرعة (Waze)"
                    case "ROAD_CLOSED", "HAZARD":
                        camType = .hazard
                        title = street.isEmpty ? "تنبيه طريق (Waze)" : "تنبيه: \(street)"
                    default: continue
                    }
                    out.append(TrafficCameraItem(id: "waze_\(uuid)", latitude: lat, longitude: lon, type: camType, speedLimit: nil, directionText: street.isEmpty ? "بلاغ Waze حي" : street, label: title, source: "Waze"))
                }
                if !out.isEmpty { return out }
            } catch { continue }
        }
        return []
    }

    private func queryOverpass(endpoint: String, query: String) async -> [TrafficCameraItem]? {
        guard let url = URL(string: endpoint) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 18
        req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.setValue("MonjaroUltra-iPad/2.1", forHTTPHeaderField: "User-Agent")
        var allowed = CharacterSet.alphanumerics; allowed.insert(charactersIn: "-._*"); let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? query
        req.httpBody = "data=\(encoded)".data(using: .utf8)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return nil }
            return parseOverpassJSON(data)
        } catch { return nil }
    }

    private func parseOverpassJSON(_ data: Data) -> [TrafficCameraItem] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let elements = json["elements"] as? [[String: Any]] else { return [] }
        var results: [TrafficCameraItem] = []
        var seen = Set<String>()
        for el in elements {
            guard let idNum = el["id"] as? Int64 ?? (el["id"] as? Int).map({ Int64($0) }) else { continue }
            let center = el["center"] as? [String: Any]
            guard let lat = (el["lat"] as? Double) ?? (center?["lat"] as? Double),
                  let lon = (el["lon"] as? Double) ?? (center?["lon"] as? Double) else { continue }
            let key = "osm_\(idNum)"
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            let tags = el["tags"] as? [String: String] ?? [:]
            let type = classifyCamera(tags: tags)
            let speedLimit = parseSpeedLimit(tags["maxspeed"])
            let dir = parseDirection(tags["direction"] ?? tags["camera:direction"])
            let label = tags["name:ar"] ?? tags["name"] ?? tags["ref"] ?? type.arabicTitle
            results.append(TrafficCameraItem(id: key, latitude: lat, longitude: lon, type: type, speedLimit: speedLimit, directionText: dir, label: label, source: "OSM"))
        }
        return results
    }

    private func classifyCamera(tags: [String: String]) -> TrafficCameraType {
        if tags["barrier"] == "toll_booth" || tags["highway"] == "toll_gantry" { return .toll }
        if let enf = tags["enforcement"]?.lowercased() {
            if enf.contains("traffic_signals") || enf.contains("red_light") { return .redLight }
            if enf.contains("average") { return .averageSpeed }
            if enf.contains("maxspeed") { return .speed }
        }
        if tags["highway"] == "speed_camera" { return .speed }
        return .surveillance
    }

    private func parseSpeedLimit(_ raw: String?) -> Int? {
        guard let raw else { return nil }
        let digits = raw.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
        if let val = Int(digits), val >= 20, val <= 160 { return val }
        return nil
    }

    private func parseDirection(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let u = raw.uppercased()
        if let deg = Double(u) { return "\(cardinalArabic(for: deg)) (\(Int(deg.rounded()))°)" }
        switch u {
        case "N", "NORTH": return "شمال"
        case "NE", "NORTHEAST": return "شمال شرق"
        case "E", "EAST": return "شرق"
        case "SE", "SOUTHEAST": return "جنوب شرق"
        case "S", "SOUTH": return "جنوب"
        case "SW", "SOUTHWEST": return "جنوب غرب"
        case "W", "WEST": return "غرب"
        case "NW", "NORTHWEST": return "شمال غرب"
        case "FORWARD": return "نفس اتجاه الطريق"
        case "BACKWARD": return "عكس اتجاه الطريق"
        case "BOTH": return "الاتجاهين"
        default: return raw
        }
    }

    private func cardinalArabic(for deg: Double) -> String {
        let norm = ((deg.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        switch norm {
        case 337.5...360, 0..<22.5: return "شمال"
        case 22.5..<67.5: return "شمال شرق"
        case 67.5..<112.5: return "شرق"
        case 112.5..<157.5: return "جنوب شرق"
        case 157.5..<202.5: return "جنوب"
        case 202.5..<247.5: return "جنوب غرب"
        case 247.5..<292.5: return "غرب"
        default: return "شمال غرب"
        }
    }

    func syncCloudConfig() async {
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        let stamp = Int(Date().timeIntervalSince1970)
        guard let url = URL(string: "\(cloudConfigURL)?t=\(stamp)") else { return }
        let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return }
            let payload = try JSONDecoder().decode(CloudConfigPayload.self, from: data)
            cloudVersion = payload.version
            cloudAnnouncement = payload.announcement
            if let r = payload.alertRadiusMeters, r >= 200, r <= 2500 { alertDistanceMeters = r }
            if let places = payload.quickPlaces, !places.isEmpty { quickPlaces = places }
            if let extra = payload.customRadars { cloudCameras = extra; rebuildMergedCameras() }
            lastCloudSync = Date()
        } catch {}
    }

    func addRoadMarkerHere(at coord: CLLocationCoordinate2D) {
        let marker = TrafficCameraItem(id: "user_\(Int(Date().timeIntervalSince1970))", latitude: coord.latitude, longitude: coord.longitude, type: .hazard, speedLimit: nil, directionText: "موقعك الحالي", label: "دورية / رادار متحرك", source: "User")
        userMarkers.insert(marker, at: 0)
        if userMarkers.count > 40 { userMarkers = Array(userMarkers.prefix(40)) }
        rebuildMergedCameras()
        saveUserMarkers()
        lastStatus = "تم تسجيل نقطة التنبيه على الخريطة"
    }

    func removeUserMarker(id: String) {
        userMarkers.removeAll { $0.id == id }
        rebuildMergedCameras()
        saveUserMarkers()
        lastStatus = "تم حذف البلاغ"
    }

    func sortedCameras(from coord: CLLocationCoordinate2D, filter: TrafficCameraType? = nil) -> [(camera: TrafficCameraItem, distance: Double, cardinal: String)] {
        let userLoc = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
        let filtered = filter == nil ? cameras : cameras.filter { $0.type == filter }
        return filtered.map { cam in
            let dist = userLoc.distance(from: CLLocation(latitude: cam.latitude, longitude: cam.longitude))
            let bearing = bearingDegrees(from: coord, to: cam.coordinate)
            return (cam, dist, cardinalArabic(for: bearing))
        }.sorted { $0.distance < $1.distance }
    }

    func relativeDirectionLabel(from userCoord: CLLocationCoordinate2D, heading: Double, to target: CLLocationCoordinate2D) -> String {
        let bearing = bearingDegrees(from: userCoord, to: target)
        let diff = ((bearing - heading).truncatingRemainder(dividingBy: 360) + 540).truncatingRemainder(dividingBy: 360) - 180
        switch diff {
        case -45...45: return "أمامك"
        case 45...135: return "يمينك"
        case -135 ... -45: return "يسارك"
        default: return "خلفك"
        }
    }

    func formattedDistance(_ meters: Double) -> String {
        meters < 1000 ? "\(Int(meters.rounded())) م" : String(format: "%.1f كم", meters / 1000.0)
    }

    private func evaluateProximityAlert(userLocation: CLLocation, heading: Double, speedKmh: Int) {
        let candidates = cameras.filter { $0.type != .surveillance && !(speedKmh < 5 && $0.source == "User") }
        var closest: (TrafficCameraItem, Double)? = nil
        for cam in candidates {
            let d = userLocation.distance(from: CLLocation(latitude: cam.latitude, longitude: cam.longitude))
            if d <= alertDistanceMeters && (closest == nil || d < closest!.1) { closest = (cam, d) }
        }
        if let (cam, dist) = closest {
            activeAlertCamera = cam
            activeAlertDistance = dist
            activeAlertRelativeDir = relativeDirectionLabel(from: userLocation.coordinate, heading: heading, to: cam.coordinate)
            if voiceAlertsEnabled && (speedKmh >= 15 || dist < 350) {
                let last = spokenHistory[cam.id]
                if last == nil || Date().timeIntervalSince(last!) > 90 {
                    spokenHistory[cam.id] = Date()
                    let rounded = max(50, Int((dist / 50.0).rounded()) * 50)
                    var text = "انتبه، \(cam.type.arabicTitle) بعد \(rounded) متر"
                    if let limit = cam.speedLimit { text += "، السرعة \(limit)" }
                    AudioServicesPlaySystemSound(1057)
                    let u = AVSpeechUtterance(string: text)
                    u.voice = AVSpeechSynthesisVoice(language: "ar-AE") ?? AVSpeechSynthesisVoice(language: "ar-SA")
                    u.rate = 0.52
                    synthesizer.speak(u)
                }
            }
        } else {
            activeAlertCamera = nil
            activeAlertDistance = 0
        }
    }

    private func bearingDegrees(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> Double {
        let lat1 = from.latitude * .pi / 180, lon1 = from.longitude * .pi / 180
        let lat2 = to.latitude * .pi / 180, lon2 = to.longitude * .pi / 180
        let dLon = lon2 - lon1
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    private func rebuildMergedCameras() {
        var combined: [TrafficCameraItem] = []
        var seen = Set<String>()
        for c in (userMarkers + wazeAlerts + cloudCameras + osmCameras) where !seen.contains(c.id) {
            seen.insert(c.id); combined.append(c)
        }
        cameras = combined
    }

    private func saveCachedCameras() {
        if let d = try? JSONEncoder().encode(osmCameras) { UserDefaults.standard.set(d, forKey: cacheKey) }
    }
    private func saveUserMarkers() {
        if let d = try? JSONEncoder().encode(userMarkers) { UserDefaults.standard.set(d, forKey: userMarkersKey) }
    }
    private func loadCachedCameras() {
        if let d = UserDefaults.standard.data(forKey: cacheKey), let dec = try? JSONDecoder().decode([TrafficCameraItem].self, from: d) { osmCameras = dec }
        if let d = UserDefaults.standard.data(forKey: userMarkersKey), let dec = try? JSONDecoder().decode([TrafficCameraItem].self, from: d) { userMarkers = dec }
        rebuildMergedCameras()
    }
}
