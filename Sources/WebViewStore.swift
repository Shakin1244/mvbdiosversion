import SwiftUI
import WebKit
import Network
import UIKit

/// Why the error screen is showing.
enum LoadError: Equatable {
    case offline
    case failed(String)
}

/// Owns the single WKWebView and acts as its navigation / UI / download delegate.
/// The website itself is never modified (only a tiny script removes zoom and the long-press callout).
final class WebViewStore: NSObject, ObservableObject {

    // MARK: Published state (drives the SwiftUI overlays)
    @Published var progress: Double = 0
    @Published var isLoading = true
    @Published var firstLoadDone = false
    @Published var error: LoadError?

    // MARK: Internals
    let webView: WKWebView
    private let refreshControl = UIRefreshControl()
    private var progressObservation: NSKeyValueObservation?
    private var failedURL: URL?
    private var started = false
    private var downloadTargets: [ObjectIdentifier: URL] = [:]
    private let monitor = NWPathMonitor()

    // MARK: Init
    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()                 // persistent cookies, localStorage, sessions
        config.allowsInlineMediaPlayback = true              // inline video
        config.allowsPictureInPictureMediaPlayback = true
        config.preferences.isElementFullscreenEnabled = true // Fullscreen API for embedded players
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        // Present as mobile Safari so the site serves the same page it serves in Safari.
        config.applicationNameForUserAgent = "Version/17.0 Mobile/15E148 Safari/604.1"

        // Native feel: no pinch-zoom, no long-press callout, no text-selection on non-inputs.
        let script = WKUserScript(source: WebViewStore.nativeFeelJS,
                                  injectionTime: .atDocumentEnd,
                                  forMainFrameOnly: false)
        config.userContentController.addUserScript(script)

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true   // swipe back / forward
        webView.allowsLinkPreview = false                    // no long-press link preview
        webView.isOpaque = false
        webView.backgroundColor = AppConfig.background
        webView.underPageBackgroundColor = AppConfig.background
        webView.scrollView.backgroundColor = AppConfig.background

        let sv = webView.scrollView
        sv.bounces = true                                    // vertical bounce needed for pull-to-refresh
        sv.alwaysBounceHorizontal = false
        sv.showsHorizontalScrollIndicator = false
        sv.pinchGestureRecognizer?.isEnabled = false         // disable pinch-to-zoom
        sv.contentInsetAdjustmentBehavior = .automatic       // page sits correctly under notch / home bar

        refreshControl.tintColor = AppConfig.accent
        refreshControl.addTarget(self, action: #selector(pulledToRefresh), for: .valueChanged)
        sv.refreshControl = refreshControl

        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
            DispatchQueue.main.async { self?.progress = wv.estimatedProgress }
        }

        // Auto-retry when the connection comes back while the offline screen is showing.
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            DispatchQueue.main.async {
                if self?.error == .offline { self?.retry() }
            }
        }
        monitor.start(queue: DispatchQueue(label: "mvbd.network"))
    }

    deinit { monitor.cancel() }

    // MARK: Public actions
    func startIfNeeded() {
        guard !started else { return }
        started = true
        load(AppConfig.startURL)

        // Safety net: never keep the splash up forever.
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            self?.firstLoadDone = true
        }
    }

    func retry() {
        error = nil
        isLoading = true
        load(failedURL ?? webView.url ?? AppConfig.startURL)
    }

    @objc private func pulledToRefresh() {
        if webView.url == nil { load(failedURL ?? AppConfig.startURL) } else { webView.reload() }
    }

    private func load(_ url: URL) {
        webView.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
    }

    // MARK: Native-feel script (CSS + viewport only; no layout/colour/design changes)
    private static let nativeFeelJS = """
    (function () {
      try {
        var m = document.querySelector('meta[name=viewport]');
        var extra = 'maximum-scale=1, user-scalable=no';
        if (m) {
          var c = m.getAttribute('content') || '';
          if (c.indexOf('user-scalable') === -1) { m.setAttribute('content', c + ', ' + extra); }
        } else {
          m = document.createElement('meta');
          m.name = 'viewport';
          m.content = 'width=device-width, initial-scale=1, ' + extra;
          document.head.appendChild(m);
        }
        var s = document.createElement('style');
        s.textContent =
          '*{-webkit-touch-callout:none;-webkit-tap-highlight-color:transparent;}' +
          'html,body{-webkit-user-select:none;user-select:none;overscroll-behavior-x:none;}' +
          'input,textarea,[contenteditable="true"]{-webkit-user-select:text;user-select:text;}';
        document.head.appendChild(s);
      } catch (e) {}
    })();
    """
}

// MARK: - Helpers
extension WebViewStore {
    static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ??
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    fileprivate func openExternally(_ url: URL) {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    fileprivate func presentAlert(title: String?, message: String, actions: [UIAlertAction],
                                  field: ((UITextField) -> Void)? = nil) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        if let field = field { alert.addTextField(configurationHandler: field) }
        actions.forEach { alert.addAction($0) }
        Self.topViewController()?.present(alert, animated: true)
    }

    fileprivate func handle(_ error: Error) {
        let ns = error as NSError
        // Ignore cancelled loads and "frame load interrupted" (happens when a response becomes a download).
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        if ns.domain == "WebKitErrorDomain" && ns.code == 102 { return }

        refreshControl.endRefreshing()
        isLoading = false
        firstLoadDone = true
        failedURL = (ns.userInfo[NSURLErrorFailingURLErrorKey] as? URL) ?? failedURL ?? AppConfig.startURL

        let offlineCodes = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost,
                            NSURLErrorDataNotAllowed, NSURLErrorTimedOut,
                            NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
                            NSURLErrorInternationalRoamingOff]
        if ns.domain == NSURLErrorDomain && offlineCodes.contains(ns.code) {
            self.error = .offline
        } else {
            self.error = .failed(ns.localizedDescription)
        }
    }
}

// MARK: - WKNavigationDelegate
extension WebViewStore: WKNavigationDelegate {

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        firstLoadDone = true
        error = nil
        failedURL = nil
        refreshControl.endRefreshing()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {

        guard let url = navigationAction.request.url else { decisionHandler(.allow); return }
        let scheme = url.scheme?.lowercased() ?? ""

        // Non-web schemes (tel:, mailto:, tg:, whatsapp:, itms-apps: ...) -> hand over to iOS.
        if !["http", "https", "about", "blob", "data", "file"].contains(scheme) {
            openExternally(url)
            decisionHandler(.cancel)
            return
        }

        // Only top-level navigations are redirected outside. Embedded iframes (players etc.) load normally.
        let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
        if isMainFrame, scheme.hasPrefix("http"), !AppConfig.isInternal(url) {
            openExternally(url)
            decisionHandler(.cancel)
            return
        }

        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {

        if let http = navigationResponse.response as? HTTPURLResponse,
           let disposition = http.value(forHTTPHeaderField: "Content-Disposition")?.lowercased(),
           disposition.contains("attachment") {
            decisionHandler(.download)
        } else if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }
}

// MARK: - WKUIDelegate (popups, JS dialogs, permissions)
extension WebViewStore: WKUIDelegate {

    /// target="_blank" / window.open: internal pages open in the same view, external ones go outside.
    /// Blank pop-ups (typical of ads) are ignored.
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, url.scheme?.hasPrefix("http") == true {
            if AppConfig.isInternal(url) {
                webView.load(navigationAction.request)
            } else {
                openExternally(url)
            }
        }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        presentAlert(title: nil, message: message,
                     actions: [UIAlertAction(title: "OK", style: .default) { _ in completionHandler() }])
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        presentAlert(title: nil, message: message, actions: [
            UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) },
            UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) }
        ])
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        var textField: UITextField?
        presentAlert(title: nil, message: prompt, actions: [
            UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) },
            UIAlertAction(title: "OK", style: .default) { _ in completionHandler(textField?.text) }
        ], field: { tf in tf.text = defaultText; textField = tf })
    }

    /// Camera / microphone requests are only granted to the MVBD site itself.
    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let host = origin.host.lowercased()
        let ok = AppConfig.internalHosts.contains { host == $0 || host.hasSuffix("." + $0) }
        decisionHandler(ok ? .prompt : .deny)
    }
}

// MARK: - WKDownloadDelegate (files saved via the native share / "Save to Files" sheet)
extension WebViewStore: WKDownloadDelegate {

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeName = suggestedFilename.replacingOccurrences(of: "/", with: "_")
        let destination = dir.appendingPathComponent(safeName.isEmpty ? "download" : safeName)
        downloadTargets[ObjectIdentifier(download)] = destination
        completionHandler(destination)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let file = downloadTargets.removeValue(forKey: ObjectIdentifier(download)) else { return }
        DispatchQueue.main.async {
            let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
            if let top = Self.topViewController() {
                sheet.popoverPresentationController?.sourceView = top.view
                sheet.popoverPresentationController?.sourceRect =
                    CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 1, width: 1, height: 1)
                top.present(sheet, animated: true)
            }
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloadTargets.removeValue(forKey: ObjectIdentifier(download))
        DispatchQueue.main.async {
            self.presentAlert(title: "Download failed", message: error.localizedDescription,
                              actions: [UIAlertAction(title: "OK", style: .default)])
        }
    }
}
