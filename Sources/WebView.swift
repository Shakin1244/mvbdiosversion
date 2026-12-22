import SwiftUI
import WebKit

/// Thin SwiftUI bridge. All behaviour lives in `WebViewStore`.
struct WebView: UIViewRepresentable {
    let store: WebViewStore

    func makeUIView(context: Context) -> WKWebView { store.webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
