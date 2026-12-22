import SwiftUI

/// Central place for everything you may want to tweak.
enum AppConfig {
    /// The real MVBD Mini App website. Nothing is redesigned: the app only wraps this URL.
    static let startURL = URL(string: "https://mvbds.xyz/")!

    /// Pages on these hosts (and their subdomains) stay inside the app.
    /// Everything else (Telegram, WhatsApp, GDrive, Mega, ads...) opens outside the app.
    /// If your login or player needs another domain INSIDE the app, add it here.
    static let internalHosts = ["mvbds.xyz"]

    /// Safe-area / status-bar / splash background. Change to match the site's real dark colour.
    static let background = UIColor(red: 5 / 255, green: 7 / 255, blue: 13 / 255, alpha: 1)

    /// MVBD green accent (loading spinner, Retry button, pull-to-refresh).
    static let accent = UIColor(red: 34 / 255, green: 197 / 255, blue: 94 / 255, alpha: 1)

    static func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return internalHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

@main
struct MVBDApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark) // light status-bar icons on the dark theme
        }
    }
}
