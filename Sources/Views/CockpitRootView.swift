import SwiftUI

enum TeslaOverlay: Equatable {
    case none
    case controls
    case theater
    case camera
    case apps
    case radar
}

/// Monjaro Ultra v2.0 — Full Tesla V12 OS Cockpit Shell for 12.9" iPad Pro M2.
/// Left 33%: Persistent Driving Visualization, Speed, PRND, Animated Road & Swipeable Media Card.
/// Right 67%: Edge-to-Edge Live Map with frosted floating overlays for Theater, Camera, Apps & Controls.
/// Bottom Bar: Persistent Tesla V12 Dock (Car Controls, App Icons, Brightness & Night Dimmer).
struct CockpitRootView: View {
    @EnvironmentObject var obd: OBD2Manager
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var media: MediaController
    @EnvironmentObject var radar: TrafficCameraManager

    @State private var activeOverlay: TeslaOverlay = .none
    @AppStorage("monjaroSplitRatio") private var splitRatio: Double = 0.33
    @State private var isDraggingSplit: Bool = false
    @State private var nightDimmer: Bool = false
    @State private var focusedRadarCamera: TrafficCameraItem? = nil
    @State private var screenBrightness: Double = Double(UIScreen.main.brightness)

    var body: some View {
        ZStack {
            LiquidGlass.canvas.ignoresSafeArea()

            GeometryReader { outerGeo in
                let isSplitCluster = outerGeo.size.width < 680

                VStack(spacing: 0) {
                    if isSplitCluster {
                        // MARK: - iPadOS Split View Cluster Mode (33% Left Cockpit next to Real Native Waze / 2GIS!)
                        ZStack(alignment: .top) {
                            TeslaDrivingPaneView(
                                onOpenControls: { toggleOverlay(.controls) },
                                onOpenCamera: { toggleOverlay(.camera) },
                                onToggleNightDimmer: {
                                    withAnimation(.easeInOut(duration: 0.25)) { nightDimmer.toggle() }
                                },
                                nightDimmer: nightDimmer
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                            if let alertCam = radar.activeAlertCamera {
                                HStack(spacing: 8) {
                                    Image(systemName: alertCam.type.sfSymbol)
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(alertCam.type.tintColor)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(alertCam.type.arabicTitle)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(LiquidGlass.textPrimary)
                                        Text("\(radar.activeAlertRelativeDir) • \(radar.formattedDistance(radar.activeAlertDistance))")
                                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                                            .foregroundColor(LiquidGlass.crimson)
                                    }
                                    Spacer()
                                    if let limit = alertCam.speedLimit {
                                        Text("\(limit)")
                                            .font(.system(size: 12, weight: .black, design: .rounded))
                                            .foregroundColor(.black)
                                            .frame(width: 28, height: 28)
                                            .background(Color.white)
                                            .clipShape(Circle())
                                            .overlay(Circle().strokeBorder(LiquidGlass.crimson, lineWidth: 2.5))
                                    }
                                }
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(.ultraThinMaterial)
                                .background(LiquidGlass.surface.opacity(0.92))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(LiquidGlass.crimson.opacity(0.75), lineWidth: 1.5))
                                .padding(.horizontal, 12).padding(.top, 8)
                            }

                            if activeOverlay != .none {
                                Color.black.opacity(0.45)
                                    .onTapGesture {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { activeOverlay = .none }
                                    }
                                overlayContent
                                    .padding(10)
                                    .transition(.asymmetric(insertion: .scale(scale: 0.94, anchor: .bottom).combined(with: .opacity), removal: .scale(scale: 0.96, anchor: .bottom).combined(with: .opacity)))
                            }
                        }

                        compactSplitDock
                    } else {
                        // MARK: - Full-Screen Tesla V12 Split Workspace (33% Driving Pane | 67% Map & Overlays)
                        let leftWidth = max(290, min(outerGeo.size.width * splitRatio, outerGeo.size.width * 0.48))

                        HStack(spacing: 0) {
                            TeslaDrivingPaneView(
                                onOpenControls: { toggleOverlay(.controls) },
                                onOpenCamera: { toggleOverlay(.camera) },
                                onToggleNightDimmer: {
                                    withAnimation(.easeInOut(duration: 0.25)) { nightDimmer.toggle() }
                                },
                                nightDimmer: nightDimmer
                            )
                            .frame(width: leftWidth)

                            // Tesla V12 Draggable Split Divider (Drag to resize, Double-Tap to reset 33%)
                            ZStack {
                                Rectangle()
                                    .fill(isDraggingSplit ? LiquidGlass.iceBlue.opacity(0.65) : Color.white.opacity(0.10))
                                    .frame(width: isDraggingSplit ? 2 : 1)
                                Capsule()
                                    .fill(isDraggingSplit ? LiquidGlass.iceBlue : Color.white.opacity(0.32))
                                    .frame(width: 5, height: 54)
                                    .shadow(color: .black.opacity(0.5), radius: 4)
                            }
                            .frame(width: 18)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                                    .onChanged { val in
                                        isDraggingSplit = true
                                        let ratio = val.location.x / max(outerGeo.size.width, 1)
                                        splitRatio = max(0.25, min(0.48, ratio))
                                    }
                                    .onEnded { _ in isDraggingSplit = false }
                            )
                            .onTapGesture(count: 2) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { splitRatio = 0.33 }
                            }

                            // Right 67%: Persistent Map + Animated Floating Overlays
                            ZStack {
                                TeslaMapCanvasView(focusedCamera: $focusedRadarCamera, onOpenRadar: { toggleOverlay(.radar) })

                                if activeOverlay != .none {
                                    Color.black.opacity(0.35)
                                        .onTapGesture {
                                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                                activeOverlay = .none
                                            }
                                        }

                                    overlayContent
                                        .padding(18)
                                        .transition(.asymmetric(insertion: .scale(scale: 0.94, anchor: .bottom).combined(with: .opacity), removal: .scale(scale: 0.96, anchor: .bottom).combined(with: .opacity)))
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }

                        // MARK: - Bottom Persistent Tesla V12 Dock
                        teslaBottomDock
                    }
                }
            }

            if nightDimmer {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var overlayContent: some View {
        switch activeOverlay {
        case .controls:
            TeslaControlCenterView(nightDimmer: $nightDimmer) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { activeOverlay = .none }
            }
        case .theater:
            TeslaTheaterView {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { activeOverlay = .none }
            }
        case .camera:
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "video.fill").foregroundColor(LiquidGlass.iceBlue)
                    Text("كاميرا السيارة (USB-C / داش كام)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Spacer()
                    Button {
                        withAnimation { activeOverlay = .none }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(LiquidGlass.textPrimary)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.10))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(LiquidGlass.surface.opacity(0.95))

                CarCameraView()
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1))
        case .apps:
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "square.grid.2x2.fill").foregroundColor(LiquidGlass.iceBlue)
                    Text("تطبيقات المونجارو")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)
                    Spacer()
                    Button {
                        withAnimation { activeOverlay = .none }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(LiquidGlass.textPrimary)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.10))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(LiquidGlass.surface.opacity(0.95))

                AppsHubView(onConnectObd: { activeOverlay = .controls })
                    .padding(14)
                    .background(LiquidGlass.canvas.opacity(0.96))
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1))
        case .radar:
            TeslaTrafficRadarView(
                onFocusCamera: { cam in
                    focusedRadarCamera = cam
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { activeOverlay = .none }
                },
                onClose: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { activeOverlay = .none }
                }
            )
        case .none:
            EmptyView()
        }
    }

    private var teslaBottomDock: some View {
        HStack(spacing: 0) {
            // Far Left: Tesla Car Controls Button
            Button {
                toggleOverlay(.controls)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "car.fill")
                        .font(.system(size: 22, weight: .semibold))
                    Text("السيارة")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(activeOverlay == .controls ? LiquidGlass.iceBlue : LiquidGlass.textPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(activeOverlay == .controls ? LiquidGlass.iceBlue.opacity(0.20) : Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            Spacer()

            // Center: Tesla App Dock Icons
            HStack(spacing: 16) {
                dockIcon(icon: "map.fill", label: "الخرائط", active: activeOverlay == .none) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { activeOverlay = .none }
                }
                dockIcon(icon: "dot.radiowaves.left.and.right", label: "الرادار", active: activeOverlay == .radar) {
                    toggleOverlay(.radar)
                }
                dockIcon(icon: "play.tv.fill", label: "السينما", active: activeOverlay == .theater) {
                    toggleOverlay(.theater)
                }
                dockIcon(icon: "video.fill", label: "الكاميرا", active: activeOverlay == .camera) {
                    toggleOverlay(.camera)
                }
                dockIcon(icon: "waveform.path.ecg", label: "OBD-II", active: activeOverlay == .controls) {
                    toggleOverlay(.controls)
                }
                dockIcon(icon: "square.grid.2x2.fill", label: "التطبيقات", active: activeOverlay == .apps) {
                    toggleOverlay(.apps)
                }
            }

            Spacer()

            // Far Right: Quick Brightness & Night Dimmer (Tesla Style)
            HStack(spacing: 10) {
                Button {
                    screenBrightness = max(0.10, screenBrightness - 0.15)
                    UIScreen.main.brightness = CGFloat(screenBrightness)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(LiquidGlass.textMuted)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)

                Image(systemName: "sun.max.fill")
                    .font(.system(size: 16))
                    .foregroundColor(LiquidGlass.textPrimary)

                Button {
                    screenBrightness = min(1.0, screenBrightness + 0.15)
                    UIScreen.main.brightness = CGFloat(screenBrightness)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(LiquidGlass.textMuted)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)

                Divider().frame(height: 20).background(Color.white.opacity(0.16))

                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { nightDimmer.toggle() }
                } label: {
                    Image(systemName: nightDimmer ? "moon.fill" : "moon")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(nightDimmer ? LiquidGlass.iceBlue : LiquidGlass.textMuted)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.05))
            .clipShape(Capsule())
        }
        .padding(.horizontal, 20)
        .frame(height: 68)
        .background(Color(red: 0.025, green: 0.033, blue: 0.048))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
        }
    }

    private var compactSplitDock: some View {
        HStack(spacing: 8) {
            compactDockButton(icon: "car.fill", label: "السيارة", active: activeOverlay == .controls) { toggleOverlay(.controls) }
            compactDockButton(icon: "dot.radiowaves.left.and.right", label: "الرادار", active: activeOverlay == .radar) { toggleOverlay(.radar) }
            compactDockButton(icon: "video.fill", label: "كاميرا", active: activeOverlay == .camera) { toggleOverlay(.camera) }
            compactDockButton(icon: nightDimmer ? "moon.fill" : "moon", label: "ليلي", active: nightDimmer) {
                withAnimation(.easeInOut(duration: 0.25)) { nightDimmer.toggle() }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 60)
        .background(Color(red: 0.025, green: 0.033, blue: 0.048))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
        }
    }

    private func compactDockButton(icon: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(label).font(.system(size: 10, weight: .semibold))
            }
            .foregroundColor(active ? LiquidGlass.iceBlue : LiquidGlass.textMuted)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(active ? LiquidGlass.iceBlue.opacity(0.16) : Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }.buttonStyle(.plain)
    }

    private func dockIcon(icon: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                Text(label)
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundColor(active ? LiquidGlass.iceBlue : LiquidGlass.textMuted)
            .frame(width: 68, height: 50)
            .background(active ? LiquidGlass.iceBlue.opacity(0.16) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func toggleOverlay(_ target: TeslaOverlay) {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            activeOverlay = (activeOverlay == target) ? .none : target
        }
    }
}
