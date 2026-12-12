import SwiftUI

struct TelemetryView: View {
    @EnvironmentObject var obd: OBD2Manager

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                // Header + Demo Toggle
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("بيانات السيارة الحية (OBD-II)")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(LiquidGlass.textPrimary)
                            .lineLimit(1)
                        Text(obd.lastRawLog)
                            .font(.system(size: 12))
                            .foregroundColor(LiquidGlass.textMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button(action: obd.toggleDemoMode) {
                        Text(obd.state == .demo ? "إيقاف المحاكاة" : "وضع المحاكاة")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(LiquidGlass.iceBlue)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(LiquidGlass.iceBlue.opacity(0.16))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                // 3-Column Spacious Live Telemetry Grid
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    gaugeTile(title: "السرعة", value: "\(obd.speedKmh)", unit: "km/h", icon: "speedometer")
                    gaugeTile(title: "دورات المحرك", value: "\(obd.rpm)", unit: "RPM", icon: "gauge.high")
                    gaugeTile(title: "حرارة المحرك", value: obd.coolantTempC > 0 ? "\(obd.coolantTempC)" : "--", unit: "°C", icon: "thermometer.medium")
                    gaugeTile(title: "مستوى الوقود", value: obd.fuelLevelPct > 0 ? "\(obd.fuelLevelPct)" : "--", unit: "%", icon: "fuelpump.fill")
                    gaugeTile(title: "حمل المحرك", value: "\(obd.engineLoadPct)", unit: "%", icon: "engine.combustion.fill")
                    gaugeTile(title: "جهد البطارية", value: obd.batteryVoltage > 0 ? String(format: "%.1f", obd.batteryVoltage) : "--", unit: "V", icon: "bolt.batteryblock.fill")
                    gaugeTile(title: "وقت تشغيل المحرك", value: obd.engineRunTimeSec > 0 ? obd.formattedEngineRunTime : "--:--", unit: "وقت", icon: "clock.arrow.circlepath")
                    gaugeTile(title: "ضغط التيربو", value: obd.boostKpa > 100 ? String(format: "%.2f", Double(obd.boostKpa - 100) / 100.0) : "0.00", unit: "BAR", icon: "wind")
                    gaugeTile(title: "حرارة هواء السحب", value: obd.intakeAirTempC > 0 ? "\(obd.intakeAirTempC)" : "--", unit: "°C", icon: "aqi.medium")
                    gaugeTile(title: "حرارة الزيت", value: obd.oilTempC > 0 ? "\(obd.oilTempC)" : "--", unit: "°C", icon: "drop.fill")
                    gaugeTile(title: "دعسة البنزين", value: "\(obd.throttlePct)", unit: "%", icon: "pedal.accelerator.fill")
                    gaugeTile(title: "منذ آخر فحص", value: obd.distSinceClearKm > 0 ? "\(obd.distSinceClearKm)" : "--", unit: "km", icon: "road.lanes")
                }

                // Diagnostics Bar
                HStack(spacing: 12) {
                    Image(systemName: obd.dtcCodes.isEmpty ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(obd.dtcCodes.isEmpty ? LiquidGlass.emerald : LiquidGlass.amber)
                    Text(obd.dtcCodes.isEmpty ? "حالة السيارة سليمة — لا توجد أعطال مسجلة" : "أكواد الأعطال: \(obd.dtcCodes.joined(separator: ", "))")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .lineLimit(2)
                    Spacer()
                    Button("فحص الأعطال") { obd.scanFaultCodes() }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.09))
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                }
                .padding(14)
                .background(Color.white.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))

                // CoreBluetooth OBD-II Scanner Section
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("اتصال OBD-II BLE")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(LiquidGlass.textPrimary)
                        Spacer()
                        Text(obd.state.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(obd.state == .connected ? LiquidGlass.emerald : LiquidGlass.iceBlue)
                    }

                    HStack(spacing: 10) {
                        Button {
                            if obd.state == .scanning { obd.stopScan() } else { obd.startScan() }
                        } label: {
                            Text(obd.state == .scanning ? "إيقاف البحث" : "بحث عن قطعة OBD-II")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Color.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(LiquidGlass.iceBlue)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        if obd.state == .connected {
                            Button("فصل") { obd.disconnect() }
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(LiquidGlass.crimson)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                                .background(LiquidGlass.crimson.opacity(0.16))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .buttonStyle(.plain)
                        }
                    }

                    if obd.discoveredAdapters.isEmpty {
                        Text("وصّل قطعة OBD-II BLE (مثل OBDLink CX أو Veepeak BLE+) في منفذ السيارة واضغط «بحث عن قطعة OBD-II».")
                            .font(.system(size: 12))
                            .foregroundColor(LiquidGlass.textMuted)
                            .padding(.vertical, 6)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(obd.discoveredAdapters) { adapter in
                                Button { obd.connect(to: adapter) } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(adapter.name)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(LiquidGlass.textPrimary)
                                                .lineLimit(1)
                                            Text("إشارة: \(adapter.rssi) dBm")
                                                .font(.system(size: 11))
                                                .foregroundColor(LiquidGlass.textMuted)
                                        }
                                        Spacer()
                                        Text("اتصال")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(LiquidGlass.iceBlue)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(LiquidGlass.iceBlue.opacity(0.15))
                                            .clipShape(Capsule())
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
                .glassCard(cornerRadius: 22, padding: 16)
            }
            .padding(.bottom, 12)
        }
    }

    private func gaugeTile(title: String, value: String, unit: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(LiquidGlass.iceBlue)
                Spacer()
                Text(unit)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(LiquidGlass.textMuted)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(LiquidGlass.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(LiquidGlass.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }
}
