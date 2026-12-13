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

    @AppStorage("monjaroPaint") private var paintName: String = "silver"
    @AppStorage("monjaroDriveMode") private var driveMode: String = "COMFORT"
    @State private var speedLimit: Int = 120
    @State private var bottomCardPage: Int = 0
    @State private var prevSpeed: Int = 0
    @State private var doorsOpen: Bool = false
    @State private var carSleeping: Bool = false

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

                VStack(spacing: 6) {
                    GeometryReader { g in
                        let frac = min(1.0, max(0.0, Double(obd.rpm) / 6500.0))
                        let barColor: Color = driveMode == "SPORT" ? LiquidGlass.crimson : (driveMode == "ECO" ? LiquidGlass.emerald : LiquidGlass.iceBlue)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(LinearGradient(colors: [barColor, frac > 0.78 ? LiquidGlass.crimson : barColor.opacity(0.7)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(8, g.size.width * frac))
                                .animation(.easeOut(duration: 0.14), value: obd.rpm)
                        }
                    }.frame(height: 5)

                    HStack(spacing: 6) {
                        ForEach(["ECO", "COMFORT", "SPORT"], id: \.self) { mode in
                            let active = driveMode == mode
                            let tint: Color = mode == "SPORT" ? LiquidGlass.crimson : (mode == "ECO" ? LiquidGlass.emerald : LiquidGlass.iceBlue)
                            Button { withAnimation(.easeInOut(duration: 0.2)) { driveMode = mode } } label: {
                                Text(mode)
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundColor(active ? .black : LiquidGlass.textMuted)
                                    .padding(.horizontal, 9).padding(.vertical, 4)
                                    .background(active ? tint : Color.white.opacity(0.06))
                                    .clipShape(Capsule())
                            }.buttonStyle(.plain)
                        }
                        Spacer()
                        if location.altitudeMeters != 0 {
                            Text("\(location.altitudeMeters)m")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundColor(LiquidGlass.textMuted)
                        }
                    }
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
                TeslaRoadCanvas(speedKmh: liveSpeed, isBraking: isBraking, lateralG: cockpit.lateralG, doorsOpen: doorsOpen && liveSpeed == 0, isSleeping: carSleeping, paintName: paintName, driveMode: driveMode)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.78)) {
                            if liveSpeed == 0 { doorsOpen.toggle() }
                        }
                    }
                    .onLongPressGesture {
                        withAnimation(.easeInOut(duration: 0.5)) { carSleeping.toggle() }
                    }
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

/// Animated 3D-Perspective Road + Photorealistic 3D Geely Monjaro 2026 Studio Render
struct TeslaRoadCanvas: View {
    let speedKmh: Int
    let isBraking: Bool
    let lateralG: Double
    let doorsOpen: Bool
    let isSleeping: Bool
    let paintName: String
    let driveMode: String

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let isMoving = speedKmh > 0 && !isSleeping
            let velocity = isMoving ? Double(speedKmh) / 28.0 : 0.0
            let phase = (t * velocity).truncatingRemainder(dividingBy: 1.0)
            let breathe = 0.5 + 0.5 * sin(t * 2.2)
            let modeTint: Color = driveMode == "SPORT" ? LiquidGlass.crimson : (driveMode == "ECO" ? LiquidGlass.emerald : LiquidGlass.iceBlue)
            let leanShift: CGFloat = isMoving ? max(-18.0, min(18.0, lateralG * 22.0)) : 0
            let leanAngle: Double = isMoving ? max(-5.0, min(5.0, lateralG * 6.5)) : 0

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                ZStack {
                    Canvas { ctx, size in
                        let cx = size.width / 2.0
                        let horizonY = size.height * 0.08
                        let bottomY = size.height * 0.94
                        let topHalfW = size.width * 0.15
                        let botHalfW = size.width * 0.48

                        var roadPath = Path()
                        roadPath.move(to: CGPoint(x: cx - topHalfW, y: horizonY))
                        roadPath.addLine(to: CGPoint(x: cx + topHalfW, y: horizonY))
                        roadPath.addLine(to: CGPoint(x: cx + botHalfW, y: bottomY))
                        roadPath.addLine(to: CGPoint(x: cx - botHalfW, y: bottomY))
                        roadPath.closeSubpath()
                        ctx.fill(roadPath, with: .linearGradient(
                            Gradient(colors: [modeTint.opacity(isSleeping ? 0.01 : 0.03), modeTint.opacity(isMoving ? 0.11 : 0.05), Color.clear]),
                            startPoint: CGPoint(x: cx, y: horizonY), endPoint: CGPoint(x: cx, y: bottomY)
                        ))

                        let laneColor = isSleeping ? Color.white.opacity(0.08) : (isMoving ? modeTint.opacity(0.70) : Color.white.opacity(0.20))
                        var lEdge = Path(); lEdge.move(to: CGPoint(x: cx - topHalfW, y: horizonY)); lEdge.addLine(to: CGPoint(x: cx - botHalfW, y: bottomY))
                        var rEdge = Path(); rEdge.move(to: CGPoint(x: cx + topHalfW, y: horizonY)); rEdge.addLine(to: CGPoint(x: cx + botHalfW, y: bottomY))
                        ctx.stroke(lEdge, with: .color(laneColor), lineWidth: 2)
                        ctx.stroke(rEdge, with: .color(laneColor), lineWidth: 2)

                        if isMoving {
                            for i in 0..<6 {
                                let p0 = (Double(i) + phase) / 6.0
                                let p1 = min(1.0, p0 + 0.08)
                                let y0 = horizonY + (bottomY - horizonY) * (p0 * p0)
                                let y1 = horizonY + (bottomY - horizonY) * (p1 * p1)
                                var dash = Path(); dash.move(to: CGPoint(x: cx, y: y0)); dash.addLine(to: CGPoint(x: cx, y: y1))
                                ctx.stroke(dash, with: .color(Color.white.opacity(0.24 * p0)), lineWidth: 1.5 + 2.2 * p0)
                            }
                        }

                        if !isSleeping {
                            let beamAlpha = isMoving ? 0.28 : (0.14 + 0.04 * breathe)
                            let headlightY = size.height * 0.31
                            var beam = Path()
                            beam.move(to: CGPoint(x: cx + leanShift - 34, y: headlightY))
                            beam.addLine(to: CGPoint(x: cx + leanShift - 92, y: horizonY))
                            beam.addLine(to: CGPoint(x: cx + leanShift + 92, y: horizonY))
                            beam.addLine(to: CGPoint(x: cx + leanShift + 34, y: headlightY))
                            beam.closeSubpath()
                            ctx.fill(beam, with: .linearGradient(
                                Gradient(colors: [LiquidGlass.iceSoft.opacity(beamAlpha), Color.clear]),
                                startPoint: CGPoint(x: cx + leanShift, y: headlightY),
                                endPoint: CGPoint(x: cx + leanShift, y: horizonY)
                            ))
                        }

                        if isBraking && !isSleeping {
                            let bloom = CGRect(x: cx + leanShift - 64, y: size.height * 0.71, width: 128, height: 32)
                            ctx.fill(Path(ellipseIn: bloom), with: .radialGradient(
                                Gradient(colors: [LiquidGlass.crimson.opacity(0.75), Color.clear]),
                                center: CGPoint(x: cx + leanShift, y: size.height * 0.76), startRadius: 6, endRadius: 64
                            ))
                        }
                    }

                    if !isMoving && !isSleeping {
                        Ellipse()
                            .fill(
                                RadialGradient(
                                    stops: [
                                        .init(color: .clear, location: 0.0),
                                        .init(color: .clear, location: 0.48),
                                        .init(color: modeTint.opacity(0.13 + 0.05 * breathe), location: 0.72),
                                        .init(color: .clear, location: 1.0)
                                    ],
                                    center: .center,
                                    startRadius: 10,
                                    endRadius: 128
                                )
                            )
                            .frame(width: min(w * 0.76, 232), height: min(h * 0.70, 310))
                    }

                    Image("MonjaroCar")
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: min(h * 0.76, 330))
                        .colorMultiply(paintTintColor)
                        .blendMode(.lighten)
                        .opacity(isSleeping ? 0.45 : 1.0)
                        .scaleEffect(isMoving ? 0.94 : (doorsOpen ? 1.06 : 1.0))
                        .rotationEffect(.degrees(leanAngle))
                        .offset(x: leanShift, y: isMoving ? 4 : -2)
                        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: isMoving)
                        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: doorsOpen)
                }
                .frame(width: w, height: h)
            }
        }
    }

    private var paintTintColor: Color {
        switch paintName {
        case "white": return Color(red: 1.0, green: 1.0, blue: 1.0)
        case "grey": return Color(red: 0.72, green: 0.75, blue: 0.80)
        case "black": return Color(red: 0.48, green: 0.50, blue: 0.56)
        case "emerald": return Color(red: 0.52, green: 0.86, blue: 0.76)
        case "blue": return Color(red: 0.58, green: 0.76, blue: 1.0)
        default: return Color.white
        }
    }
}
