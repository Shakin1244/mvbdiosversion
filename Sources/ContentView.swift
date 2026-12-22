import SwiftUI

struct ContentView: View {
    @StateObject private var store = WebViewStore()

    var body: some View {
        ZStack {
            Color(AppConfig.background).ignoresSafeArea()

            // The real website, edge to edge.
            WebView(store: store)
                .ignoresSafeArea()

            // Thin native progress line for later page loads.
            if store.isLoading && store.firstLoadDone && store.error == nil {
                VStack {
                    ProgressLine(progress: store.progress)
                    Spacer()
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .transition(.opacity)
            }

            // Offline / error screen.
            if let error = store.error {
                ErrorView(error: error) { store.retry() }
                    .transition(.opacity)
            }

            // Splash + loading screen, only until the first page is ready.
            if !store.firstLoadDone {
                SplashView(progress: store.progress)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: store.firstLoadDone)
        .animation(.easeInOut(duration: 0.25), value: store.error)
        .onAppear { store.startIfNeeded() }
    }
}

struct ProgressLine: View {
    let progress: Double
    var body: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(Color(AppConfig.accent))
                .frame(width: geo.size.width * CGFloat(max(0.05, progress)), height: 2)
                .animation(.easeOut(duration: 0.2), value: progress)
        }
        .frame(height: 2)
    }
}

/// Native splash that matches the launch screen, then shows a progress bar while the site loads.
struct SplashView: View {
    let progress: Double

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 15 / 255, green: 27 / 255, blue: 54 / 255),
                                    Color(AppConfig.background)],
                           startPoint: .top, endPoint: .center)
                .background(Color(AppConfig.background))
                .ignoresSafeArea()

            VStack(spacing: 18) {
                (Text("MV").foregroundColor(.white) + Text("BD").foregroundColor(Color(AppConfig.accent)))
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .kerning(4)
                Text("MINI APP")
                    .font(.system(size: 13, weight: .medium))
                    .kerning(3)
                    .foregroundColor(.white.opacity(0.55))

                ProgressView(value: min(max(progress, 0.05), 1))
                    .progressViewStyle(.linear)
                    .tint(Color(AppConfig.accent))
                    .frame(width: 190)
                    .padding(.top, 22)
            }
        }
    }
}

/// Offline / error screen with a Retry button instead of Safari's error page.
struct ErrorView: View {
    let error: LoadError
    let retry: () -> Void

    private var isOffline: Bool { error == .offline }

    var body: some View {
        ZStack {
            Color(AppConfig.background).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: isOffline ? "wifi.slash" : "exclamationmark.triangle")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundColor(Color(AppConfig.accent))
                    .frame(width: 84, height: 84)
                    .background(Circle().fill(Color(AppConfig.accent).opacity(0.12)))

                Text(isOffline ? "No Internet Connection" : "Something went wrong")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)

                Text(isOffline
                     ? "Check your connection and try again."
                     : "The page could not be loaded. Please try again.")
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)

                Button(action: retry) {
                    Text("Retry")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color(red: 3 / 255, green: 21 / 255, blue: 10 / 255))
                        .padding(.horizontal, 44)
                        .padding(.vertical, 13)
                        .background(Capsule().fill(Color(AppConfig.accent)))
                }
                .padding(.top, 10)
            }
            .padding(24)
        }
    }
}
