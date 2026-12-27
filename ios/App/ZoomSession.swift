import UIKit
import WebKit

/// Runs the app's two actions on iOS, where one app cannot sandbox, close or wipe another:
///
/// - **Launch Zoom**: open Zoom's web client in a web view inside this app's own iOS sandbox.
/// - **Reset & Launch**: wipe everything Zoom stored here first, then launch.
///
/// Zoom only ever runs in this container. Nothing here opens the Zoom app.
@MainActor
final class ZoomSession: NSObject, ObservableObject {
    enum Status: Equatable {
        case idle
        case running(String)
        case failed(String)
    }

    typealias DataWiper = @MainActor () async throws -> Void

    @Published private(set) var status: Status = .idle
    /// The page on screen, or `nil` when Zoom is closed.
    @Published private(set) var page: WKWebView?
    /// Windows Zoom opened (single sign-on, a link from chat), newest last, shown over the page.
    @Published private(set) var popups: [WKWebView] = []
    /// Why the page stopped working, until it is reloaded.
    @Published private(set) var problem: String?
    /// Set when Zoom tried to open its own app.
    @Published var blockedAppLaunch = false

    private static let blankPage = URL(string: "about:blank")!

    private let wipe: DataWiper
    /// What `reload` opens: the launch address, or the last meeting opened since.
    private(set) var startURL = ZoomLink.home
    private var addressLoadedFromCode: URL?

    init(wipe: @escaping DataWiper = { try await ZoomSession.wipeWebsiteData(in: .default()) }) {
        self.wipe = wipe
    }

    var isRunning: Bool {
        if case .running = status { return true }
        return false
    }

    // MARK: - Actions

    func launch(_ url: URL, name: String, desktopLayout: Bool, reset: Bool) async {
        guard !isRunning, page == nil else { return }
        if reset {
            status = .running("Wiping Zoom's data…")
            do {
                try await wipe()
            } catch {
                status = .failed("Wiping Zoom's data failed, so Zoom was not launched. \(error.localizedDescription)")
                return
            }
        }
        status = .idle
        problem = nil
        blockedAppLaunch = false
        startURL = url
        let webView = makeWebView(Self.configuration(name: name, desktopLayout: desktopLayout))
        page = webView
        webView.load(URLRequest(url: url))
    }

    func reload() {
        guard let page else { return }
        problem = nil
        page.load(URLRequest(url: startURL))
    }

    func close() {
        // SwiftUI keeps the views until its animation ends. Leaving Zoom's pages now ends the
        // meeting at once and stops them storing data that a reset is about to wipe.
        for view in popups + [page].compactMap({ $0 }) {
            view.load(URLRequest(url: Self.blankPage))
        }
        popups = []
        page = nil
    }

    func closeNewestPopup() {
        _ = popups.popLast()
    }

    func closeAllPopups() {
        popups = []
    }

    /// Keeps the first address of each meeting, because Zoom then swaps the invite's passcode
    /// for a token that may not let you back in.
    func rememberMeeting(at url: URL) {
        guard let meeting = ZoomLink.meetingID(onPage: url),
              meeting != ZoomLink.meetingID(onPage: startURL) else { return }
        startURL = url
    }

    /// Removes every cookie, cache and database Zoom's pages stored, and checks that nothing is left.
    /// WebKit can still be saving a page's data just after it closes, so this tries for a few seconds.
    static func wipeWebsiteData(in store: WKWebsiteDataStore, attempts: Int = 10) async throws {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        var remaining: [WKWebsiteDataRecord] = []
        for attempt in 1...attempts {
            if attempt > 1 { try await Task.sleep(nanoseconds: 1_000_000_000) }
            await store.removeData(ofTypes: types, modifiedSince: .distantPast)
            remaining = await store.dataRecords(ofTypes: types)
            if remaining.isEmpty { return }
        }
        throw WipeError(remaining: remaining.map { record in
            let kinds = record.dataTypes.map { $0.replacingOccurrences(of: "WKWebsiteDataType", with: "") }
            return "\(record.displayName) (\(kinds.sorted().joined(separator: ", ")))"
        })
    }

    struct WipeError: LocalizedError {
        let remaining: [String]
        var errorDescription: String? { "Data is still stored for \(remaining.sorted().joined(separator: "; "))." }
    }

    // MARK: - Web view

    private static func configuration(name: String, desktopLayout: Bool) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.defaultWebpagePreferences.preferredContentMode = desktopLayout ? .desktop : .recommended
        configuration.applicationNameForUserAgent = safariName(desktopLayout: desktopLayout)
        if let script = fillNameScript(name) {
            configuration.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
            )
        }
        return configuration
    }

    /// The browser name Safari sends. WebKit leaves it out inside apps, and Zoom then serves an old
    /// web client with a cropped layout. iPads use the desktop name, as Safari does there.
    private static func safariName(desktopLayout: Bool) -> String {
        let version = "Version/\(UIDevice.current.systemVersion)"
        let isDesktop = desktopLayout || UIDevice.current.userInterfaceIdiom == .pad
        return isDesktop ? "\(version) Safari/605.1.15" : "\(version) Mobile/15E148 Safari/604.1"
    }

    /// Types the saved name into the web client's join form once. An already filled field is left alone.
    static func fillNameScript(_ name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty,
              let data = try? JSONEncoder().encode(name),
              let literal = String(data: data, encoding: .utf8) else {
            return nil
        }
        return """
        (function (name) {
          if (!/(^|\\.)zoom\\.us$/.test(location.hostname)) { return; }
          var deadline = Date.now() + 60000;
          var timer = setInterval(function () {
            // The current web client's field, or the old one's.
            var input = document.getElementById("input-for-name") || document.getElementById("inputname");
            if (!input && Date.now() < deadline) { return; }
            clearInterval(timer);
            if (!input || input.value) { return; }
            Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(input, name);
            input.dispatchEvent(new Event("input", { bubbles: true }));
          }, 250);
        })(\(literal));
        """
    }

    private func makeWebView(_ configuration: WKWebViewConfiguration) -> WKWebView {
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        return webView
    }

    private func fail(_ webView: WKWebView, _ message: String) {
        if webView === page { problem = message }
    }
}

// MARK: - Navigation

extension ZoomSession: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        let opensWindow = action.targetFrame == nil
        switch NavigationDecision.decide(url, isMainFrame: action.targetFrame?.isMainFrame ?? true) {
        case .allow:
            if webView === page, action.targetFrame?.isMainFrame == true { rememberMeeting(at: url) }
            return .allow
        case .block:
            blockedAppLaunch = true
            return .cancel
        case .load(let target):
            if url == addressLoadedFromCode {
                addressLoadedFromCode = nil
                return .allow
            }
            addressLoadedFromCode = target
            if opensWindow {
                let window = makeWebView(webView.configuration)
                popups.append(window)
                window.load(URLRequest(url: target))
            } else {
                webView.load(URLRequest(url: target))
            }
            return .cancel
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let error = error as NSError
        // Not failures: a navigation replaced by another one, or one this class cancelled.
        let replaced = error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled
        let cancelledByPolicy = error.domain == "WebKitErrorDomain" && error.code == 102
        guard !replaced && !cancelledByPolicy else { return }
        fail(webView, "Zoom's page didn't load. \(error.localizedDescription)")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        fail(webView, "Zoom's page stopped unexpectedly. If you were in a meeting, reload to rejoin.")
    }
}

// MARK: - Windows, camera and microphone

extension ZoomSession: WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        let window = makeWebView(configuration)
        popups.append(window)
        return window
    }

    func webViewDidClose(_ webView: WKWebView) {
        popups.removeAll { $0 === webView }
    }

    /// iOS still asks once for this app; this skips WebKit's second, per-site question for Zoom only.
    func webView(
        _ webView: WKWebView,
        decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
        initiatedBy frame: WKFrameInfo,
        type: WKMediaCaptureType
    ) async -> WKPermissionDecision {
        origin.protocol == "https" && ZoomLink.isZoomHost(origin.host) ? .grant : .deny
    }
}
