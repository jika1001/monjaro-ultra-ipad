import SwiftUI

/// Tesla V12 Car Controls Overlay (opened from the Car icon on the left of the bottom dock).
struct TeslaControlCenterView: View {
    enum ControlSection: String, CaseIterable, Identifiable {
        case obd = "بيانات السيارة (OBD-II)"
        case display = "الشاشة والإضاءة"
        case about = "جيلي مونجارو 2026"
        var id: String { rawValue }

        var icon: String {
            switch self {
            case .obd: return "waveform.path.ecg"
            case .display: return "sun.max.fill"
            case .about: return "car.fill"
            }
        }
    }

    @EnvironmentObject var obd: OBD2Manager
    @EnvironmentObject var radar: TrafficCameraManager
    @Binding var nightDimmer: Bool
    let onClose: () -> Void

    @State private var section: ControlSection = .obd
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
                        Text("Monjaro Ultra OS v2.1 — Tesla V12 × Liquid Glass Edition")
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
