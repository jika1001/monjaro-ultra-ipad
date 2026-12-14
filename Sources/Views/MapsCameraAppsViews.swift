import SwiftUI
import MapKit

struct FullscreenMapView: View {
    @EnvironmentObject var location: LocationManager
    @State private var cameraPosition: MapCameraPosition = .userLocation(followsHeading: true, fallback: .automatic)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Map(position: $cameraPosition) {
                UserAnnotation()
            }
            .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .all, showsTraffic: true))
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1))

            HStack(spacing: 10) {
                mapAppPill("Waze", url: "waze://")
                mapAppPill("Google Maps", url: "comgooglemaps://")
                mapAppPill("Apple Maps", url: "maps://")
            }
            .padding(16)
        }
    }

    private func mapAppPill(_ title: String, url: String) -> some View {
        Button {
            if let u = URL(string: url) { UIApplication.shared.open(u) }
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(LiquidGlass.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct CarCameraView: View {
    @StateObject private var camera = CameraManager()
    @State private var showGuidelines = true

    var body: some View {
        ZStack(alignment: .topLeading) {
            CameraPreviewView(session: camera.session)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1))

            if showGuidelines {
                ParkingGuidelinesOverlay()
                    .allowsHitTesting(false)
            }

            HStack {
                Label(camera.activeDeviceName, systemImage: "video.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(LiquidGlass.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                Spacer()
                Button(showGuidelines ? "إخفاء خطوط الركن" : "إظهار خطوط الركن") {
                    showGuidelines.toggle()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(LiquidGlass.iceBlue)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
    }
}

private struct ParkingGuidelinesOverlay: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width
                let h = geo.size.height
                path.move(to: CGPoint(x: w * 0.22, y: h * 0.94))
                path.addLine(to: CGPoint(x: w * 0.36, y: h * 0.56))
                path.move(to: CGPoint(x: w * 0.78, y: h * 0.94))
                path.addLine(to: CGPoint(x: w * 0.64, y: h * 0.56))
            }
            .stroke(LiquidGlass.iceBlue.opacity(0.65), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [10, 8]))
        }
    }
}

struct AppsHubView: View {
    var onConnectObd: () -> Void

    private let apps: [(name: String, icon: String, color: Color, url: String)] = [
        ("Waze", "location.north.fill", LiquidGlass.iceBlue, "waze://"),
        ("2GIS", "map.circle.fill", LiquidGlass.emerald, "dgis://"),
        ("Google Maps", "map.fill", Color(red: 0.28, green: 0.78, blue: 0.48), "comgooglemaps://"),
        ("Radarbot", "dot.radiowaves.left.and.right", LiquidGlass.crimson, "radarbot://"),
        ("YouTube", "play.rectangle.fill", LiquidGlass.crimson, "youtube://"),
        ("Netflix", "film.fill", Color(red: 0.90, green: 0.09, blue: 0.14), "nflx://"),
        ("Shahid", "sparkles.tv.fill", LiquidGlass.emerald, "https://shahid.mbc.net"),
        ("Spotify", "music.note.list", Color(red: 0.12, green: 0.84, blue: 0.38), "spotify://"),
        ("Apple Music", "music.note", Color.pink, "music://"),
        ("Podcasts", "mic.fill", Color.purple, "podcasts://"),
        ("WhatsApp", "message.fill", LiquidGlass.emerald, "whatsapp://"),
        ("Safari", "safari.fill", LiquidGlass.iceSoft, "https://www.google.com"),
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("تطبيقات القيادة — Monjaro Ultra")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Spacer()
                    Text("12 تطبيق سريع")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(LiquidGlass.iceBlue)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(LiquidGlass.iceBlue.opacity(0.14))
                        .clipShape(Capsule())
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 4), spacing: 14) {
                    ForEach(apps, id: \.name) { app in
                        Button {
                            if let u = URL(string: app.url) { UIApplication.shared.open(u) }
                        } label: {
                            VStack(spacing: 10) {
                                Image(systemName: app.icon)
                                    .font(.system(size: 26, weight: .semibold))
                                    .foregroundColor(app.color)
                                    .frame(width: 54, height: 54)
                                    .background(app.color.opacity(0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                Text(app.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(LiquidGlass.textPrimary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.white.opacity(0.045))
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Image(systemName: "rectangle.split.2x1.fill")
                            .font(.system(size: 24))
                            .foregroundColor(LiquidGlass.emerald)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("وضع Split View مع Waze أو 2GIS")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(LiquidGlass.textPrimary)
                            Text("اضغط ••• أعلى الشاشة ← Split View ← اختار Waze/2GIS ليعمل بجانب عداد المونجارو 100% Native.")
                                .font(.system(size: 11))
                                .foregroundColor(LiquidGlass.textMuted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color.white.opacity(0.045))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    HStack(spacing: 12) {
                        Image(systemName: "bolt.horizontal.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(LiquidGlass.iceBlue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("التشغيل التلقائي (Shortcuts)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(LiquidGlass.textPrimary)
                            Text("عند اتصال بلوتوث السيارة ← Open URL: monjaroultra://connect")
                                .font(.system(size: 11))
                                .foregroundColor(LiquidGlass.textMuted)
                        }
                        Spacer(minLength: 4)
                        Button("OBD-II", action: onConnectObd)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(LiquidGlass.iceBlue).clipShape(Capsule())
                            .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color.white.opacity(0.045))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
        .glassCard(cornerRadius: 24, padding: 18)
    }
}
