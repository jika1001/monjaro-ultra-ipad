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
    @State private var webReloadToken = UUID()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(LiquidGlass.crimson)
                    Text("رادار المونجارو الحي")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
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
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(active ? LiquidGlass.iceBlue : Color.white.opacity(0.08))
                            .clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.10)).clipShape(Circle())
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(LiquidGlass.surface.opacity(0.96))

            Divider().background(Color.white.opacity(0.10))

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
        let items = radar.sortedCameras(from: location.coordinate, filter: selectedFilter)
        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(radar.lastStatus).font(.system(size: 13, weight: .bold)).foregroundColor(LiquidGlass.textPrimary)
                    Text("النطاق: 15 كم رادارات • 4 كم مراقبة • سحابي v\(radar.cloudVersion)").font(.system(size: 11)).foregroundColor(LiquidGlass.textMuted)
                }
                Spacer()
                Button { radar.voiceAlertsEnabled.toggle() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: radar.voiceAlertsEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        Text(radar.voiceAlertsEnabled ? "تنبيه صوتي" : "صامت")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(radar.voiceAlertsEnabled ? LiquidGlass.emerald : LiquidGlass.textMuted)
                    .padding(.horizontal, 11).padding(.vertical, 8)
                    .background(Color.white.opacity(0.08)).clipShape(Capsule())
                }.buttonStyle(.plain)

                Button { radar.addRoadMarkerHere(at: location.coordinate) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text("نقطة تنبيه")
                    }
                    .font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color.blue.opacity(0.85)).clipShape(Capsule())
                }.buttonStyle(.plain)

                Button { radar.forceRefresh(around: location.coordinate) } label: {
                    HStack(spacing: 5) {
                        if radar.isLoading { ProgressView().scaleEffect(0.75) } else { Image(systemName: "arrow.clockwise") }
                        Text("مسح الآن")
                    }
                    .font(.system(size: 12, weight: .bold)).foregroundColor(.black)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(LiquidGlass.iceBlue).clipShape(Capsule())
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 16).padding(.top, 14)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(title: "الكل (\(radar.cameras.count))", active: selectedFilter == nil, tint: LiquidGlass.iceBlue) { selectedFilter = nil }
                    ForEach(TrafficCameraType.allCases) { t in
                        let cnt = radar.cameras.filter { $0.type == t }.count
                        filterChip(title: "\(t.shortFilterTitle) (\(cnt))", active: selectedFilter == t, tint: t.tintColor) {
                            selectedFilter = (selectedFilter == t) ? nil : t
                        }
                    }
                }.padding(.horizontal, 16)
            }

            HStack(spacing: 14) {
                RadarScopeHUDView(userCoord: location.coordinate, headingDegrees: location.headingDegrees, cameras: Array(items.prefix(35)))
                    .frame(width: 270)
                    .glassCard(cornerRadius: 20, padding: 14)
                if items.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 36)).foregroundColor(LiquidGlass.textMuted)
                        Text(radar.isLoading ? "جاري فحص الكاميرات حول موقعك..." : "لا توجد كاميرات مطابقة — اضغط مسح الآن")
                            .font(.system(size: 14, weight: .semibold)).foregroundColor(LiquidGlass.textMuted)
                        Spacer()
                    }.frame(maxWidth: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 10) {
                        ForEach(items.prefix(60), id: \.camera.id) { entry in
                            let cam = entry.camera
                            let relDir = radar.relativeDirectionLabel(from: location.coordinate, heading: location.headingDegrees, to: cam.coordinate)
                            Button { onFocusCamera(cam) } label: {
                                HStack(spacing: 14) {
                                    ZStack {
                                        Circle().fill(cam.type.tintColor.opacity(0.18)).frame(width: 46, height: 46)
                                        Image(systemName: cam.type.sfSymbol).font(.system(size: 20, weight: .bold)).foregroundColor(cam.type.tintColor)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 8) {
                                            Text(cam.type.arabicTitle).font(.system(size: 15, weight: .bold)).foregroundColor(LiquidGlass.textPrimary)
                                            if cam.label != cam.type.arabicTitle {
                                                Text("• \(cam.label)").font(.system(size: 12)).foregroundColor(LiquidGlass.textMuted).lineLimit(1)
                                            }
                                        }
                                        HStack(spacing: 10) {
                                            Label(relDir, systemImage: "location.north.fill").font(.system(size: 12, weight: .semibold)).foregroundColor(LiquidGlass.iceBlue)
                                            if let lens = cam.directionText {
                                                Label("العدسة: \(lens)", systemImage: "arrow.up.right.circle").font(.system(size: 12)).foregroundColor(LiquidGlass.textMuted).lineLimit(1)
                                            } else {
                                                Text("الاتجاه: \(entry.cardinal)").font(.system(size: 12)).foregroundColor(LiquidGlass.textMuted)
                                            }
                                        }
                                    }
                                    Spacer()
                                    if let limit = cam.speedLimit {
                                        Text("\(limit)").font(.system(size: 14, weight: .black, design: .rounded)).foregroundColor(.black)
                                            .frame(width: 38, height: 38).background(Color.white).clipShape(Circle())
                                            .overlay(Circle().strokeBorder(LiquidGlass.crimson, lineWidth: 3.5))
                                    }
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(radar.formattedDistance(entry.distance)).font(.system(size: 16, weight: .bold, design: .rounded)).monospacedDigit()
                                            .foregroundColor(entry.distance < 850 ? LiquidGlass.crimson : LiquidGlass.textPrimary)
                                        Text("عرض").font(.system(size: 11, weight: .semibold)).foregroundColor(LiquidGlass.iceBlue)
                                    }.frame(minWidth: 68, alignment: .trailing)
                                }
                                .padding(12).background(Color.white.opacity(0.045))
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(entry.distance < 850 ? LiquidGlass.crimson.opacity(0.5) : Color.white.opacity(0.08), lineWidth: 1))
                            }.buttonStyle(.plain)
                        }
                        }.padding(.bottom, 12)
                    }
                }
            }.padding(.horizontal, 16).padding(.bottom, 12)
        }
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
        VStack(spacing: 10) {
            HStack {
                Text("رادار 360° الحي").font(.system(size: 13, weight: .bold)).foregroundColor(LiquidGlass.textPrimary)
                Spacer()
                Text("نطاق 4 كم").font(.system(size: 11, weight: .semibold)).foregroundColor(LiquidGlass.iceBlue)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let angle = (timeline.date.timeIntervalSinceReferenceDate * 90.0).truncatingRemainder(dividingBy: 360.0)
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let r = min(size.width, size.height) / 2 - 8
                    for frac in [0.33, 0.66, 1.0] {
                        let rr = r * frac
                        ctx.stroke(Path(ellipseIn: CGRect(x: center.x - rr, y: center.y - rr, width: rr * 2, height: rr * 2)), with: .color(LiquidGlass.iceBlue.opacity(frac == 1.0 ? 0.35 : 0.16)), lineWidth: 1)
                    }
                    var hL = Path(); hL.move(to: CGPoint(x: center.x - r, y: center.y)); hL.addLine(to: CGPoint(x: center.x + r, y: center.y))
                    var vL = Path(); vL.move(to: CGPoint(x: center.x, y: center.y - r)); vL.addLine(to: CGPoint(x: center.x, y: center.y + r))
                    ctx.stroke(hL, with: .color(Color.white.opacity(0.10)), lineWidth: 1)
                    ctx.stroke(vL, with: .color(Color.white.opacity(0.10)), lineWidth: 1)
                    let radStart = (angle - 90) * .pi / 180
                    let radTrail = (angle - 135) * .pi / 180
                    var wedge = Path(); wedge.move(to: center)
                    wedge.addArc(center: center, radius: r, startAngle: .radians(radTrail), endAngle: .radians(radStart), clockwise: false)
                    wedge.closeSubpath()
                    ctx.fill(wedge, with: .radialGradient(Gradient(colors: [LiquidGlass.iceBlue.opacity(0.32), LiquidGlass.iceBlue.opacity(0.05)]), center: center, startRadius: 4, endRadius: r))
                    for entry in cameras where entry.distance <= maxRangeMeters {
                        let b = bearingRad(from: userCoord, to: entry.camera.coordinate)
                        let rel = b - (headingDegrees * .pi / 180.0) - (.pi / 2.0)
                        let df = min(0.95, entry.distance / maxRangeMeters)
                        let bx = center.x + CGFloat(cos(rel) * df) * r
                        let by = center.y + CGFloat(sin(rel) * df) * r
                        let c = entry.camera.type.tintColor
                        ctx.fill(Path(ellipseIn: CGRect(x: bx - 8, y: by - 8, width: 16, height: 16)), with: .color(c.opacity(0.28)))
                        ctx.fill(Path(ellipseIn: CGRect(x: bx - 4, y: by - 4, width: 8, height: 8)), with: .color(c))
                    }
                    ctx.fill(Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)), with: .color(LiquidGlass.emerald))
                }.frame(height: 220)
            }
            if let nearest = cameras.first {
                VStack(spacing: 3) {
                    Text("أقرب نقطة مرصودة").font(.system(size: 11)).foregroundColor(LiquidGlass.textMuted)
                    Text("\(nearest.camera.type.arabicTitle) • \(nearest.distance < 1000 ? "\(Int(nearest.distance)) م" : String(format: "%.1f كم", nearest.distance / 1000))")
                        .font(.system(size: 13, weight: .bold)).foregroundColor(nearest.distance < 850 ? LiquidGlass.crimson : LiquidGlass.iceBlue).lineLimit(1)
                }.padding(.vertical, 6).frame(maxWidth: .infinity).background(Color.white.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius: 12))
            }
            Spacer(minLength: 0)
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
