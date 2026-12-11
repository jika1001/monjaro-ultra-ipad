import SwiftUI

struct TelemetryView: View {
    @EnvironmentObject var obd: OBD2Manager

    var body: some View {
        HStack(spacing: 16) {
            // Left: Live 6-Metric Car Telemetry Grid
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("بيانات السيارة الحية (OBD-II)")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(LiquidGlass.textPrimary)
                        Text(obd.lastRawLog)
                            .font(.system(size: 12))
                            .foregroundColor(LiquidGlass.textMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button(action: obd.toggleDemoMode) {
                        Text(obd.state == .demo ? "إيقاف Demo" : "وضع المحاكاة")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(LiquidGlass.iceBlue)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(LiquidGlass.iceBlue.opacity(0.15))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    gaugeTile(title: "السرعة", value: "\(obd.speedKmh)", unit: "km/h", icon: "speedometer")
                    gaugeTile(title: "دورات المحرك", value: "\(obd.rpm)", unit: "RPM", icon: "gauge.high")
                    gaugeTile(title: "حرارة المحرك", value: obd.coolantTempC > 0 ? "\(obd.coolantTempC)" : "--", unit: "°C", icon: "thermometer.medium")
                    gaugeTile(title: "مستوى الوقود", value: obd.fuelLevelPct > 0 ? "\(obd.fuelLevelPct)" : "--", unit: "%", icon: "fuelpump.fill")
                    gaugeTile(title: "حمل المحرك", value: "\(obd.engineLoadPct)", unit: "%", icon: "engine.combustion.fill")
                    gaugeTile(title: "جهد البطارية", value: obd.batteryVoltage > 0 ? String(format: "%.1f", obd.batteryVoltage) : "--", unit: "V", icon: "bolt.batteryblock.fill")
                }

                // Diagnostics Bar
                HStack {
                    Image(systemName: obd.dtcCodes.isEmpty ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(obd.dtcCodes.isEmpty ? LiquidGlass.emerald : LiquidGlass.amber)
                    Text(obd.dtcCodes.isEmpty ? "حالة السيارة سليمة — لا توجد أعطال مسجلة" : "أكواد الأعطال: \(obd.dtcCodes.joined(separator: ", "))")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Spacer()
                    Button("فحص الأعطال") { obd.scanFaultCodes() }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Capsule())
                }
                .padding(14)
                .background(Color.white.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .glassCard(cornerRadius: 28, padding: 20)

            // Right: CoreBluetooth OBD-II Scanner Panel
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("اتصال OBD-II BLE")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Spacer()
                    Text(obd.state.rawValue)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(obd.state == .connected ? LiquidGlass.emerald : LiquidGlass.iceBlue)
                }

                HStack(spacing: 10) {
                    Button {
                        if obd.state == .scanning { obd.stopScan() } else { obd.startScan() }
                    } label: {
                        Text(obd.state == .scanning ? "إيقاف البحث" : "بحث عن قطعة OBD")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(LiquidGlass.iceBlue)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    if obd.state == .connected {
                        Button("فصل") { obd.disconnect() }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(LiquidGlass.crimson)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(LiquidGlass.crimson.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .buttonStyle(.plain)
                    }
                }

                ScrollView {
                    VStack(spacing: 8) {
                        if obd.discoveredAdapters.isEmpty {
                            Text("وصّل قطعة OBD-II BLE (مثل OBDLink CX أو Veepeak BLE+) في منفذ السيارة واضغط «بحث».")
                                .font(.system(size: 12))
                                .foregroundColor(LiquidGlass.textMuted)
                                .padding(.top, 20)
                        }
                        ForEach(obd.discoveredAdapters) { adapter in
                            Button { obd.connect(to: adapter) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(adapter.name)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(LiquidGlass.textPrimary)
                                        Text("إشارة: \(adapter.rssi) dBm")
                                            .font(.system(size: 11))
                                            .foregroundColor(LiquidGlass.textMuted)
                                    }
                                    Spacer()
                                    Text("اتصال")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(LiquidGlass.iceBlue)
                                }
                                .padding(12)
                                .background(Color.white.opacity(0.05))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(width: 310)
            .glassCard(cornerRadius: 28, padding: 20)
        }
    }

    private func gaugeTile(title: String, value: String, unit: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon).foregroundColor(LiquidGlass.iceBlue)
                Spacer()
                Text(unit).font(.system(size: 11, weight: .semibold)).foregroundColor(LiquidGlass.textMuted)
            }
            Text(value)
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(LiquidGlass.textPrimary)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(LiquidGlass.textMuted)
        }
        .padding(16)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }
}
