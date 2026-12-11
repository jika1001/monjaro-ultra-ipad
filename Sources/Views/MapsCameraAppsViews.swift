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
        ("Google Maps", "map.fill", LiquidGlass.emerald, "comgooglemaps://"),
        ("YouTube", "play.rectangle.fill", LiquidGlass.crimson, "youtube://"),
        ("Spotify", "music.note.list", LiquidGlass.emerald, "spotify://"),
        ("Apple Music", "music.note", Color.pink, "music://"),
        ("Podcasts", "mic.fill", Color.purple, "podcasts://"),
        ("WhatsApp", "message.fill", LiquidGlass.emerald, "whatsapp://"),
        ("Safari", "safari.fill", LiquidGlass.iceSoft, "https://www.google.com"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("تطبيقات القيادة — Monjaro Ultra")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(LiquidGlass.textPrimary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 4), spacing: 14) {
                ForEach(apps, id: \.name) { app in
                    Button {
                        if let u = URL(string: app.url) { UIApplication.shared.open(u) }
                    } label: {
                        VStack(spacing: 10) {
                            Image(systemName: app.icon)
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundColor(app.color)
                                .frame(width: 58, height: 58)
                                .background(app.color.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            Text(app.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(LiquidGlass.textPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(Color.white.opacity(0.04))
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Apple Shortcuts Zero-Touch Automation Tip
            HStack(spacing: 14) {
                Image(systemName: "bolt.horizontal.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(LiquidGlass.iceBlue)
                VStack(alignment: .leading, spacing: 3) {
                    Text("أتمتة التشغيل التلقائي مع المونجارو (Apple Shortcuts)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Text("في تطبيق Shortcuts على الآيباد: أنشئ Automation عند الاتصال بـ Bluetooth المونجارو ← Open URL: monjaroultra://connect")
                        .font(.system(size: 12))
                        .foregroundColor(LiquidGlass.textMuted)
                }
                Spacer()
                Button("إعداد OBD-II", action: onConnectObd)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(LiquidGlass.iceBlue)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
            }
            .padding(16)
            .background(Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            Spacer()
        }
        .glassCard(cornerRadius: 28, padding: 22)
    }
}
