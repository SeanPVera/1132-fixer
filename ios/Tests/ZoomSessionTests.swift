import Foundation
import Testing
import WebKit
@testable import Fixer1132

/// Serialized because some tests use the app's one website data store.
@MainActor
@Suite("Zoom session", .serialized)
struct ZoomSessionTests {
    private struct Refused: LocalizedError {
        var errorDescription: String? { "Storage is busy." }
    }

    private static let blank = URL(string: "about:blank")!

    @Test func launchOpensZoomWithoutWiping() async {
        var wipes = 0
        let session = ZoomSession(wipe: { wipes += 1 })
        await session.launch(Self.blank, name: "", desktopLayout: false, reset: false)
        #expect(session.page != nil)
        #expect(session.status == .idle)
        #expect(wipes == 0)
        session.close()
        #expect(session.page == nil)
    }

    @Test func resetWipesBeforeZoomOpens() async {
        var pageDuringWipe: WKWebView?
        var wipes = 0
        weak var opened: ZoomSession?
        let session = ZoomSession(wipe: {
            wipes += 1
            pageDuringWipe = opened?.page
        })
        opened = session
        await session.launch(Self.blank, name: "", desktopLayout: false, reset: true)
        #expect(wipes == 1)
        #expect(pageDuringWipe == nil)
        #expect(session.page != nil)
    }

    @Test func failedWipeNeverLaunchesZoom() async {
        let session = ZoomSession(wipe: { throw Refused() })
        await session.launch(Self.blank, name: "", desktopLayout: false, reset: true)
        #expect(session.page == nil)
        #expect(session.status == .failed("Wiping Zoom's data failed, so Zoom was not launched. Storage is busy."))
    }

    @Test func reloadReturnsToTheLastMeetingWithItsPasscode() async throws {
        let session = ZoomSession(wipe: {})
        await session.launch(Self.blank, name: "", desktopLayout: false, reset: false)
        session.rememberMeeting(at: try #require(URL(string: "https://zoom.us/signin")))
        #expect(session.startURL == Self.blank)

        let invite = try #require(URL(string: "https://app.zoom.us/wc/99993986800/join?pwd=x"))
        session.rememberMeeting(at: invite)
        session.rememberMeeting(at: try #require(URL(string: "https://app.zoom.us/wc/99993986800/join?wpk=token")))
        #expect(session.startURL == invite)

        let another = try #require(URL(string: "https://app.zoom.us/wc/88883986800/join?pwd=y"))
        session.rememberMeeting(at: another)
        #expect(session.startURL == another)
    }

    @Test func desktopLayoutIsRequestedOnlyWhenAsked() async throws {
        for desktop in [true, false] {
            let session = ZoomSession(wipe: {})
            await session.launch(Self.blank, name: "", desktopLayout: desktop, reset: false)
            let mode = try #require(session.page).configuration.defaultWebpagePreferences.preferredContentMode
            #expect(mode == (desktop ? .desktop : .recommended))
        }
    }

    /// Zoom serves an old web client to browsers it does not recognise.
    @Test func zoomSeesSafari() async throws {
        for desktop in [true, false] {
            let session = ZoomSession(wipe: {})
            await session.launch(Self.blank, name: "", desktopLayout: desktop, reset: false)
            let page = try #require(session.page)
            try await showEmptyZoomPage(in: page)
            let agent = try #require(try await page.evaluateJavaScript("navigator.userAgent") as? String)
            #expect(agent.contains("AppleWebKit/"))
            #expect(agent.contains(" Version/"))
            #expect(agent.contains(" Safari/"))
            #expect(agent.contains("Macintosh") == desktop, "\(agent)")
            #expect(agent.contains("Mobile/") != desktop, "\(agent)")
        }
    }

    private func showEmptyZoomPage(in page: WKWebView) async throws {
        page.loadHTMLString("<body></body>", baseURL: URL(string: "https://zoom.us/"))
        for _ in 0..<150 where page.isLoading || page.url?.host != "zoom.us" {
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        #expect(page.url?.host == "zoom.us")
    }

    @Test func wipeRemovesStoredWebsiteData() async throws {
        let store = WKWebsiteDataStore.default()
        let cookie = try #require(HTTPCookie(properties: [
            .domain: "zoom.us", .path: "/", .name: "device", .value: "1", .expires: Date().addingTimeInterval(3600),
        ]))
        await store.httpCookieStore.setCookie(cookie)
        #expect(await store.httpCookieStore.allCookies().contains { $0.name == "device" })
        try await ZoomSession.wipeWebsiteData(in: store)
        #expect(await store.httpCookieStore.allCookies().isEmpty)
    }

    @Test func resetRightAfterClosingWipesWhatThePageStored() async throws {
        let session = ZoomSession()
        await session.launch(Self.blank, name: "", desktopLayout: false, reset: false)
        let page = try #require(session.page)
        try await showEmptyZoomPage(in: page)
        // Not callAsyncJavaScript: it needs libswiftWebKit, which the iOS 18.5 simulator lacks.
        _ = try await page.evaluateJavaScript("""
        localStorage.setItem("device", "1");
        document.cookie = "device=1; max-age=3600";
        var request = indexedDB.open("device");
        request.onupgradeneeded = function () { request.result.createObjectStore("store"); };
        request.onsuccess = function () { document.title = "stored"; };
        true;
        """)
        for _ in 0..<50 where page.title != "stored" {
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        #expect(page.title == "stored")

        session.close()
        await session.launch(Self.blank, name: "", desktopLayout: false, reset: true)
        #expect(session.status == .idle)
        #expect(session.page != nil)
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        #expect(await WKWebsiteDataStore.default().dataRecords(ofTypes: types).isEmpty)
    }

    /// WebKit's delegate methods are optional, so one with a wrong signature is silently never
    /// called: links would leave the container and the camera would stay blocked.
    @Test("WebKit can call every delegate method", arguments: [
        "webView:decidePolicyForNavigationAction:decisionHandler:",
        "webView:didFailProvisionalNavigation:withError:",
        "webViewWebContentProcessDidTerminate:",
        "webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:",
        "webViewDidClose:",
        "webView:requestMediaCapturePermissionForOrigin:initiatedByFrame:type:decisionHandler:",
    ])
    func respondsToDelegateMethod(name: String) {
        #expect(ZoomSession(wipe: {}).responds(to: Selector((name))))
    }

    @Test func nameIsEscapedInTheScript() throws {
        #expect(ZoomSession.fillNameScript("  ") == nil)
        let script = try #require(ZoomSession.fillNameScript(#"A"); alert(1); (""#))
        #expect(script.contains(#"})("A\"); alert(1); (\"");"#))
    }
}
