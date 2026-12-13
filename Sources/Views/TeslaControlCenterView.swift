import SwiftUI

/// Tesla V12 Car Controls Overlay (opened from the Car icon on the left of the bottom dock).
private struct MonjaroPaintOption: Identifiable {
    let id: String
    let name: String
    let color: Color
}

struct TeslaControlCenterView: View {
    enum ControlSection: String, CaseIterable, Identifiable {
        case obd = "بيانات السيارة (OBD-II)"
        case trip = "الرحلة والأداء"
        case display = "الشاشة والإضاءة"
        case about = "جيلي مونجارو 2026"
        var id: String { rawValue }

        var icon: String {
            switch self {
            case .obd: return "waveform.path.ecg"
            case .trip: return "gauge.with.dots.needle.67percent"
            case .display: return "sun.max.fill"
            case .about: return "car.fill"
            }
        }
    }

    @EnvironmentObject var obd: OBD2Manager
    @EnvironmentObject var radar: TrafficCameraManager
    @EnvironmentObject var cockpit: CockpitIntelligenceManager
    @EnvironmentObject var location: LocationManager
    @Binding var nightDimmer: Bool
    let onClose: () -> Void

    @State private var section: ControlSection = .obd
    @AppStorage("monjaroPaint") private var paintName: String = "silver"
    @State private var brightness: Double = Double(UIScreen.main.brightness)

    var body: some View {
        HStack(spacing: 0) {
            // Left Tesla Settings Sidebar
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("مركز التحكم")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.top, 18)
                .padding(.bottom, 10)

                ForEach(ControlSection.allCases) { sec in
                    let active = section == sec
                    Button {
                        section = sec
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: sec.icon)
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 22)
                            Text(sec.rawValue)
                                .font(.system(size: 14, weight: active ? .bold : .medium))
                            Spacer()
                        }
                        .foregroundColor(active ? LiquidGlass.textPrimary : LiquidGlass.textMuted)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(active ? LiquidGlass.iceBlue.opacity(0.22) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button(action: onClose) {
                    HStack {
                        Spacer()
                        Text("إغلاق")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(LiquidGlass.textPrimary)
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.bottom, 14)
            }
            .padding(.horizontal, 12)
            .frame(width: 195)
            .background(LiquidGlass.surface.opacity(0.95))

            Divider().background(Color.white.opacity(0.10))

            // Right Content Panel
            Group {
                switch section {
                case .obd:
                    TelemetryView()
                        .padding(16)
                case .trip:
                    tripPerformancePanel
                case .display:
                    displaySettingsPanel
                case .about:
                    aboutMonjaroPanel
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LiquidGlass.canvas.opacity(0.96))
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.6), radius: 24, y: 12)
    }

    private var tripPerformancePanel: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("الرحلة والأداء (G-Force & 0–100)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Spacer()
                    Button("تصفير الرحلة") { cockpit.resetTrip() }
                        .font(.system(size: 12, weight: .bold)).foregroundColor(LiquidGlass.iceBlue)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(LiquidGlass.iceBlue.opacity(0.16)).clipShape(Capsule()).buttonStyle(.plain)
                }

                HStack(spacing: 14) {
                    // Live G-Force Ball Meter
                    VStack(spacing: 8) {
                        Text("مقياس الجاذبية الحي")
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(LiquidGlass.textMuted)
                        ZStack {
                            Circle().stroke(Color.white.opacity(0.14), lineWidth: 1.5).frame(width: 118, height: 118)
                            Circle().stroke(Color.white.opacity(0.08), lineWidth: 1).frame(width: 66, height: 66)
                            Rectangle().fill(Color.white.opacity(0.10)).frame(width: 118, height: 1)
                            Rectangle().fill(Color.white.opacity(0.10)).frame(width: 1, height: 118)
                            Circle().fill(cockpit.isBraking ? LiquidGlass.crimson : LiquidGlass.iceBlue)
                                .frame(width: 16, height: 16)
                                .shadow(color: (cockpit.isBraking ? LiquidGlass.crimson : LiquidGlass.iceBlue).opacity(0.8), radius: 8)
                                .offset(x: max(-48, min(48, cockpit.lateralG * 50)), y: max(-48, min(48, -cockpit.longitudinalG * 50)))
                                .animation(.easeOut(duration: 0.08), value: cockpit.lateralG)
                        }
                        Text(String(format: "Peak %.2f G", cockpit.peakG))
                            .font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(LiquidGlass.iceBlue)
                    }
                    .frame(width: 160)
                    .glassCard(cornerRadius: 20, padding: 14)

                    // 0-100 km/h Drag Timer
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("مؤقت تسارع 0–100 كم/س")
                                .font(.system(size: 14, weight: .bold)).foregroundColor(LiquidGlass.textPrimary)
                            Spacer()
                            if let best = cockpit.bestZeroToHundredSec {
                                Text(String(format: "الأفضل %.2fs", best))
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundColor(LiquidGlass.emerald)
                            }
                        }
                        Text(String(format: "%.2f s", cockpit.dragElapsedSec))
                            .font(.system(size: 38, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundColor(cockpit.isDragArmed ? LiquidGlass.amber : LiquidGlass.textPrimary)
                        Text(cockpit.dragState)
                            .font(.system(size: 12)).foregroundColor(LiquidGlass.textMuted)
                        Button {
                            cockpit.armDragTimer(currentSpeed: max(obd.speedKmh, location.gpsSpeedKmh))
                        } label: {
                            Text(cockpit.isDragArmed ? "إعادة التفعيل" : "تفعيل 0–100 الآن")
                                .font(.system(size: 13, weight: .bold)).foregroundColor(.black)
                                .padding(.horizontal, 16).padding(.vertical, 9)
                                .background(LiquidGlass.iceBlue).clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(cornerRadius: 20, padding: 16)
                }

                // Trip Stats Row
                HStack(spacing: 12) {
                    tripStatBox(title: "مسافة الرحلة", value: String(format: "%.1f كم", cockpit.tripDistanceKm))
                    tripStatBox(title: "أقصى سرعة", value: "\(cockpit.maxSpeedKmh) كم/س")
                    tripStatBox(title: "متوسط السرعة", value: "\(cockpit.avgSpeedKmh) كم/س")
                    tripStatBox(title: "حرارة الجو", value: cockpit.tempC.map { "\($0)°C" } ?? "--")
                }

                if !cockpit.prayerTimings.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("مواقيت الصلاة اليوم (الإمارات)", systemImage: "moon.stars.fill")
                                .font(.system(size: 14, weight: .bold)).foregroundColor(LiquidGlass.textPrimary)
                            Spacer()
                            if !cockpit.nextPrayerSummary.isEmpty {
                                Text("القادمة: \(cockpit.nextPrayerSummary)")
                                    .font(.system(size: 12, weight: .bold)).foregroundColor(LiquidGlass.iceBlue)
                            }
                        }
                        HStack(spacing: 8) {
                            ForEach(cockpit.prayerTimings) { item in
                                VStack(spacing: 4) {
                                    Text(item.name).font(.system(size: 11, weight: .semibold)).foregroundColor(LiquidGlass.textMuted)
                                    Text(item.time).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundColor(LiquidGlass.textPrimary)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                                .background(Color.white.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                    .glassCard(cornerRadius: 20, padding: 16)
                }

                // Smart Parking + Home & Work Setup
                VStack(alignment: .leading, spacing: 12) {
                    Text("الركنة الذكية والوجهات السريعة")
                        .font(.system(size: 15, weight: .bold)).foregroundColor(LiquidGlass.textPrimary)
                    HStack(spacing: 10) {
                        Button { cockpit.saveParkingSpot(at: location.coordinate) } label: {
                            Label(cockpit.parkedSpot == nil ? "حفظ مكان الركنة" : "تحديث مكان الركنة", systemImage: "parkingsign.circle.fill")
                                .font(.system(size: 12, weight: .bold)).foregroundColor(.black)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(LiquidGlass.emerald).clipShape(Capsule())
                        }.buttonStyle(.plain)

                        if cockpit.parkedSpot != nil {
                            Button("مسح الركنة") { cockpit.clearParkingSpot() }
                                .font(.system(size: 12, weight: .bold)).foregroundColor(LiquidGlass.crimson)
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(LiquidGlass.crimson.opacity(0.16)).clipShape(Capsule()).buttonStyle(.plain)
                        }

                        Spacer()

                        Button { cockpit.saveHome(at: location.coordinate) } label: {
                            Label(cockpit.homePlace == nil ? "تعيين البيت هنا" : "تحديث البيت", systemImage: "house.fill")
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(LiquidGlass.textPrimary)
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(Color.white.opacity(0.09)).clipShape(Capsule())
                        }.buttonStyle(.plain)

                        Button { cockpit.saveWork(at: location.coordinate) } label: {
                            Label(cockpit.workPlace == nil ? "تعيين الشغل هنا" : "تحديث الشغل", systemImage: "briefcase.fill")
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(LiquidGlass.textPrimary)
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(Color.white.opacity(0.09)).clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                }
                .glassCard(cornerRadius: 20, padding: 16)
            }
            .padding(20)
        }
    }

    private func tripStatBox(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11)).foregroundColor(LiquidGlass.textMuted)
            Text(value).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundColor(LiquidGlass.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var displaySettingsPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("الشاشة والإضاءة")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(LiquidGlass.textPrimary)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "sun.max.fill")
                            .foregroundColor(LiquidGlass.iceBlue)
                        Text("سطوع شاشة الآيباد")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(LiquidGlass.textPrimary)
                        Spacer()
                        Text("\(Int(brightness * 100))%")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(LiquidGlass.iceBlue)
                    }
                    Slider(value: $brightness, in: 0.08...1.0)
                        .tint(LiquidGlass.iceBlue)
                        .onChange(of: brightness) { _, newVal in
                            UIScreen.main.brightness = CGFloat(newVal)
                        }
                }
                .glassCard(cornerRadius: 20, padding: 18)

                VStack(alignment: .leading, spacing: 12) {
                    Text("لون جيلي مونجارو 2026 في الشاشة")
                        .font(.system(size: 15, weight: .semibold)).foregroundColor(LiquidGlass.textPrimary)
                    HStack(spacing: 12) {
                        let paints: [MonjaroPaintOption] = [
                            MonjaroPaintOption(id: "silver", name: "فضي", color: Color(red: 0.78, green: 0.82, blue: 0.88)),
                            MonjaroPaintOption(id: "white", name: "أبيض", color: Color(red: 0.95, green: 0.96, blue: 0.98)),
                            MonjaroPaintOption(id: "grey", name: "رمادي", color: Color(red: 0.36, green: 0.39, blue: 0.44)),
                            MonjaroPaintOption(id: "black", name: "أسود", color: Color(red: 0.14, green: 0.15, blue: 0.18)),
                            MonjaroPaintOption(id: "emerald", name: "زمردي", color: Color(red: 0.12, green: 0.38, blue: 0.33)),
                            MonjaroPaintOption(id: "blue", name: "أزرق", color: Color(red: 0.14, green: 0.28, blue: 0.48))
                        ]
                        ForEach(paints) { p in
                            Button { paintName = p.id } label: {
                                VStack(spacing: 5) {
                                    ZStack {
                                        Circle().fill(p.color).frame(width: 38, height: 38)
                                            .overlay(Circle().strokeBorder(paintName == p.id ? LiquidGlass.iceBlue : Color.white.opacity(0.25), lineWidth: paintName == p.id ? 3 : 1))
                                        if paintName == p.id {
                                            Image(systemName: "checkmark").font(.system(size: 13, weight: .black)).foregroundColor(p.id == "white" ? .black : .white)
                                        }
                                    }
                                    Text(p.name).font(.system(size: 11, weight: .medium)).foregroundColor(LiquidGlass.textMuted)
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .glassCard(cornerRadius: 20, padding: 18)

                Toggle(isOn: $nightDimmer) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("تعتيم القيادة الليلية (Night Dimmer)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(LiquidGlass.textPrimary)
                        Text("يخفّض وهج الشاشة بالكامل على الطرق السريعة ليلاً")
                            .font(.system(size: 12))
                            .foregroundColor(LiquidGlass.textMuted)
                    }
                }
                .tint(LiquidGlass.iceBlue)
                .glassCard(cornerRadius: 20, padding: 18)
            }
            .padding(24)
        }
    }

    private var aboutMonjaroPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 16) {
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 38))
                        .foregroundColor(LiquidGlass.iceBlue)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Geely Monjaro 2026 GCC")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(LiquidGlass.textPrimary)
                        Text("Monjaro Ultra OS v2.7 — MapLibre 3D Tactical × Liquid Glass")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(LiquidGlass.iceBlue)
                    }
                }
                .glassCard(cornerRadius: 22, padding: 20)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("التحديث السحابي (Cloud OTA)")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(LiquidGlass.textPrimary)
                        Spacer()
                        Text("v\(radar.cloudVersion)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(LiquidGlass.emerald)
                    }
                    if let msg = radar.cloudAnnouncement {
                        Text(msg).font(.system(size: 12)).foregroundColor(LiquidGlass.textMuted)
                    }
                    Button {
                        Task { await radar.syncCloudConfig() }
                    } label: {
                        HStack {
                            Image(systemName: "icloud.and.arrow.down.fill")
                            Text(radar.isSyncingCloud ? "جاري المزامنة..." : "تحديث سحابي الآن")
                        }
                        .font(.system(size: 13, weight: .bold)).foregroundColor(.black)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(LiquidGlass.iceBlue).clipShape(Capsule())
                    }.buttonStyle(.plain)
                }
                .glassCard(cornerRadius: 20, padding: 18)

                VStack(alignment: .leading, spacing: 10) {
                    Text("التشغيل التلقائي عبر Apple Shortcuts")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Text("أنشئ Automation في تطبيق Shortcuts على الآيباد: عند الاتصال ببلوتوث السيارة → افتح الرابط:")
                        .font(.system(size: 13))
                        .foregroundColor(LiquidGlass.textMuted)
                    Text("monjaroultra://connect")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(LiquidGlass.iceBlue)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .glassCard(cornerRadius: 20, padding: 18)
            }
            .padding(24)
        }
    }
}
