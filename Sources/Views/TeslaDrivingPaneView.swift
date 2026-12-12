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
                TeslaRoadCanvas(speedKmh: liveSpeed, isBraking: isBraking, lateralG: cockpit.lateralG, doorsOpen: doorsOpen && liveSpeed == 0, isSleeping: carSleeping)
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

/// Animated 3D-Perspective Road & Sculpted Geely Monjaro 2026 (KX11) Top-Down SUV with Tesla Animations
struct TeslaRoadCanvas: View {
    let speedKmh: Int
    let isBraking: Bool
    let lateralG: Double
    let doorsOpen: Bool
    let isSleeping: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let isMoving = speedKmh > 0 && !isSleeping
            let velocity = isMoving ? Double(speedKmh) / 30.0 : 0.0
            let phase = (t * velocity).truncatingRemainder(dividingBy: 1.0)
            let breathe = 0.5 + 0.5 * sin(t * 2.2)

            Canvas { ctx, size in
                let w = size.width
                let h = size.height
                let cx = w / 2.0
                let horizonY = h * 0.12
                let bottomY = h * 0.92
                let topHalfW = w * 0.14
                let botHalfW = w * 0.46

                // 1) Perspective Road & Animated Lanes
                var roadPath = Path()
                roadPath.move(to: CGPoint(x: cx - topHalfW, y: horizonY))
                roadPath.addLine(to: CGPoint(x: cx + topHalfW, y: horizonY))
                roadPath.addLine(to: CGPoint(x: cx + botHalfW, y: bottomY))
                roadPath.addLine(to: CGPoint(x: cx - botHalfW, y: bottomY))
                roadPath.closeSubpath()
                ctx.fill(roadPath, with: .linearGradient(
                    Gradient(colors: [LiquidGlass.iceBlue.opacity(isSleeping ? 0.01 : 0.03), LiquidGlass.iceBlue.opacity(isMoving ? 0.10 : 0.04), Color.clear]),
                    startPoint: CGPoint(x: cx, y: horizonY), endPoint: CGPoint(x: cx, y: bottomY)
                ))

                let laneColor = isSleeping ? Color.white.opacity(0.08) : (isMoving ? LiquidGlass.iceBlue.opacity(0.65) : Color.white.opacity(0.22))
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
                        ctx.stroke(dash, with: .color(Color.white.opacity(0.25 * p0)), lineWidth: 1.5 + 2.2 * p0)
                    }
                }

                // 2) Exact Geely Monjaro 2026 Proportions (4770 x 1895 -> 2.48:1)
                let scale: CGFloat = isMoving ? 0.96 : 1.05
                let carW = min(w * 0.34, 114.0) * scale
                let carH = carW * 2.38
                let leanShift = isMoving ? max(-18.0, min(18.0, lateralG * 22.0)) : 0
                let carCenter = CGPoint(x: cx + leanShift, y: h * (isMoving ? 0.50 : 0.48))
                let carRect = CGRect(x: carCenter.x - carW / 2, y: carCenter.y - carH / 2, width: carW, height: carH)

                // Ambient Welcome Halo when Parked
                if !isMoving && !isSleeping {
                    let haloRect = carRect.insetBy(dx: -18, dy: -16)
                    ctx.fill(Path(ellipseIn: haloRect), with: .radialGradient(
                        Gradient(colors: [LiquidGlass.iceBlue.opacity(0.16 + 0.08 * breathe), Color.clear]),
                        center: carCenter, startRadius: carW * 0.3, endRadius: carH * 0.65
                    ))
                }

                // Energy Matrix LED Headlight Beams
                if !isSleeping {
                    let beamAlpha = isMoving ? 0.30 : (0.14 + 0.05 * breathe)
                    var beam = Path()
                    beam.move(to: CGPoint(x: carRect.minX + 10, y: carRect.minY + 12))
                    beam.addLine(to: CGPoint(x: carRect.minX - 34, y: horizonY + 8))
                    beam.addLine(to: CGPoint(x: carRect.maxX + 34, y: horizonY + 8))
                    beam.addLine(to: CGPoint(x: carRect.maxX - 10, y: carRect.minY + 12))
                    beam.closeSubpath()
                    ctx.fill(beam, with: .linearGradient(
                        Gradient(colors: [LiquidGlass.iceSoft.opacity(beamAlpha), Color.clear]),
                        startPoint: CGPoint(x: carCenter.x, y: carRect.minY), endPoint: CGPoint(x: carCenter.x, y: horizonY + 8)
                    ))
                }

                // Ground Drop Shadow
                ctx.fill(Path(roundedRect: carRect.insetBy(dx: -7, dy: -5).offsetBy(dx: 0, dy: 9), cornerRadius: carW * 0.34),
                         with: .color(Color.black.opacity(0.72)))

                // Animated Open Doors (Tesla Top-Down Swing Effect)
                if doorsOpen {
                    let doorLen = carH * 0.23
                    let doorOut = carW * 0.36
                    var leftDoor = Path()
                    leftDoor.move(to: CGPoint(x: carRect.minX + 2, y: carRect.minY + carH * 0.30))
                    leftDoor.addLine(to: CGPoint(x: carRect.minX - doorOut, y: carRect.minY + carH * 0.30 + doorLen * 0.85))
                    leftDoor.addLine(to: CGPoint(x: carRect.minX - doorOut + 7, y: carRect.minY + carH * 0.30 + doorLen))
                    leftDoor.addLine(to: CGPoint(x: carRect.minX + 6, y: carRect.minY + carH * 0.30 + 12))
                    leftDoor.closeSubpath()
                    ctx.fill(leftDoor, with: .color(Color(red: 0.62, green: 0.67, blue: 0.74)))
                    ctx.stroke(leftDoor, with: .color(LiquidGlass.iceBlue.opacity(0.8)), lineWidth: 1.2)

                    var rightDoor = Path()
                    rightDoor.move(to: CGPoint(x: carRect.maxX - 2, y: carRect.minY + carH * 0.30))
                    rightDoor.addLine(to: CGPoint(x: carRect.maxX + doorOut, y: carRect.minY + carH * 0.30 + doorLen * 0.85))
                    rightDoor.addLine(to: CGPoint(x: carRect.maxX + doorOut - 7, y: carRect.minY + carH * 0.30 + doorLen))
                    rightDoor.addLine(to: CGPoint(x: carRect.maxX - 6, y: carRect.minY + carH * 0.30 + 12))
                    rightDoor.closeSubpath()
                    ctx.fill(rightDoor, with: .color(Color(red: 0.62, green: 0.67, blue: 0.74)))
                    ctx.stroke(rightDoor, with: .color(LiquidGlass.iceBlue.opacity(0.8)), lineWidth: 1.2)
                }

                // Power-Folding Wing Mirrors (Fold in when sleeping!)
                let mirrorOut: CGFloat = isSleeping ? 4 : 13
                let mirrorY = carRect.minY + carH * 0.31
                let leftMirror = Path(roundedRect: CGRect(x: carRect.minX - mirrorOut + 2, y: mirrorY, width: mirrorOut, height: 8), cornerRadius: 3.5)
                let rightMirror = Path(roundedRect: CGRect(x: carRect.maxX - 2, y: mirrorY, width: mirrorOut, height: 8), cornerRadius: 3.5)
                ctx.fill(leftMirror, with: .color(Color(red: 0.68, green: 0.73, blue: 0.80)))
                ctx.fill(rightMirror, with: .color(Color(red: 0.68, green: 0.73, blue: 0.80)))

                // Sculpted Monjaro SUV Body Path (Tapered Hood + Flared Arches + Crisp Rear)
                var body = Path()
                let x0 = carRect.minX, x1 = carRect.maxX, y0 = carRect.minY, y1 = carRect.maxY
                body.move(to: CGPoint(x: x0 + carW * 0.16, y: y0 + 2))
                body.addQuadCurve(to: CGPoint(x: x1 - carW * 0.16, y: y0 + 2), control: CGPoint(x: carCenter.x, y: y0 - 4))
                body.addQuadCurve(to: CGPoint(x: x1 - 1, y: y0 + carH * 0.14), control: CGPoint(x: x1 + 2, y: y0 + carH * 0.04))
                // Right side flared haunches
                body.addCurve(to: CGPoint(x: x1 - 1, y: y1 - carH * 0.12),
                              control1: CGPoint(x: x1 + 4, y: y0 + carH * 0.38),
                              control2: CGPoint(x: x1 + 4, y: y1 - carH * 0.32))
                body.addQuadCurve(to: CGPoint(x: x1 - carW * 0.14, y: y1), control: CGPoint(x: x1, y: y1 - 2))
                body.addQuadCurve(to: CGPoint(x: x0 + carW * 0.14, y: y1), control: CGPoint(x: carCenter.x, y: y1 + 3))
                body.addQuadCurve(to: CGPoint(x: x0 + 1, y: y1 - carH * 0.12), control: CGPoint(x: x0, y: y1 - 2))
                // Left side flared haunches
                body.addCurve(to: CGPoint(x: x0 + 1, y: y0 + carH * 0.14),
                              control1: CGPoint(x: x0 - 4, y: y1 - carH * 0.32),
                              control2: CGPoint(x: x0 - 4, y: y0 + carH * 0.38))
                body.addQuadCurve(to: CGPoint(x: x0 + carW * 0.16, y: y0 + 2), control: CGPoint(x: x0 - 2, y: y0 + carH * 0.04))
                body.closeSubpath()

                let bodyBrightness: Double = isSleeping ? 0.55 : 1.0
                ctx.fill(body, with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.84 * bodyBrightness, green: 0.87 * bodyBrightness, blue: 0.92 * bodyBrightness),
                        Color(red: 0.56 * bodyBrightness, green: 0.61 * bodyBrightness, blue: 0.68 * bodyBrightness),
                        Color(red: 0.34 * bodyBrightness, green: 0.38 * bodyBrightness, blue: 0.45 * bodyBrightness),
                        Color(red: 0.60 * bodyBrightness, green: 0.65 * bodyBrightness, blue: 0.72 * bodyBrightness)
                    ]),
                    startPoint: CGPoint(x: x0, y: y0), endPoint: CGPoint(x: x1, y: y1)
                ))
                ctx.stroke(body, with: .color(Color.white.opacity(isSleeping ? 0.18 : 0.48)), lineWidth: 1.2)

                // Sculpted Hood Power Domes (Monjaro Signature Lines)
                var hoodL = Path()
                hoodL.move(to: CGPoint(x: x0 + carW * 0.24, y: y0 + carH * 0.07))
                hoodL.addLine(to: CGPoint(x: x0 + carW * 0.19, y: y0 + carH * 0.26))
                var hoodR = Path()
                hoodR.move(to: CGPoint(x: x1 - carW * 0.24, y: y0 + carH * 0.07))
                hoodR.addLine(to: CGPoint(x: x1 - carW * 0.19, y: y0 + carH * 0.26))
                ctx.stroke(hoodL, with: .color(Color.white.opacity(0.28)), lineWidth: 1.1)
                ctx.stroke(hoodR, with: .color(Color.white.opacity(0.28)), lineWidth: 1.1)

                // Swept Windshield + Full-Length Panoramic Glass Roof + Rear Glass
                let cabinRect = CGRect(x: x0 + carW * 0.14, y: y0 + carH * 0.27, width: carW * 0.72, height: carH * 0.58)
                let cabinPath = Path(roundedRect: cabinRect, cornerRadius: 15)
                ctx.fill(cabinPath, with: .linearGradient(
                    Gradient(colors: [Color(red: 0.09, green: 0.14, blue: 0.22), Color(red: 0.03, green: 0.05, blue: 0.09), Color(red: 0.06, green: 0.09, blue: 0.14)]),
                    startPoint: CGPoint(x: cabinRect.minX, y: cabinRect.minY), endPoint: CGPoint(x: cabinRect.maxX, y: cabinRect.maxY)
                ))
                ctx.stroke(cabinPath, with: .color(Color.white.opacity(0.22)), lineWidth: 1)

                // Silver Roof Rails (Monjaro SUV Signature)
                var railL = Path()
                railL.move(to: CGPoint(x: cabinRect.minX - 2, y: cabinRect.minY + 18))
                railL.addLine(to: CGPoint(x: cabinRect.minX - 2, y: cabinRect.maxY - 12))
                var railR = Path()
                railR.move(to: CGPoint(x: cabinRect.maxX + 2, y: cabinRect.minY + 18))
                railR.addLine(to: CGPoint(x: cabinRect.maxX + 2, y: cabinRect.maxY - 12))
                ctx.stroke(railL, with: .color(Color.white.opacity(0.55)), lineWidth: 2)
                ctx.stroke(railR, with: .color(Color.white.opacity(0.55)), lineWidth: 2)

                // Shark-Fin Antenna
                let fin = Path(roundedRect: CGRect(x: carCenter.x - 2.5, y: cabinRect.maxY - 22, width: 5, height: 12), cornerRadius: 2.5)
                ctx.fill(fin, with: .color(Color(red: 0.78, green: 0.82, blue: 0.88)))

                // Energy Matrix Triple-Bar Front DRLs
                if !isSleeping {
                    let drlL = CGRect(x: x0 + carW * 0.13, y: y0 + 4, width: carW * 0.25, height: 3.5)
                    let drlR = CGRect(x: x1 - carW * 0.38, y: y0 + 4, width: carW * 0.25, height: 3.5)
                    ctx.fill(Path(roundedRect: drlL, cornerRadius: 2), with: .color(.white))
                    ctx.fill(Path(roundedRect: drlR, cornerRadius: 2), with: .color(.white))
                }

                // Aurora Matrix Full-Width Rear Taillight Bar + Brake Bloom
                if !isSleeping {
                    let tailRect = CGRect(x: x0 + carW * 0.08, y: y1 - 6.5, width: carW * 0.84, height: 4.5)
                    if isBraking {
                        let bloomRect = CGRect(x: x0 - 6, y: y1 - 10, width: carW + 12, height: 22)
                        ctx.fill(Path(ellipseIn: bloomRect), with: .radialGradient(
                            Gradient(colors: [LiquidGlass.crimson.opacity(0.75), Color.clear]),
                            center: CGPoint(x: carCenter.x, y: y1), startRadius: 4, endRadius: carW * 0.65
                        ))
                    }
                    ctx.fill(Path(roundedRect: tailRect, cornerRadius: 2.2),
                             with: .color(isBraking ? LiquidGlass.crimson : LiquidGlass.crimson.opacity(0.55)))
                }
            }
        }
    }
}
