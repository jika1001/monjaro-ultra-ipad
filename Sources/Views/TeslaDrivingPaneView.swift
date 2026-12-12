import SwiftUI

/// Left 33% Persistent Tesla V12 Driving Visualization Pane tailored for Geely Monjaro 2026.
struct TeslaDrivingPaneView: View {
    @EnvironmentObject var obd: OBD2Manager
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var media: MediaController
    @EnvironmentObject var cockpit: CockpitIntelligenceManager

    let onOpenControls: () -> Void
    let onOpenCamera: () -> Void
    let onToggleNightDimmer: () -> Void
    let nightDimmer: Bool

    @State private var speedLimit: Int = 120
    @State private var bottomCardPage: Int = 0
    @State private var prevSpeed: Int = 0

    private let uaeLimits = [60, 80, 100, 120, 140]

    private var liveSpeed: Int {
        (obd.state == .connected || obd.state == .demo) ? obd.speedKmh : location.gpsSpeedKmh
    }

    private var isBraking: Bool {
        liveSpeed == 0 || liveSpeed < prevSpeed - 2 || cockpit.isBraking
    }

    var body: some View {
        VStack(spacing: 0) {
            // MARK: - Top Telemetry Strip (Speed + PRND + UAE Limit + Fuel/Temp)
            VStack(spacing: 10) {
                HStack(alignment: .top) {
                    // Gear Strip (P R N D)
                    HStack(spacing: 8) {
                        ForEach(["P", "R", "N", "D"], id: \.self) { gear in
                            let active = (gear == "P" && liveSpeed == 0) || (gear == "D" && liveSpeed > 0)
                            Text(gear)
                                .font(.system(size: 15, weight: active ? .bold : .medium, design: .rounded))
                                .foregroundColor(active ? LiquidGlass.textPrimary : LiquidGlass.textMuted.opacity(0.45))
                        }
                    }
                    .padding(.top, 6)

                    Spacer()

                    // UAE Speed Limit Sign (Tap to cycle 60/80/100/120/140)
                    Button {
                        if let idx = uaeLimits.firstIndex(of: speedLimit) {
                            speedLimit = uaeLimits[(idx + 1) % uaeLimits.count]
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 44, height: 44)
                            Circle()
                                .strokeBorder(Color(red: 0.86, green: 0.14, blue: 0.14), lineWidth: 4.5)
                                .frame(width: 44, height: 44)
                            Text("\(speedLimit)")
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundColor(.black)
                        }
                    }
                    .buttonStyle(.plain)
                }

                // Huge Tesla Digital Speedometer
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(liveSpeed)")
                        .font(.system(size: 74, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(liveSpeed > speedLimit ? LiquidGlass.crimson : LiquidGlass.textPrimary)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.15), value: liveSpeed)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("km/h")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundColor(LiquidGlass.textMuted)
                        if obd.state == .connected || obd.state == .demo {
                            Text("\(obd.rpm) RPM")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(LiquidGlass.iceBlue)
                        }
                    }
                    Spacer()
                }

                // Compact Fuel, Coolant & OBD Status Bar
                HStack(spacing: 10) {
                    miniMetricPill(
                        icon: "fuelpump.fill",
                        text: obd.fuelLevelPct > 0 ? "\(obd.fuelLevelPct)%" : "—%",
                        color: (1...15).contains(obd.fuelLevelPct) ? LiquidGlass.amber : LiquidGlass.emerald
                    )
                    miniMetricPill(
                        icon: "thermometer.medium",
                        text: obd.coolantTempC > 0 ? "\(obd.coolantTempC)°C" : "—°C",
                        color: obd.coolantTempC > 102 ? LiquidGlass.crimson : LiquidGlass.iceBlue
                    )
                    miniMetricPill(
                        icon: "bolt.car.fill",
                        text: obd.batteryVoltage > 0 ? String(format: "%.1fV", obd.batteryVoltage) : "OBD",
                        color: obd.state == .connected ? LiquidGlass.emerald : LiquidGlass.textMuted
                    )
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)

            // MARK: - Center Animated Tesla-Style Road & Geely Monjaro Visualization
            ZStack {
                TeslaRoadCanvas(speedKmh: liveSpeed, isBraking: isBraking, lateralG: cockpit.lateralG)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Quick Action Overlay Buttons flanking the car
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        quickCarPill(
                            icon: obd.state == .demo ? "stop.circle.fill" : "play.circle.fill",
                            label: obd.state == .demo ? "إيقاف Demo" : "محاكاة",
                            active: obd.state == .demo
                        ) {
                            obd.toggleDemoMode()
                        }
                        quickCarPill(icon: "video.fill", label: "كاميرا", active: false) {
                            onOpenCamera()
                        }
                        quickCarPill(
                            icon: nightDimmer ? "moon.fill" : "sun.max.fill",
                            label: nightDimmer ? "ليلي" : "سطوع",
                            active: nightDimmer
                        ) {
                            onToggleNightDimmer()
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // MARK: - Bottom Swipeable Tesla Mini-Card (Media / Engine / Quick Nav)
            TabView(selection: $bottomCardPage) {
                mediaMiniCard.tag(0)
                engineMiniCard.tag(1)
                tripMiniCard.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .automatic))
            .frame(height: 122)
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.055, green: 0.071, blue: 0.098),
                    Color(red: 0.031, green: 0.043, blue: 0.063),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .onChange(of: liveSpeed) { oldVal, _ in
            prevSpeed = oldVal
        }
    }

    private var mediaMiniCard: some View {
        HStack(spacing: 12) {
            Group {
                if let art = media.artwork {
                    Image(uiImage: art)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LiquidGlass.iceBlue.opacity(0.16))
                        Image(systemName: "music.note")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(LiquidGlass.iceBlue)
                    }
                }
            }
            .frame(width: 54, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(media.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(LiquidGlass.textPrimary)
                    .lineLimit(1)
                Text(media.artist)
                    .font(.system(size: 12))
                    .foregroundColor(LiquidGlass.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)

            HStack(spacing: 10) {
                Button { media.previousTrack() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 15))
                        .foregroundColor(LiquidGlass.textPrimary)
                }
                Button { media.togglePlayPause() } label: {
                    Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 18))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .frame(width: 36, height: 36)
                        .background(LiquidGlass.iceBlue.opacity(0.28))
                        .clipShape(Circle())
                }
                Button { media.nextTrack() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 15))
                        .foregroundColor(LiquidGlass.textPrimary)
                }
            }
            .buttonStyle(.plain)
        }
        .glassCard(cornerRadius: 20, padding: 14)
        .padding(.horizontal, 2)
    }

    private var engineMiniCard: some View {
        Button(action: onOpenControls) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("حالة محرك المونجارو")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(LiquidGlass.iceBlue)
                    Text(obd.state.rawValue)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .lineLimit(1)
                    Text("حمل المحرك: \(obd.engineLoadPct)%  •  دعسة: \(obd.throttlePct)%")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundColor(LiquidGlass.textMuted)
                }
                Spacer()
                Image(systemName: "chevron.left.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(LiquidGlass.textMuted)
            }
            .glassCard(cornerRadius: 20, padding: 14)
            .padding(.horizontal, 2)
        }
        .buttonStyle(.plain)
    }

    private var tripMiniCard: some View {
        Button(action: onOpenControls) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("الرحلة والأداء المباشر")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(LiquidGlass.iceBlue)
                    Text(String(format: "%.1f كم  •  أقصى سرعة %d", cockpit.tripDistanceKm, cockpit.maxSpeedKmh))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Text(String(format: "أقصى جاذبية %.2fG  •  الطقس %@", cockpit.peakG, cockpit.tempC.map { "\($0)°C" } ?? "—"))
                        .font(.system(size: 11, design: .rounded))
                        .foregroundColor(LiquidGlass.textMuted)
                }
                Spacer()
                Image(systemName: "gauge.with.dots.needle.67percent")
                    .font(.system(size: 22))
                    .foregroundColor(LiquidGlass.iceBlue)
            }
            .glassCard(cornerRadius: 20, padding: 14)
            .padding(.horizontal, 2)
        }
        .buttonStyle(.plain)
    }

    private func miniMetricPill(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(color)
            Text(text)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(LiquidGlass.textPrimary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.06))
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.8))
    }

    private func quickCarPill(icon: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(active ? LiquidGlass.iceBlue : LiquidGlass.textPrimary)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(active ? LiquidGlass.iceBlue.opacity(0.20) : Color.white.opacity(0.07))
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(active ? LiquidGlass.iceBlue.opacity(0.65) : Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Animated 3D-Perspective Road & Stylized Top-Down Geely Monjaro 2026 Silhouette
struct TeslaRoadCanvas: View {
    let speedKmh: Int
    let isBraking: Bool
    let lateralG: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let velocity = max(0.0, Double(speedKmh)) / 32.0
            let phase = (t * velocity).truncatingRemainder(dividingBy: 1.0)

            Canvas { ctx, size in
                let w = size.width
                let h = size.height
                let cx = w / 2.0
                let horizonY = h * 0.14
                let bottomY = h * 0.90

                // Perspective road lane lines
                let topHalfW = w * 0.13
                let botHalfW = w * 0.44

                // Subtle road surface glow
                var roadPath = Path()
                roadPath.move(to: CGPoint(x: cx - topHalfW, y: horizonY))
                roadPath.addLine(to: CGPoint(x: cx + topHalfW, y: horizonY))
                roadPath.addLine(to: CGPoint(x: cx + botHalfW, y: bottomY))
                roadPath.addLine(to: CGPoint(x: cx - botHalfW, y: bottomY))
                roadPath.closeSubpath()
                ctx.fill(
                    roadPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            LiquidGlass.iceBlue.opacity(0.02),
                            LiquidGlass.iceBlue.opacity(0.07),
                            Color.clear,
                        ]),
                        startPoint: CGPoint(x: cx, y: horizonY),
                        endPoint: CGPoint(x: cx, y: bottomY)
                    )
                )

                // Outer lane boundaries
                let laneColor = speedKmh > 0 ? LiquidGlass.iceBlue.opacity(0.55) : Color.white.opacity(0.20)
                var leftEdge = Path()
                leftEdge.move(to: CGPoint(x: cx - topHalfW, y: horizonY))
                leftEdge.addLine(to: CGPoint(x: cx - botHalfW, y: bottomY))
                ctx.stroke(leftEdge, with: .color(laneColor), lineWidth: 2)

                var rightEdge = Path()
                rightEdge.move(to: CGPoint(x: cx + topHalfW, y: horizonY))
                rightEdge.addLine(to: CGPoint(x: cx + botHalfW, y: bottomY))
                ctx.stroke(rightEdge, with: .color(laneColor), lineWidth: 2)

                // Animated center dashed markers moving with speed
                let dashCount = 6
                for i in 0..<dashCount {
                    let p0 = (Double(i) + phase) / Double(dashCount)
                    let p1 = min(1.0, p0 + 0.08)
                    // Quadratic perspective easing
                    let y0 = horizonY + (bottomY - horizonY) * (p0 * p0)
                    let y1 = horizonY + (bottomY - horizonY) * (p1 * p1)
                    var dash = Path()
                    dash.move(to: CGPoint(x: cx, y: y0))
                    dash.addLine(to: CGPoint(x: cx, y: y1))
                    ctx.stroke(dash, with: .color(Color.white.opacity(0.22 * p0)), lineWidth: 1.5 + 2.0 * p0)
                }

                // Stylized Geely Monjaro 2026 Top-Down SUV in center
                let carW = min(w * 0.34, 118.0)
                let carH = carW * 1.98
                let carY = h * 0.50
                let leanShift = max(-18.0, min(18.0, lateralG * 22.0))
                let carRect = CGRect(x: cx - carW / 2 + leanShift, y: carY - carH / 2, width: carW, height: carH)

                // Headlight LED beams ahead of car
                var beamPath = Path()
                beamPath.move(to: CGPoint(x: carRect.minX + 10, y: carRect.minY + 6))
                beamPath.addLine(to: CGPoint(x: carRect.minX - 24, y: horizonY + 12))
                beamPath.addLine(to: CGPoint(x: carRect.maxX + 24, y: horizonY + 12))
                beamPath.addLine(to: CGPoint(x: carRect.maxX - 10, y: carRect.minY + 6))
                beamPath.closeSubpath()
                ctx.fill(
                    beamPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            LiquidGlass.iceSoft.opacity(0.22),
                            Color.clear,
                        ]),
                        startPoint: CGPoint(x: cx, y: carRect.minY),
                        endPoint: CGPoint(x: cx, y: horizonY + 12)
                    )
                )

                // Soft under-car ground shadow
                let shadowRect = carRect.insetBy(dx: -8, dy: -6).offsetBy(dx: 0, dy: 8)
                ctx.fill(
                    Path(roundedRect: shadowRect, cornerRadius: 34),
                    with: .color(Color.black.opacity(0.65))
                )

                // Monjaro SUV Metallic Platinum Body
                let bodyPath = Path(roundedRect: carRect, cornerRadius: 28)
                ctx.fill(
                    bodyPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(red: 0.78, green: 0.82, blue: 0.88),
                            Color(red: 0.45, green: 0.50, blue: 0.58),
                            Color(red: 0.25, green: 0.29, blue: 0.35),
                        ]),
                        startPoint: CGPoint(x: carRect.minX, y: carRect.minY),
                        endPoint: CGPoint(x: carRect.maxX, y: carRect.maxY)
                    )
                )
                ctx.stroke(bodyPath, with: .color(Color.white.opacity(0.45)), lineWidth: 1.2)

                // Panoramic Glass Roof & Windshield
                let glassRect = CGRect(
                    x: carRect.minX + carW * 0.14,
                    y: carRect.minY + carH * 0.22,
                    width: carW * 0.72,
                    height: carH * 0.56
                )
                let glassPath = Path(roundedRect: glassRect, cornerRadius: 16)
                ctx.fill(
                    glassPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(red: 0.07, green: 0.11, blue: 0.17),
                            Color(red: 0.03, green: 0.05, blue: 0.08),
                        ]),
                        startPoint: CGPoint(x: glassRect.minX, y: glassRect.minY),
                        endPoint: CGPoint(x: glassRect.maxX, y: glassRect.maxY)
                    )
                )
                ctx.stroke(glassPath, with: .color(Color.white.opacity(0.18)), lineWidth: 0.9)

                // Front LED DRL strip
                let drlL = CGRect(x: carRect.minX + 10, y: carRect.minY + 3, width: carW * 0.24, height: 3.5)
                let drlR = CGRect(x: carRect.maxX - 10 - carW * 0.24, y: carRect.minY + 3, width: carW * 0.24, height: 3.5)
                ctx.fill(Path(roundedRect: drlL, cornerRadius: 2), with: .color(.white))
                ctx.fill(Path(roundedRect: drlR, cornerRadius: 2), with: .color(.white))

                // Signature Monjaro Full-Width Rear Tail Light Bar
                let tailRect = CGRect(x: carRect.minX + 10, y: carRect.maxY - 6, width: carW - 20, height: 4)
                let tailColor = isBraking ? LiquidGlass.crimson : LiquidGlass.crimson.opacity(0.45)
                ctx.fill(Path(roundedRect: tailRect, cornerRadius: 2), with: .color(tailColor))
            }
        }
    }
}
