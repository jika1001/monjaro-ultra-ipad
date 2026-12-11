import SwiftUI
import MapKit

struct DashboardView: View {
    @EnvironmentObject var obd: OBD2Manager
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var media: MediaController
    var onOpenMaps: () -> Void
    var onOpenTelemetry: () -> Void

    @State private var cameraPosition: MapCameraPosition = .userLocation(followsHeading: true, fallback: .automatic)

    private var displaySpeed: Int {
        (obd.state == .connected || obd.state == .demo) ? obd.speedKmh : location.gpsSpeedKmh
    }

    private var speedSourceLabel: String {
        switch obd.state {
        case .connected: return "OBD-II LIVE"
        case .demo:      return "DEMO MODE"
        default:         return "GPS LIVE"
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            // Left 42%: Apple CarPlay Ultra Digital Instrument Cluster
            clusterCard
                .frame(maxWidth: .infinity)
                .layoutPriority(1)

            // Right 58%: Split Navigation Map + Media & Quick Launch
            VStack(spacing: 16) {
                mapCard
                mediaAndQuickRow
            }
            .frame(maxWidth: .infinity)
            .layoutPriority(1.35)
        }
    }

    private var clusterCard: some View {
        VStack(spacing: 16) {
            // Top Car Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("GEELY MONJARO")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .tracking(1.6)
                        .foregroundColor(LiquidGlass.textPrimary)
                    Text(obd.connectedName ?? "2026 GCC · CarPlay Ultra+")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(LiquidGlass.textMuted)
                }
                Spacer()
                Button(action: onOpenTelemetry) {
                    Text(speedSourceLabel)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(obd.state == .connected ? LiquidGlass.emerald : LiquidGlass.iceBlue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.06))
                        .clipShape(Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            Spacer()

            // Sweeping 120Hz Liquid Glass Speed + RPM Arc Gauge
            ZStack {
                // Background Track Arc
                Circle()
                    .trim(from: 0.14, to: 0.86)
                    .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(90))

                // Dynamic RPM / Speed Fill Arc
                let progress = obd.rpm > 0
                    ? min(1.0, Double(obd.rpm) / 7000.0)
                    : min(1.0, Double(displaySpeed) / 180.0)
                Circle()
                    .trim(from: 0.14, to: 0.14 + (0.72 * progress))
                    .stroke(
                        AngularGradient(
                            colors: [LiquidGlass.iceBlue, LiquidGlass.iceSoft, progress > 0.8 ? LiquidGlass.crimson : LiquidGlass.iceBlue],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))
                    .animation(.easeOut(duration: 0.14), value: progress)

                // Digital Speed Readout
                VStack(spacing: 2) {
                    Text("\(displaySpeed)")
                        .font(.system(size: 86, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(LiquidGlass.textPrimary)
                        .contentTransition(.numericText())
                    Text("KM/H")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .tracking(2)
                        .foregroundColor(LiquidGlass.textMuted)

                    if obd.rpm > 0 {
                        Text("\(obd.rpm) RPM")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(LiquidGlass.iceBlue)
                            .padding(.top, 4)
                    }
                }
            }
            .frame(width: 260, height: 260)

            Spacer()

            // Bottom Compact Telemetry Strip (Coolant / Fuel / Battery)
            HStack(spacing: 10) {
                miniStat(icon: "thermometer.medium", label: "الحرارة", value: obd.coolantTempC > 0 ? "\(obd.coolantTempC)°C" : "--")
                miniStat(icon: "fuelpump.fill", label: "الوقود", value: obd.fuelLevelPct > 0 ? "\(obd.fuelLevelPct)%" : "--")
                miniStat(icon: "bolt.car.fill", label: "البطارية", value: obd.batteryVoltage > 0 ? String(format: "%.1fV", obd.batteryVoltage) : "--")
            }
        }
        .glassCard(cornerRadius: 28, padding: 20)
    }

    private func miniStat(icon: String, label: String, value: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(LiquidGlass.iceBlue)
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(LiquidGlass.textPrimary)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(LiquidGlass.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var mapCard: some View {
        ZStack(alignment: .topTrailing) {
            Map(position: $cameraPosition) {
                UserAnnotation()
            }
            .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .including([.gasStation, .evCharger, .parking, .cafe]), showsTraffic: true))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1))

            HStack(spacing: 8) {
                Button(action: onOpenMaps) {
                    Label("توسيع الخريطة", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(12)
        }
        .frame(maxHeight: .infinity)
    }

    private var mediaAndQuickRow: some View {
        HStack(spacing: 16) {
            // Liquid Glass Media Now Playing Card
            HStack(spacing: 14) {
                Group {
                    if let img = media.artwork {
                        Image(uiImage: img).resizable().scaledToFill()
                    } else {
                        ZStack {
                            Color.white.opacity(0.06)
                            Image(systemName: "music.note")
                                .font(.system(size: 24))
                                .foregroundColor(LiquidGlass.iceBlue)
                        }
                    }
                }
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(media.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .lineLimit(1)
                    Text(media.artist)
                        .font(.system(size: 12))
                        .foregroundColor(LiquidGlass.textMuted)
                        .lineLimit(1)

                    HStack(spacing: 18) {
                        Button(action: media.previousTrack) {
                            Image(systemName: "backward.fill").font(.system(size: 16))
                        }
                        Button(action: media.togglePlayPause) {
                            Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 18))
                                .foregroundColor(LiquidGlass.iceBlue)
                        }
                        Button(action: media.nextTrack) {
                            Image(systemName: "forward.fill").font(.system(size: 16))
                        }
                    }
                    .foregroundColor(LiquidGlass.textPrimary)
                    .padding(.top, 2)
                }
                Spacer(minLength: 0)
            }
            .glassCard(cornerRadius: 24, padding: 14)

            // Quick Actions Card (Waze / YouTube / Demo Toggle)
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    quickPill(title: "Waze", icon: "location.north.fill", url: "waze://")
                    quickPill(title: "YouTube", icon: "play.rectangle.fill", url: "youtube://")
                }
                Button(action: obd.toggleDemoMode) {
                    Label(obd.state == .demo ? "إيقاف المحاكاة" : "تجربة العدادات (Demo)", systemImage: "gauge.with.needle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(obd.state == .demo ? LiquidGlass.iceBlue : LiquidGlass.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(obd.state == .demo ? LiquidGlass.iceBlue.opacity(0.18) : Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .frame(width: 220)
            .glassCard(cornerRadius: 24, padding: 14)
        }
        .frame(height: 118)
    }

    private func quickPill(title: String, icon: String, url: String) -> some View {
        Button {
            if let u = URL(string: url) { UIApplication.shared.open(u) }
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(LiquidGlass.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
