import SwiftUI
import WebKit

/// Full-Screen Tesla Theater Mode: watch YouTube, Netflix, Shahid, Disney+, Twitch, or browse
/// right inside Monjaro Ultra on the 12.9" iPad screen.
struct TeslaTheaterView: View {
    struct StreamingService: Identifiable {
        let id: String
        let name: String
        let subtitle: String
        let icon: String
        let accent: Color
        let urlString: String
    }

    private let services: [StreamingService] = [
        StreamingService(id: "yt", name: "YouTube", subtitle: "فيديوهات وبث مباشر", icon: "play.rectangle.fill", accent: .red, urlString: "https://m.youtube.com"),
        StreamingService(id: "nf", name: "Netflix", subtitle: "أفلام ومسلسلات", icon: "film.fill", accent: Color(red: 0.90, green: 0.09, blue: 0.14), urlString: "https://www.netflix.com"),
        StreamingService(id: "sh", name: "Shahid", subtitle: "شاهد VIP", icon: "sparkles.tv.fill", accent: Color(red: 0.16, green: 0.78, blue: 0.48), urlString: "https://shahid.mbc.net"),
        StreamingService(id: "dp", name: "Disney+", subtitle: "ديزني بلس", icon: "star.circle.fill", accent: LiquidGlass.iceBlue, urlString: "https://www.disneyplus.com"),
        StreamingService(id: "tw", name: "Twitch", subtitle: "بث الألعاب", icon: "gamecontroller.fill", accent: .purple, urlString: "https://m.twitch.tv"),
        StreamingService(id: "gg", name: "Browser", subtitle: "متصفح ويب مفتوح", icon: "safari.fill", accent: LiquidGlass.iceSoft, urlString: "https://www.google.com"),
    ]

    let onClose: () -> Void

    @State private var activeService: StreamingService? = nil
    @StateObject private var webController = TheaterWebController()

    var body: some View {
        VStack(spacing: 0) {
            // Theater Top Control Bar
            HStack(spacing: 12) {
                if let svc = activeService {
                    Button {
                        activeService = nil
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.grid.2x2.fill")
                            Text("السينما")
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(LiquidGlass.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Text(svc.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(LiquidGlass.textPrimary)

                    HStack(spacing: 8) {
                        Button { webController.goBack() } label: {
                            Image(systemName: "chevron.backward")
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.07))
                                .clipShape(Circle())
                        }
                        Button { webController.reload() } label: {
                            Image(systemName: "arrow.clockwise")
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.07))
                                .clipShape(Circle())
                        }
                    }
                    .foregroundColor(LiquidGlass.textPrimary)
                    .buttonStyle(.plain)
                } else {
                    Image(systemName: "play.tv.fill")
                        .foregroundColor(LiquidGlass.iceBlue)
                    Text("MONJARO THEATER — وضع السينما")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(LiquidGlass.textPrimary)
                }

                Spacer()

                Button(action: onClose) {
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

            Divider().background(Color.white.opacity(0.10))

            if let svc = activeService, let url = URL(string: svc.urlString) {
                TheaterWebView(url: url, controller: webController)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Theater Launcher Grid (Tesla V12 Style)
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 18) {
                        ForEach(services) { svc in
                            Button {
                                activeService = svc
                            } label: {
                                VStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .fill(svc.accent.opacity(0.18))
                                            .frame(width: 68, height: 68)
                                        Image(systemName: svc.icon)
                                            .font(.system(size: 30, weight: .semibold))
                                            .foregroundColor(svc.accent)
                                    }
                                    VStack(spacing: 3) {
                                        Text(svc.name)
                                            .font(.system(size: 17, weight: .bold))
                                            .foregroundColor(LiquidGlass.textPrimary)
                                        Text(svc.subtitle)
                                            .font(.system(size: 12))
                                            .foregroundColor(LiquidGlass.textMuted)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 165)
                                .glassCard(cornerRadius: 24, padding: 16)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(24)
                }
                .background(LiquidGlass.canvas)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(LiquidGlass.hairlineGradient, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.6), radius: 24, y: 12)
    }
}

final class TheaterWebController: ObservableObject {
    weak var webView: WKWebView?
    func goBack() { webView?.goBack() }
    func reload() { webView?.reload() }
}

struct TheaterWebView: UIViewRepresentable {
    let url: URL
    let controller: TheaterWebController

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.allowsPictureInPictureMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        controller.webView = web
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
