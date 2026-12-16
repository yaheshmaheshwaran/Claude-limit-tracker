import AppKit
import Combine
import Foundation
import Sparkle

/// In-app updates through Sparkle.
///
/// The update feed (`appcast.xml`) lives in the GitHub repository. Every update is
/// checked against the EdDSA public key in Info.plist (`SUPublicEDKey`) before it is
/// installed, so only updates signed with the developer's private key are accepted.
/// Sparkle asks the user before turning on automatic checks.
@MainActor
final class AppUpdater: NSObject, ObservableObject, SPUStandardUserDriverDelegate {
    @Published private(set) var canCheckForUpdates = false
    /// Set when a scheduled background check finds an update, so the menu bar
    /// popover can offer it without an alert stealing focus.
    @Published private(set) var availableVersion: String?
    @Published private(set) var automaticallyChecks = false

    private var controller: SPUStandardUpdaterController?
    private var cancellables = Set<AnyCancellable>()

    /// False in builds without a public key (e.g. local development builds before
    /// keys exist). Starting Sparkle then would only show an error, so it stays off.
    static var isConfigured: Bool {
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
        return !key.isEmpty && !feed.isEmpty
    }

    var isAvailable: Bool { controller != nil }

    var currentVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    override init() {
        super.init()
        guard Self.isConfigured else { return }
        let c = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        controller = c
        c.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.canCheckForUpdates = $0 }
            .store(in: &cancellables)
        c.updater.publisher(for: \.automaticallyChecksForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.automaticallyChecks = $0 }
            .store(in: &cancellables)
    }

    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }

    func setAutomaticallyChecks(_ on: Bool) {
        controller?.updater.automaticallyChecksForUpdates = on
    }

    // MARK: SPUStandardUserDriverDelegate

    /// Pacer lives in the menu bar, so a scheduled update is announced quietly in the
    /// popover instead of an alert window appearing over whatever the user is doing.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
                                                               forUpdate update: SUAppcastItem,
                                                               state: SPUUserUpdateState) {
        let version = update.displayVersionString
        let userInitiated = state.userInitiated
        Task { @MainActor in
            if !userInitiated { self.availableVersion = version }
        }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        Task { @MainActor in self.availableVersion = nil }
    }
}
