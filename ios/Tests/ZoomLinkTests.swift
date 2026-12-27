import Foundation
import Testing
@testable import Fixer1132

@Suite("Zoom links")
struct ZoomLinkTests {
    @Test("Meeting IDs, links and whole invitations open the web client", arguments: [
        ("99993986800", "https://app.zoom.us/wc/99993986800/join"),
        (" 999 9398 6800 ", "https://app.zoom.us/wc/99993986800/join"),
        ("999-939-868", "https://app.zoom.us/wc/999939868/join"),
        ("https://us02web.zoom.us/j/99993986800?pwd=aB3.1#success", "https://app.zoom.us/wc/99993986800/join?pwd=aB3.1"),
        ("zoom.us/j/99993986800", "https://app.zoom.us/wc/99993986800/join"),
        ("https://acme.zoom.us/w/99993986800?tk=reg&pwd=x&uuid=1", "https://app.zoom.us/wc/99993986800/join?tk=reg&pwd=x"),
        ("https://zoom.us/my/someone", "https://zoom.us/my/someone"),
        (
            "Sam is inviting you to a meeting.\n\nJoin Zoom Meeting\n<https://us02web.zoom.us/j/99993986800?pwd=x>\n\nMeeting ID: 999 9398 6800",
            "https://app.zoom.us/wc/99993986800/join?pwd=x"
        ),
    ])
    func opensWebClient(text: String, expected: String) {
        #expect(ZoomLink.webClientURL(from: text)?.absoluteString == expected)
    }

    @Test("Anything else is refused", arguments: [
        "", "12345678", "123456789012", "hello", "https://example.com/j/99993986800",
        "https://zoom.us.example.com/j/99993986800", "https://notzoom.us/j/99993986800",
        "zoomus://zoom.us/join?confno=99993986800", "http://zoom.us/j/99993986800",
        "https://zoom.us@example.com/j/99993986800",
    ])
    func refuses(text: String) {
        #expect(ZoomLink.webClientURL(from: text) == nil)
    }

    @Test func recognisesMeetingPages() {
        #expect(ZoomLink.meetingID(onPage: URL(string: "https://app.zoom.us/wc/99993986800/join?wpk=1")) == "99993986800")
        #expect(ZoomLink.meetingID(onPage: ZoomLink.home) == nil)
        #expect(ZoomLink.meetingID(onPage: URL(string: "https://example.com/wc/99993986800/join")) == nil)
        #expect(ZoomLink.meetingID(onPage: nil) == nil)
    }
}

@Suite("Zoom never leaves the container")
struct NavigationDecisionTests {
    @Test("Links that open the Zoom app or the App Store are blocked in every frame", arguments: [
        "zoomus://zoom.us/join?confno=99993986800", "ZOOMUS://zoom.us/join", "zoommtg://zoom.us/start",
        "itms-apps://apps.apple.com/app/id546505307", "https://apps.apple.com/app/id546505307",
        "tel:+15551234567", "intent://zoom.us",
    ], [true, false])
    func blocks(address: String, isMainFrame: Bool) throws {
        let url = try #require(URL(string: address))
        #expect(NavigationDecision.decide(url, isMainFrame: isMainFrame) == .block)
    }

    @Test("Paths the Zoom app claims are loaded from code", arguments: [
        ("https://us02web.zoom.us/j/99993986800?pwd=x", "https://app.zoom.us/wc/99993986800/join?pwd=x"),
        ("https://zoom.us/s/99993986800", "https://app.zoom.us/wc/99993986800/join"),
        ("https://zoom.us/ej/abc", "https://zoom.us/ej/abc"),
        ("https://zoom.us/router?a=1", "https://zoom.us/router?a=1"),
        ("https://zoom.us/ulclogout", "https://zoom.us/ulclogout"),
        ("https://docs.zoom.us/doc/abc", "https://docs.zoom.us/doc/abc"),
        ("https://zoom.us/spreadsheet/abc", "https://zoom.us/spreadsheet/abc"),
        ("https://zoom.com/j/99993986800", "https://zoom.com/j/99993986800"),
        ("https://www.zoomgov.com/j/1609999999?pwd=x", "https://www.zoomgov.com/j/1609999999?pwd=x"),
    ])
    func loadsFromCode(address: String, expected: String) throws {
        let url = try #require(URL(string: address))
        let target = try #require(URL(string: expected))
        #expect(NavigationDecision.decide(url, isMainFrame: true) == .load(target))
    }

    @Test("The web client, sign-in and embedded frames are allowed", arguments: [
        ("https://app.zoom.us/wc/99993986800/join?pwd=x", true), ("https://zoom.us/signin", true),
        ("https://login.example.com/saml", true), ("https://example.com/doc/abc", true),
        ("https://notzoom.com/j/99993986800", true), ("about:blank", true), ("blob:https://app.zoom.us/1", false),
        ("https://www.google.com/recaptcha/enterprise/anchor", false),
    ])
    func allows(address: String, isMainFrame: Bool) throws {
        let url = try #require(URL(string: address))
        #expect(NavigationDecision.decide(url, isMainFrame: isMainFrame) == .allow)
    }
}
