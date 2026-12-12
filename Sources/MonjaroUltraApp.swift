import SwiftUI

@main
struct MonjaroUltraApp: App {
    @StateObject private var obd = OBD2Manager()
    @StateObject private var location = LocationManager()
    @StateObject private var media = MediaController()
    @StateObject private var radar = TrafficCameraManager()

    var body: some Scene {
        WindowGroup {
            CockpitRootView()
                .environmentObject(obd)
                .environmentObject(location)
                .environmentObject(media)
                .environmentObject(radar)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true
                    location.requestAndStart()
                }
                .onOpenURL { url in
                    // Supports Apple Shortcuts Zero-Touch automation: monjaroultra://connect
                    if url.host == "connect" {
                        obd.startScan()
                    }
                }
        }
    }
}
