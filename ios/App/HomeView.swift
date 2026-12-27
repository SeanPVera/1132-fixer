import AVFoundation
import SwiftUI
import UIKit

struct HomeView: View {
    @ObservedObject var session: ZoomSession
    @AppStorage("displayName") private var name = ""
    @AppStorage("desktopLayout") private var desktopLayout = false
    @State private var meeting = ""
    @State private var isConfirmingReset = false
    @State private var deniedDevices = Self.currentlyDeniedDevices()
    @Environment(\.openURL) private var openURL

    private let appVersion = AppConfiguration.appVersion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.majorSection) {
                header
                status
                form
                actions
                if !deniedDevices.isEmpty { deniedDevicesWarning }
                notes
            }
            .frame(maxWidth: Theme.Window.contentMaxWidth, alignment: .leading)
            .padding(Theme.Spacing.outerPadding)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.Colors.background)
        .fullScreenCover(isPresented: isShowingZoom) {
            ZoomPageView(session: session)
        }
        .alert("Wipe Zoom's data in this app?", isPresented: $isConfirmingReset) {
            Button("Cancel", role: .cancel) {}
            Button("Reset & Launch", role: .destructive) { launch(reset: true) }
        } message: {
            Text("The sign-in, cookies and caches Zoom stored inside 1132 Fixer will be deleted. You will need to sign in to Zoom again. The Zoom app is not touched. This cannot be undone.")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            deniedDevices = Self.currentlyDeniedDevices()
        }
    }

    /// The address to open: Zoom's home page when nothing is entered, `nil` when the entry is not Zoom's.
    private var destination: URL? {
        meeting.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ZoomLink.home
            : ZoomLink.webClientURL(from: meeting)
    }

    private var isShowingZoom: Binding<Bool> {
        Binding(get: { session.page != nil }, set: { if !$0 { session.close() } })
    }

    private func launch(reset: Bool) {
        guard let destination else { return }
        Task { await session.launch(destination, name: name, desktopLayout: desktopLayout, reset: reset) }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: Theme.Spacing.s12) {
            if let icon = UIImage(named: "AppIcon.png") {
                Image(uiImage: icon)
                    .resizable()
                    .frame(width: Theme.Identity.iconSize, height: Theme.Identity.iconSize)
                    .accessibilityHidden(true)
            }
            Text("1132 Fixer")
                .font(Theme.Typography.compactIdentity)
                .foregroundStyle(Theme.Colors.textPrimary)
            StatusTag(text: appVersion.first?.isNumber == true ? "v\(appVersion)" : appVersion)
                .accessibilityLabel("Version \(appVersion)")
            Spacer(minLength: Theme.Spacing.s12)
            Menu {
                Button("1132 Fixer website") { openURL(AppConfiguration.websiteURL) }
                Button("GitHub repository") { openURL(AppConfiguration.repositoryURL) }
                Button("Original project") { openURL(AppConfiguration.originalProjectURL) }
            } label: {
                Label("Help", systemImage: "questionmark.circle")
                    .font(Theme.Typography.label)
                    .foregroundStyle(Theme.Colors.link)
                    .frame(minHeight: Theme.Control.minHeight)
            }
        }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s8) {
            Text(headline)
                .font(Theme.Typography.statusHeadline)
                .foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s8) {
                Image(systemName: statusIcon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(statusTone.color)
                    .accessibilityHidden(true)
                Text(statusMessage)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.groupedContent) {
            VStack(alignment: .leading, spacing: Theme.Spacing.s8) {
                fieldLabel("Meeting link or ID")
                HStack(spacing: Theme.Spacing.s8) {
                    field("Leave empty to open Zoom's home page", text: $meeting)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .accessibilityIdentifier("meeting")
                    PasteButton(payloadType: String.self) { meeting = $0.first ?? "" }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.roundedRectangle(radius: Theme.Radius.control))
                }
                if destination == nil {
                    Label("That isn't a Zoom link or meeting ID.", systemImage: "exclamationmark.octagon.fill")
                        .font(Theme.Typography.metadata)
                        .foregroundStyle(Theme.Colors.error)
                }
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.s8) {
                fieldLabel("Your name in meetings")
                field("Optional", text: $name)
                    .textContentType(.name)
                    .submitLabel(.done)
                    .accessibilityIdentifier("name")
            }
            // iPads already ask websites for the desktop layout.
            if UIDevice.current.userInterfaceIdiom == .phone {
                Toggle(isOn: $desktopLayout) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s4) {
                        fieldLabel("Zoom's desktop layout")
                        Text("Everything is smaller. Try it if a control is missing.")
                            .font(Theme.Typography.metadata)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
            }
        }
        .disabled(session.isRunning)
    }

    private var actions: some View {
        VStack(spacing: Theme.Spacing.s12) {
            Button { isConfirmingReset = true } label: {
                Label("Reset & Launch…", systemImage: "arrow.counterclockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ThemedButtonStyle(variant: .primary))
            Button { launch(reset: false) } label: {
                Text("Launch Zoom")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ThemedButtonStyle(variant: .secondary))
        }
        .disabled(session.isRunning || destination == nil)
    }

    private var deniedDevicesWarning: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s8) {
            Label(
                "\(deniedDevices.joined(separator: " and ")) access is off for 1132 Fixer, so Zoom can't use it.",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(Theme.Typography.body)
            .foregroundStyle(Theme.Colors.warning)
            Button("Open Settings") {
                if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
            }
            .buttonStyle(QuietLinkButtonStyle())
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s8) {
            Text("Always open Zoom from here. The Zoom app runs outside this container, and iOS lets no other app reset it.")
            Text("Zoom still sees your internet address and any account you sign in to. A blocked account stays blocked.")
            Text("Zoom's web client can't share this screen or change your background.")
        }
        .font(Theme.Typography.metadata)
        .foregroundStyle(Theme.Colors.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typography.label)
            .foregroundStyle(Theme.Colors.textPrimary)
    }

    private func field(_ prompt: String, text: Binding<String>) -> some View {
        TextField("", text: text, prompt: Text(prompt).foregroundColor(Theme.Colors.textSecondary))
            .font(Theme.Typography.body)
            .foregroundStyle(Theme.Colors.textPrimary)
            .padding(.horizontal, Theme.Spacing.s12)
            .frame(minHeight: Theme.Control.minHeight)
            .themedPanel(borderColor: Theme.Colors.borderControl)
    }

    // MARK: - Status text

    private var headline: String {
        switch session.status {
        case .idle: return "Ready"
        case .running: return "Working…"
        case .failed: return "Didn't finish"
        }
    }

    private var statusMessage: String {
        switch session.status {
        case .idle:
            return "Launch Zoom opens Zoom's web client inside this app. Reset & Launch also wipes what it stored here first."
        case .running(let message), .failed(let message):
            return message
        }
    }

    private var statusTone: StatusTone {
        switch session.status {
        case .idle: return .neutral
        case .running: return .active
        case .failed: return .error
        }
    }

    private var statusIcon: String {
        switch session.status {
        case .idle: return "lock.shield"
        case .running: return "hourglass"
        case .failed: return "exclamationmark.octagon.fill"
        }
    }

    private static func currentlyDeniedDevices() -> [String] {
        [("Camera", AVMediaType.video), ("Microphone", .audio)]
            .filter { AVCaptureDevice.authorizationStatus(for: $0.1) == .denied }
            .map(\.0)
    }
}
