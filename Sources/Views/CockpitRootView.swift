import SwiftUI

enum CockpitTab: String, CaseIterable, Identifiable {
    case dashboard, maps, telemetry, camera, apps
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.67percent"
        case .maps:      return "map.fill"
        case .telemetry: return "waveform.path.ecg"
        case .camera:    return "video.fill"
        case .apps:      return "square.grid.2x2.fill"
        }
    }

    var label: String {
        switch self {
        case .dashboard: return "القيادة"
        case .maps:      return "الخرائط"
        case .telemetry: return "السيارة"
        case .camera:    return "الكاميرا"
        case .apps:      return "التطبيقات"
        }
    }
}

struct CockpitRootView: View {
    @EnvironmentObject var obd: OBD2Manager
    @EnvironmentObject var location: LocationManager
    @State private var activeTab: CockpitTab = .dashboard
    @State private var nightDimmer: Bool = false
    @State private var now = Date()

    private let clockTimer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            // Deep Carbon atmospheric backdrop with subtle Ice Blue horizon glow
            LiquidGlass.canvas.ignoresSafeArea()
            RadialGradient(
                colors: [LiquidGlass.iceBlue.opacity(0.11), Color.clear],
                center: .topLeading,
                startRadius: 40,
                endRadius: 680
            )
            .ignoresSafeArea()

            HStack(spacing: 16) {
                // Left Persistent CarPlay Ultra Liquid Glass Dock
                sideDock

                // Active Workspace
                Group {
                    switch activeTab {
                    case .dashboard: DashboardView(onOpenMaps: { activeTab = .maps }, onOpenTelemetry: { activeTab = .telemetry })
                    case .maps:      FullscreenMapView()
                    case .telemetry: TelemetryView()
                    case .camera:    CarCameraView()
                    case .apps:      AppsHubView(onConnectObd: { activeTab = .telemetry })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(16)

            // Optional Night Dimmer overlay for comfortable highway night driving
            if nightDimmer {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .onReceive(clockTimer) { now = $0 }
    }

    private var sideDock: some View {
        VStack(spacing: 14) {
            // Live Time + Connection Status Indicators
            VStack(spacing: 4) {
                Text(now, style: .time)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(LiquidGlass.textPrimary)

                HStack(spacing: 6) {
                    statusDot(active: obd.state == .connected || obd.state == .demo, color: obd.state == .connected ? LiquidGlass.emerald : LiquidGlass.iceBlue)
                    statusDot(active: location.hasFix, color: LiquidGlass.iceSoft)
                }
            }
            .padding(.top, 6)

            Divider().background(Color.white.opacity(0.12))

            // Primary CarPlay Ultra Navigation Icons
            VStack(spacing: 10) {
                ForEach(CockpitTab.allCases) { tab in
                    let selected = activeTab == tab
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            activeTab = tab
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 20, weight: .semibold))
                            Text(tab.label)
                                .font(.system(size: 10, weight: .medium))
                        }
                        .frame(width: 66, height: 60)
                        .foregroundColor(selected ? LiquidGlass.textPrimary : LiquidGlass.textMuted)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(selected ? LiquidGlass.iceBlue.opacity(0.24) : Color.white.opacity(0.03))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(selected ? LiquidGlass.iceBlue.opacity(0.75) : Color.white.opacity(0.08), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            // Night Dimmer Toggle
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { nightDimmer.toggle() }
            } label: {
                Image(systemName: nightDimmer ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(nightDimmer ? LiquidGlass.iceBlue : LiquidGlass.textMuted)
                    .frame(width: 52, height: 44)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.bottom, 4)
        }
        .frame(width: 86)
        .glassCard(cornerRadius: 28, padding: 10)
    }

    private func statusDot(active: Bool, color: Color) -> some View {
        Circle()
            .fill(active ? color : Color.white.opacity(0.18))
            .frame(width: 7, height: 7)
    }
}
