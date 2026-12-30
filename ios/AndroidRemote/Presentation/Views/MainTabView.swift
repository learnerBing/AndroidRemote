import SwiftUI

/// App entry — Cast tab (Chromecast / Google TV); the LAN relay test tab is opt-in for debugging.
struct MainTabView: View {
    var body: some View {
        TabView {
            MirrorCastView()
                .tabItem { Label("Cast", systemImage: "tv") }

            #if DEBUG
            // Hidden unless the scheme passes the -showLANTest launch argument.
            if ProcessInfo.processInfo.arguments.contains("-showLANTest") {
                DirectTestView()
                    .tabItem { Label("LAN Test", systemImage: "wifi") }
            }
            #endif
        }
        .tint(AppTheme.primary)
    }
}

#Preview {
    MainTabView()
}
