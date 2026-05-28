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

    private let dataSource        = HearthArenaDataSource()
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
        status = .loadingRatings
        do {
            try await dataSource.refresh()
            let ratingService = CardRatingService(dataSource: dataSource)
            coordinator = DraftCoordinator(ratingService: ratingService,
                                           overlayController: overlayController)
            coordinator?.start()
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
    case error(String)

    var label: String {
        switch self {
        case .idle:           return "Idle"
        case .loadingRatings: return "Loading ratings…"
        case .refreshing:     return "Refreshing…"
        case .scanning:       return "Scanning"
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

            Divider()

            Button(delegate.isScanning ? "Pause Scanning" : "Resume Scanning") {
                delegate.toggleScanning()
            }
            .disabled(delegate.status == .loadingRatings)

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
