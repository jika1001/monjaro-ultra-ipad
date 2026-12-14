import SwiftUI
import WebKit
import CoreLocation

struct TeslaTrafficRadarView: View {
    enum RadarTab: String, CaseIterable, Identifiable {
        case scanner = "الكاميرات حولك"
        case wazeLive = "Waze المباشر"
        case twoGis = "2GIS والتطبيقات"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .scanner: return "dot.radiowaves.left.and.right"
            case .wazeLive: return "location.magnifyingglass"
            case .twoGis: return "map.circle.fill"
            }
        }
    }

    @EnvironmentObject var radar: TrafficCameraManager
    @EnvironmentObject var location: LocationManager
    @Environment(\.openURL) private var openURL

    let onFocusCamera: (TrafficCameraItem) -> Void
    let onClose: () -> Void

    @State private var selectedTab: RadarTab = .scanner
    @State private var selectedFilter: TrafficCameraType? = nil
    @State private var aheadOnly: Bool = false
    @State private var webReloadToken = UUID()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(LiquidGlass.crimson)
                    Text("رادار المونجارو")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Text("• \(radar.cameras.count) نقطة")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(LiquidGlass.textMuted)
                }
                Spacer()
                HStack(spacing: 6) {
                    ForEach(RadarTab.allCases) { tab in
                        let active = selectedTab == tab
                        Button { selectedTab = tab } label: {
                            HStack(spacing: 6) {
                                Image(systemName: tab.icon).font(.system(size: 12, weight: .semibold))
                                Text(tab.rawValue).font(.system(size: 12, weight: .bold))
                            }
                            .foregroundColor(active ? .black : LiquidGlass.textPrimary)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(active ? LiquidGlass.iceBlue : Color.white.opacity(0.08))
                            .clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.10)).clipShape(Circle())
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 18).padding(.vertical, 10)
            .background(LiquidGlass.surface.opacity(0.96))

            Divider().background(Color.white.opacity(0.08))

            Group {
                switch selectedTab {
                case .scanner: liveScannerTab
                case .wazeLive: wazeLiveTab
                case .twoGis: twoGisAndAppsTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LiquidGlass.canvas.opacity(0.97))
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1))
        .shadow(color: .black.opacity(0.6), radius: 24, y: 12)
    }

    private var liveScannerTab: some View {
        let baseItems = radar.sortedCameras(from: location.coordinate, filter: selectedFilter)
        let annotated = baseItems.map { entry in
            (
                camera: entry.camera,
                distance: entry.distance,
                cardinal: entry.cardinal,
                relDir: radar.relativeDirectionLabel(from: location.coordinate, heading: location.headingDegrees, to: entry.camera.coordinate)
            )
        }
        let aheadItems = annotated.filter { $0.relDir == "أمامك" }
        let orderedItems: [(camera: TrafficCameraItem, distance: Double, cardinal: String, relDir: String)] = aheadOnly
            ? aheadItems
            : (aheadItems + annotated.filter { $0.relDir != "أمامك" })
        let speedCount = radar.cameras.filter { $0.type == .speed || $0.type == .averageSpeed }.count
        let tollCount = radar.cameras.filter { $0.type == .toll }.count
        let heroEntry = aheadItems.first ?? annotated.first

        return VStack(spacing: 10) {
            // Single sleek filter strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { aheadOnly.toggle() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "location.north.fill").font(.system(size: 11, weight: .bold))
                            Text("أمامك فقط (\(aheadItems.count))").font(.system(size: 12, weight: .bold))
                        }
                        .foregroundColor(aheadOnly ? .black : LiquidGlass.emerald)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(aheadOnly ? LiquidGlass.emerald : LiquidGlass.emerald.opacity(0.14))
                        .clipShape(Capsule())
                    }.buttonStyle(.plain)

                    filterChip(title: "الكل (\(radar.cameras.count))", active: selectedFilter == nil, tint: LiquidGlass.iceBlue) {
                        selectedFilter = nil
                    }

                    ForEach(TrafficCameraType.allCases) { t in
                        let cnt = radar.cameras.filter { $0.type == t }.count
                        if cnt > 0 || selectedFilter == t {
                            filterChip(title: "\(t.shortFilterTitle) (\(cnt))", active: selectedFilter == t, tint: t.tintColor) {
                                selectedFilter = (selectedFilter == t) ? nil : t
                            }
                        }
                    }
                }.padding(.horizontal, 16)
            }
            .padding(.top, 10)

            HStack(spacing: 14) {
                // Left Radar Command Column (zero dead space)
                VStack(spacing: 10) {
                    RadarScopeHUDView(
                        userCoord: location.coordinate,
                        headingDegrees: location.headingDegrees,
                        cameras: Array(baseItems.prefix(35))
                    )

                    if let hero = heroEntry {
                        Button { onFocusCamera(hero.camera) } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(hero.relDir == "أمامك" ? "أقرب رادار أمامك" : "أقرب نقطة مرصودة")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(LiquidGlass.textMuted)
                                    Text(hero.camera.type.arabicTitle)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(LiquidGlass.textPrimary)
                                        .lineLimit(1)
                                    HStack(spacing: 6) {
                                        Text(radar.formattedDistance(hero.distance))
                                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(hero.distance < 850 ? LiquidGlass.crimson : LiquidGlass.iceBlue)
                                        Text("• \(hero.relDir)")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(hero.relDir == "أمامك" ? LiquidGlass.emerald : LiquidGlass.textMuted)
                                    }
                                }
                                Spacer(minLength: 4)
                                if let limit = hero.camera.speedLimit {
                                    Text("\(limit)")
                                        .font(.system(size: 14, weight: .black, design: .rounded))
                                        .foregroundColor(.black)
                                        .frame(width: 36, height: 36)
                                        .background(Color.white)
                                        .clipShape(Circle())
                                        .overlay(Circle().strokeBorder(LiquidGlass.crimson, lineWidth: 3.5))
                                } else {
                                    Image(systemName: hero.camera.type.sfSymbol)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(hero.camera.type.tintColor)
                                        .frame(width: 36, height: 36)
                                        .background(hero.camera.type.tintColor.opacity(0.16))
                                        .clipShape(Circle())
                                }
                            }
                            .padding(11)
                            .background(hero.distance < 850 ? LiquidGlass.crimson.opacity(0.12) : Color.white.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(hero.distance < 850 ? LiquidGlass.crimson.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1)
                            )
                        }.buttonStyle(.plain)
                    }

                    // Compact Live Counters
                    HStack(spacing: 8) {
                        radarStatTile(title: "رادار سرعة", value: "\(speedCount)", color: LiquidGlass.crimson)
                        radarStatTile(title: "بوابة سالك", value: "\(tollCount)", color: Color.purple)
                    }

                    // Bottom Action Controls inside the left card
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            Button { radar.forceRefresh(around: location.coordinate) } label: {
                                HStack(spacing: 5) {
                                    if radar.isLoading { ProgressView().scaleEffect(0.75) } else { Image(systemName: "arrow.clockwise") }
                                    Text("مسح الآن")
                                }
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(LiquidGlass.iceBlue)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }.buttonStyle(.plain)

                            Button { radar.addRoadMarkerHere(at: location.coordinate) } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                    Text("بلاغ")
                                }
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(Color.blue.opacity(0.85))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }.buttonStyle(.plain)
                        }

                        Button { radar.voiceAlertsEnabled.toggle() } label: {
                            HStack(spacing: 6) {
                                Image(systemName: radar.voiceAlertsEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                                Text(radar.voiceAlertsEnabled ? "التنبيه الصوتي مُفعّل" : "التنبيه الصوتي صامت")
                                Spacer()
                                Text("v\(radar.cloudVersion)")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundColor(LiquidGlass.textMuted)
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(radar.voiceAlertsEnabled ? LiquidGlass.emerald : LiquidGlass.textMuted)
                            .padding(.horizontal, 11).padding(.vertical, 8)
                            .background(Color.white.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }.buttonStyle(.plain)
                    }
                }
                .frame(width: 282)
                .glassCard(cornerRadius: 20, padding: 14)

                // Right Clean Minimalist Camera List
                if orderedItems.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: aheadOnly ? "checkmark.shield.fill" : "dot.radiowaves.left.and.right")
                            .font(.system(size: 36))
                            .foregroundColor(aheadOnly ? LiquidGlass.emerald : LiquidGlass.textMuted)
                        Text(
                            aheadOnly
                            ? "الطريق أمامك صافٍ — لا توجد كاميرات أمامك حالياً"
                            : (radar.isLoading ? "جاري فحص الكاميرات حول موقعك..." : "لا توجد كاميرات مطابقة — اضغط مسح الآن")
                        )
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(LiquidGlass.textMuted)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            let visible = Array(orderedItems.prefix(60))
                            ForEach(Array(visible.enumerated()), id: \.element.camera.id) { idx, entry in
                                let cam = entry.camera
                                let isAhead = entry.relDir == "أمامك"
                                let isUrgent = entry.distance < 850
                                Button { onFocusCamera(cam) } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            Circle()
                                                .fill(cam.type.tintColor.opacity(isUrgent ? 0.24 : 0.14))
                                                .frame(width: 38, height: 38)
                                            Image(systemName: cam.type.sfSymbol)
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundColor(cam.type.tintColor)
                                        }

                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(cam.type.arabicTitle)
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(LiquidGlass.textPrimary)
                                                if cam.label != cam.type.arabicTitle {
                                                    Text("• \(cam.label)")
                                                        .font(.system(size: 12))
                                                        .foregroundColor(LiquidGlass.textMuted)
                                                        .lineLimit(1)
                                                }
                                            }
                                            HStack(spacing: 8) {
                                                Text(entry.relDir)
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundColor(isAhead ? LiquidGlass.emerald : LiquidGlass.textMuted)
                                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                                    .background(isAhead ? LiquidGlass.emerald.opacity(0.15) : Color.white.opacity(0.06))
                                                    .clipShape(Capsule())
                                                Text(cam.directionText ?? entry.cardinal)
                                                    .font(.system(size: 11))
                                                    .foregroundColor(LiquidGlass.textMuted)
                                                    .lineLimit(1)
                                            }
                                        }

                                        Spacer()

                                        if let limit = cam.speedLimit {
                                            Text("\(limit)")
                                                .font(.system(size: 13, weight: .black, design: .rounded))
                                                .foregroundColor(.black)
                                                .frame(width: 34, height: 34)
                                                .background(Color.white)
                                                .clipShape(Circle())
                                                .overlay(Circle().strokeBorder(LiquidGlass.crimson, lineWidth: 3))
                                        }

                                        HStack(spacing: 8) {
                                            if cam.source == "User" {
                                                Button {
                                                    withAnimation(.easeOut(duration: 0.2)) {
                                                        radar.removeUserMarker(id: cam.id)
                                                    }
                                                } label: {
                                                    Image(systemName: "trash.fill")
                                                        .font(.system(size: 12, weight: .bold))
                                                        .foregroundColor(LiquidGlass.crimson)
                                                        .frame(width: 28, height: 28)
                                                        .background(LiquidGlass.crimson.opacity(0.16))
                                                        .clipShape(Circle())
                                                }.buttonStyle(.plain)
                                            }
                                            Text(radar.formattedDistance(entry.distance))
                                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundColor(isUrgent ? LiquidGlass.crimson : LiquidGlass.textPrimary)
                                            Image(systemName: "chevron.left")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(LiquidGlass.textMuted.opacity(0.6))
                                        }
                                        .frame(minWidth: 74, alignment: .trailing)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                                    .background(isUrgent ? LiquidGlass.crimson.opacity(0.09) : Color.clear)
                                }.buttonStyle(.plain)

                                if idx < visible.count - 1 {
                                    Divider()
                                        .background(Color.white.opacity(0.06))
                                        .padding(.leading, 64)
                                }
                            }
                        }
                    }
                    .background(Color.white.opacity(0.035))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
    }

    private func radarStatTile(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(LiquidGlass.textPrimary)
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(LiquidGlass.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.white.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var wazeLiveTab: some View {
        let lat = location.coordinate.latitude, lon = location.coordinate.longitude
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "location.magnifyingglass").foregroundColor(LiquidGlass.iceBlue)
                Text("خريطة Waze المباشرة — الدوريات المتحركة وبلاغات الطريق والزحام").font(.system(size: 12, weight: .semibold)).foregroundColor(LiquidGlass.textMuted)
                Spacer()
                Button("تحديث") { webReloadToken = UUID() }
                    .font(.system(size: 12, weight: .bold)).foregroundColor(LiquidGlass.textPrimary)
                    .padding(.horizontal, 12).padding(.vertical, 6).background(Color.white.opacity(0.10)).clipShape(Capsule()).buttonStyle(.plain)
                Button("فتح Waze") { if let u = URL(string: "waze://?ll=\(lat),\(lon)") { openURL(u) } }
                    .font(.system(size: 12, weight: .bold)).foregroundColor(.black)
                    .padding(.horizontal, 12).padding(.vertical, 6).background(LiquidGlass.iceBlue).clipShape(Capsule()).buttonStyle(.plain)
            }
            .padding(.horizontal, 16).padding(.vertical, 10).background(LiquidGlass.surface.opacity(0.85))
            if let url = URL(string: "https://embed.waze.com/iframe?zoom=15&lat=\(lat)&lon=\(lon)&pin=1") {
                EmbeddedRadarWebView(url: url).id(webReloadToken)
            }
        }
    }

    private var twoGisAndAppsTab: some View {
        let lat = location.coordinate.latitude, lon = location.coordinate.longitude
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("2GIS المباشر وتطبيقات الملاحة:").font(.system(size: 12, weight: .semibold)).foregroundColor(LiquidGlass.textMuted)
                Spacer()
                quickAppButton("2GIS", color: LiquidGlass.emerald) { if let u = URL(string: "dgis://2gis.ru/geo/\(lon),\(lat)") { openURL(u) } }
                quickAppButton("Waze", color: LiquidGlass.iceBlue) { if let u = URL(string: "waze://?ll=\(lat),\(lon)") { openURL(u) } }
                quickAppButton("Radarbot", color: LiquidGlass.crimson) { if let u = URL(string: "radarbot://") { openURL(u) } }
            }
            .padding(.horizontal, 16).padding(.vertical, 10).background(LiquidGlass.surface.opacity(0.85))
            if let url = URL(string: "https://2gis.ae/geo/\(lon),\(lat)") {
                EmbeddedRadarWebView(url: url)
            }
        }
    }

    private func filterChip(title: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .bold))
                .foregroundColor(active ? .black : LiquidGlass.textPrimary)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(active ? tint : Color.white.opacity(0.08)).clipShape(Capsule())
        }.buttonStyle(.plain)
    }

    private func quickAppButton(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("فتح \(title)").font(.system(size: 12, weight: .bold)).foregroundColor(.black)
                .padding(.horizontal, 12).padding(.vertical, 6).background(color).clipShape(Capsule())
        }.buttonStyle(.plain)
    }
}

private struct RadarScopeHUDView: View {
    let userCoord: CLLocationCoordinate2D
    let headingDegrees: Double
    let cameras: [(camera: TrafficCameraItem, distance: Double, cardinal: String)]
    private let maxRangeMeters: Double = 4000.0

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                HStack(spacing: 6) {
                    Circle().fill(LiquidGlass.emerald).frame(width: 7, height: 7)
                    Text("رادار 360° الحي").font(.system(size: 13, weight: .bold)).foregroundColor(LiquidGlass.textPrimary)
                }
                Spacer()
                Text("نطاق 4 كم").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(LiquidGlass.iceBlue)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let angle = (t * 72.0).truncatingRemainder(dividingBy: 360.0)
                let pulse1 = (t * 0.42).truncatingRemainder(dividingBy: 1.0)
                let pulse2 = (t * 0.42 + 0.5).truncatingRemainder(dividingBy: 1.0)
                let blipPulse = 0.65 + 0.35 * sin(t * 4.5)

                ZStack {
                    // Deep Glass Radar Dish
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [LiquidGlass.iceBlue.opacity(0.11), Color(red: 0.02, green: 0.05, blue: 0.08).opacity(0.95)],
                                center: .center,
                                startRadius: 6,
                                endRadius: 122
                            )
                        )
                        .frame(width: 244, height: 244)
                        .overlay(Circle().strokeBorder(LiquidGlass.iceBlue.opacity(0.32), lineWidth: 1.2))

                    // Smooth 60Hz Conic Phosphor Sweep
                    Circle()
                        .fill(
                            AngularGradient(
                                gradient: Gradient(stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .clear, location: 0.68),
                                    .init(color: LiquidGlass.iceBlue.opacity(0.08), location: 0.80),
                                    .init(color: LiquidGlass.iceBlue.opacity(0.32), location: 0.96),
                                    .init(color: LiquidGlass.iceSoft.opacity(0.75), location: 1.0)
                                ]),
                                center: .center,
                                startAngle: .degrees(angle - 360),
                                endAngle: .degrees(angle)
                            )
                        )
                        .frame(width: 242, height: 242)
                        .clipShape(Circle())

                    // Rings, Sonar Pulses, Compass Ticks & Live Camera Blips
                    Canvas { ctx, size in
                        let center = CGPoint(x: size.width / 2, y: size.height / 2)
                        let r = min(size.width, size.height) / 2 - 4

                        // Expanding dual sonar pulse waves
                        for p in [pulse1, pulse2] {
                            let pr = r * CGFloat(p)
                            let alpha = (1.0 - p) * 0.28
                            ctx.stroke(
                                Path(ellipseIn: CGRect(x: center.x - pr, y: center.y - pr, width: pr * 2, height: pr * 2)),
                                with: .color(LiquidGlass.iceBlue.opacity(alpha)),
                                lineWidth: 1.4
                            )
                        }

                        // Concentric distance rings (1km, 2km, 3km)
                        for frac in [CGFloat(0.25), CGFloat(0.50), CGFloat(0.75)] {
                            let rr = r * frac
                            ctx.stroke(
                                Path(ellipseIn: CGRect(x: center.x - rr, y: center.y - rr, width: rr * 2, height: rr * 2)),
                                with: .color(Color.white.opacity(0.10)),
                                lineWidth: 0.8
                            )
                        }

                        // 30-degree compass ticks
                        for deg in stride(from: 0, to: 360, by: 30) {
                            let rad = Double(deg) * .pi / 180.0
                            let inner = (deg % 90 == 0) ? r - 8 : r - 4
                            var tick = Path()
                            tick.move(to: CGPoint(x: center.x + CGFloat(cos(rad)) * inner, y: center.y + CGFloat(sin(rad)) * inner))
                            tick.addLine(to: CGPoint(x: center.x + CGFloat(cos(rad)) * r, y: center.y + CGFloat(sin(rad)) * r))
                            ctx.stroke(tick, with: .color(LiquidGlass.iceBlue.opacity(deg % 90 == 0 ? 0.55 : 0.22)), lineWidth: deg % 90 == 0 ? 1.5 : 1)
                        }

                        // Leading glowing laser ray
                        let rayRad = angle * .pi / 180.0
                        var ray = Path()
                        ray.move(to: center)
                        ray.addLine(to: CGPoint(x: center.x + CGFloat(cos(rayRad)) * r, y: center.y + CGFloat(sin(rayRad)) * r))
                        ctx.stroke(ray, with: .color(LiquidGlass.iceSoft.opacity(0.85)), lineWidth: 1.6)

                        // Camera Blips
                        for entry in cameras where entry.distance <= maxRangeMeters {
                            let b = bearingRad(from: userCoord, to: entry.camera.coordinate)
                            let rel = b - (headingDegrees * .pi / 180.0) - (.pi / 2.0)
                            let df = min(0.92, entry.distance / maxRangeMeters)
                            let bx = center.x + CGFloat(cos(rel) * df) * r
                            let by = center.y + CGFloat(sin(rel) * df) * r
                            let c = entry.camera.type.tintColor
                            let haloR: CGFloat = entry.distance < 850 ? CGFloat(9.0 + 3.0 * blipPulse) : 7.5
                            ctx.fill(Path(ellipseIn: CGRect(x: bx - haloR, y: by - haloR, width: haloR * 2, height: haloR * 2)), with: .color(c.opacity(0.28 * blipPulse)))
                            ctx.fill(Path(ellipseIn: CGRect(x: bx - 3.5, y: by - 3.5, width: 7, height: 7)), with: .color(c))
                        }

                        // Center Monjaro Car Beacon
                        ctx.fill(Path(ellipseIn: CGRect(x: center.x - 8, y: center.y - 8, width: 16, height: 16)), with: .color(LiquidGlass.emerald.opacity(0.24)))
                        ctx.fill(Path(ellipseIn: CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9)), with: .color(LiquidGlass.emerald))
                    }
                    .frame(width: 244, height: 244)

                    VStack {
                        Text("أمامك")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(LiquidGlass.emerald)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(LiquidGlass.canvas.opacity(0.92))
                            .clipShape(Capsule())
                        Spacer()
                        Text("خلفك")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(LiquidGlass.textMuted)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(LiquidGlass.canvas.opacity(0.92))
                            .clipShape(Capsule())
                    }
                    .frame(height: 246)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
        }
    }

    private func bearingRad(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> Double {
        let lat1 = from.latitude * .pi / 180, lon1 = from.longitude * .pi / 180
        let lat2 = to.latitude * .pi / 180, lon2 = to.longitude * .pi / 180
        let dLon = lon2 - lon1
        return atan2(sin(dLon) * cos(lat2), cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon))
    }
}

private struct EmbeddedRadarWebView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.defaultWebpagePreferences.preferredContentMode = .desktop
        let cleanJS = "(function(){var s=document.createElement('style');s.innerHTML='[class*=\"download\"],[class*=\"banner\"],[class*=\"promo\"],[class*=\"upsell\"],[class*=\"get-app\"],[class*=\"open-app\"],a[href*=\"waze.com/ul\"],.wz-livemap-promo{display:none!important;opacity:0!important;height:0!important;pointer-events:none!important;}';(document.head||document.documentElement).appendChild(s);function n(){document.querySelectorAll('a,button,div').forEach(function(e){var t=(e.innerText||'').trim();if(t==='Open the app'||t==='Download Waze'||t==='Continue to website'||t==='Get the app'){var p=e.closest('div[class]')||e;if(p&&p.offsetHeight<420)p.style.display='none';}});}n();new MutationObserver(n).observe(document.documentElement,{childList:true,subtree:true});})();"
        cfg.userContentController.addUserScript(WKUserScript(source: cleanJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 1.0)
        wv.load(URLRequest(url: url))
        return wv
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {
        if uiView.url?.host != url.host { uiView.load(URLRequest(url: url)) }
    }
}
