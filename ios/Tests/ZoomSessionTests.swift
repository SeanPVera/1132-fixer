import Foundation
import Testing
import WebKit
@testable import Fixer1132

@MainActor
@Suite("Zoom session")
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
