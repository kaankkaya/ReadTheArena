import SwiftUI

@main
struct RTAApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environment(appDelegate)
        } label: {
            MenuBarIconView()
        }
    }
}

// MARK: - AppDelegate

@MainActor
@Observable
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var status: AppStatus = .idle
    private(set) var draftSummary: DraftSummary?

    private let dataSource        = HearthArenaDataSource()
    private let heroStatsSource   = HSReplayHeroStatsDataSource()
    private let overlayController = OverlayWindowController()
    private var coordinator: DraftCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Task { await bootstrap() }
    }

    var isScanning: Bool { coordinator?.isRunning ?? false }

    func toggleScanning() {
        guard let coordinator else { return }
        coordinator.isRunning ? coordinator.stop() : coordinator.start()
    }

    func openScreenRecordingSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(url)
    }

    func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    func refreshRatings() {
        Task {
            status = .refreshing
            do {
                try await dataSource.refresh()
                status = .scanning
            } catch {
                status = .error(error.localizedDescription)
            }
        }
    }

    // MARK: Private

    private func bootstrap() async {
        guard ScreenRecordingPermission.isGranted else {
            ScreenRecordingPermission.request()
            status = .needsPermission
            return
        }

        status = .loadingRatings
        do {
            try await dataSource.refresh()
            let ratingService = CardRatingService(dataSource: dataSource)
            let coordinator = DraftCoordinator(ratingService: ratingService,
                                               heroStatsService: HeroStatsService(dataSource: heroStatsSource),
                                               overlayController: overlayController)
            coordinator.onPermissionDenied = { [weak self] in self?.status = .needsPermission }
            self.coordinator = coordinator
            coordinator.onDraftSummaryChange = { [weak self] in self?.draftSummary = $0 }
            coordinator.start()
            status = .scanning
        } catch {
            status = .error(error.localizedDescription)
        }
    }
}

// MARK: - AppStatus

enum AppStatus: Equatable {
    case idle
    case loadingRatings
    case refreshing
    case scanning
    case needsPermission
    case error(String)

    var label: String {
        switch self {
        case .idle:           return "Idle"
        case .loadingRatings: return "Loading ratings…"
        case .refreshing:     return "Refreshing…"
        case .scanning:       return "Scanning"
        case .needsPermission: return "Screen Recording permission required"
        case .error(let msg): return "Error: \(msg)"
        }
    }
}

// MARK: - MenuBarIconView

private struct MenuBarIconView: View {
    var body: some View {
        ZStack {
            Color.clear
            Image(.modeClassic)
                .resizable()
                .scaledToFit()
        }
        .frame(width: 16, height: 16)
    }
}

// MARK: - MenuBarView

private struct MenuBarView: View {
    @Environment(AppDelegate.self) private var delegate

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(delegate.status.label)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let summary = delegate.draftSummary {
                Text(summary.label)
                    .font(.caption)
            }

            Divider()

            if delegate.status == .needsPermission {
                Text("Grant access in System Settings, then relaunch RTA.")
                    .font(.caption)
                Button("Open Screen Recording Settings") {
                    delegate.openScreenRecordingSettings()
                }
                Button("Relaunch RTA") {
                    delegate.relaunch()
                }
                Divider()
            }

            Button(delegate.isScanning ? "Pause Scanning" : "Resume Scanning") {
                delegate.toggleScanning()
            }
            .disabled(delegate.status == .loadingRatings || delegate.status == .needsPermission)

            Button("Refresh Ratings") {
                delegate.refreshRatings()
            }
            .disabled(delegate.status == .loadingRatings || delegate.status == .refreshing)

            Divider()

            Button("Quit") { NSApp.terminate(nil) }
        }
        .padding(8)
    }
}
