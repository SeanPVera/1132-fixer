import SwiftUI
import UIKit
import WebKit

/// Zoom's web client, full screen, under a slim bar that belongs to this app.
struct ZoomPageView: View {
    @ObservedObject var session: ZoomSession
    @State private var isConfirmingClose = false

    var body: some View {
        VStack(spacing: 0) {
            bar
            if session.blockedAppLaunch { blockedNotice }
            ZStack {
                if let page = session.page { WebView(webView: page) }
                if let problem = session.problem { problemPanel(problem) }
            }
        }
        .background(Theme.Colors.background)
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(isPresented: isShowingPopup) { popup }
        .alert("Close Zoom?", isPresented: $isConfirmingClose) {
            Button("Cancel", role: .cancel) {}
            Button("Close Zoom", role: .destructive) { session.close() }
        } message: {
            Text("If you're in a meeting, you will leave it.")
        }
    }

    private var isShowingPopup: Binding<Bool> {
        Binding(get: { !session.popups.isEmpty }, set: { if !$0 { session.closeAllPopups() } })
    }

    private var bar: some View {
        HStack {
            Button {
                if ZoomLink.meetingID(onPage: session.page?.url) != nil {
                    isConfirmingClose = true
                } else {
                    session.close()
                }
            } label: {
                Label("Close Zoom", systemImage: "xmark")
                    .frame(minHeight: Theme.Control.minHeight)
            }
            .buttonStyle(QuietLinkButtonStyle())
            Spacer()
        }
        .padding(.horizontal, Theme.Spacing.s8)
        .background(Theme.Colors.surface)
    }

    private var blockedNotice: some View {
        HStack(alignment: .firstTextBaseline) {
            Label(
                "Blocked a link to another app. The Zoom app runs outside this container.",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(Theme.Typography.metadata)
            .foregroundStyle(Theme.Colors.warning)
            Spacer()
            Button("Dismiss") { session.blockedAppLaunch = false }
                .buttonStyle(QuietLinkButtonStyle())
        }
        .padding(.horizontal, Theme.Spacing.s16)
        .padding(.vertical, Theme.Spacing.s4)
        .background(Theme.Colors.surface)
    }

    private func problemPanel(_ problem: String) -> some View {
        VStack(spacing: Theme.Spacing.s16) {
            Label(problem, systemImage: "exclamationmark.octagon.fill")
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.error)
            Button("Reload") { session.reload() }
                .buttonStyle(ThemedButtonStyle(variant: .primary))
        }
        .padding(Theme.Spacing.outerPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Colors.background)
    }

    private var popup: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Done") { session.closeNewestPopup() }
                    .buttonStyle(QuietLinkButtonStyle())
                    .frame(minHeight: Theme.Control.minHeight)
            }
            .padding(.horizontal, Theme.Spacing.s8)
            .background(Theme.Colors.surface)
            // The identity makes SwiftUI swap the view when another window opens or closes.
            if let popup = session.popups.last { WebView(webView: popup).id(ObjectIdentifier(popup)) }
        }
        .background(Theme.Colors.background)
    }
}

private struct WebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
