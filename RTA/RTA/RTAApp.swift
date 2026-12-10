import SwiftUI

@main
struct RTAApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environment(appDelegate)
        } label: {
            MenuBarIconView(isPaused: appDelegate.isPaused)
        }
    }
}

// MARK: - AppDelegate

@MainActor
@Observable
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var status: AppStatus = .idle
    private(set) var draftSummary: DraftSummary?

    private(set) var ratingSource = RatingSource.saved

    private let heroStatsSource   = HSReplayHeroStatsDataSource()
    @ObservationIgnored private let metadataSource: HearthstoneJSONDataSource
    @ObservationIgnored private let dataSource: SwitchableRatingDataSource

    override init() {
        let metadata = HearthstoneJSONDataSource()
        metadataSource = metadata
        dataSource = SwitchableRatingDataSource(source: RatingSource.saved, sources: [
            .hearthArena:         HearthArenaDataSource(),
            .hsReplayArena:       HSReplayRatingDataSource(gameType: .arena, metadata: metadata),
            .hsReplayUnderground: HSReplayRatingDataSource(gameType: .underground, metadata: metadata),
        ])
        super.init()
    }
    private let overlayController = OverlayWindowController()
    private var coordinator: DraftCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Task { await bootstrap() }
    }

    /// Stored rather than read from the coordinator so SwiftUI observes it.
    private(set) var isPaused = false

    func toggleScanning() {
        guard let coordinator else { return }
        if coordinator.isRunning {
            coordinator.stop()
            isPaused = true
            status = .paused
        } else {
            coordinator.start()
            isPaused = false
            status = .scanning
        }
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

    func selectRatingSource(_ source: RatingSource) {
        guard source != ratingSource else { return }
        Task {
            status = .refreshing
            do {
                try await dataSource.select(source)
                ratingSource = source
                UserDefaults.standard.set(source.rawValue, forKey: RatingSource.defaultsKey)
                await coordinator?.ratingSourceChanged()
                status = isPaused ? .paused : .scanning
            } catch {
                status = .error("\(source.displayName): \(error.localizedDescription)")
            }
        }
    }

    func refreshRatings() {
        Task {
            status = .refreshing
            do {
                try await dataSource.refresh()
                status = isPaused ? .paused : .scanning
            } catch {
                status = .error(error.localizedDescription)
            }
        }
    }

    func refreshSynergyData() {
        Task {
            let previous = status
            status = .refreshing
            do {
                try await metadataSource.refresh()
                status = previous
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
        // Warm the synergy metadata so the first draft overlay does not wait on a 3 MB download.
        Task { [metadataSource] in _ = try? await metadataSource.metadata() }
        do {
            do {
                try await dataSource.refresh()
            } catch where ratingSource != .hearthArena {
                // The saved source is unreachable: start with HearthArena rather than not at all.
                try await dataSource.select(.hearthArena)
                ratingSource = .hearthArena
            }
            let ratingService = CardRatingService(dataSource: dataSource)
            let coordinator = DraftCoordinator(ratingService: ratingService,
                                               heroStatsService: HeroStatsService(dataSource: heroStatsSource),
                                               synergyService: SynergyService(dataSource: metadataSource),
                                               packageSource: CardPackageSource(metadata: metadataSource),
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
    case paused
    case needsPermission
    case error(String)

    var label: String {
        switch self {
        case .idle:           return "Idle"
        case .loadingRatings: return "Loading ratings…"
        case .refreshing:     return "Refreshing…"
        case .scanning:       return "Scanning"
        case .paused:         return "Paused"
        case .needsPermission: return "Screen Recording permission required"
        case .error(let msg): return "Error: \(msg)"
        }
    }
}

// MARK: - MenuBarIconView

private struct MenuBarIconView: View {
    let isPaused: Bool

    var body: some View {
        if isPaused {
            // The menu bar renders template images monochrome, so the red icon is a pre-tinted bitmap.
            Image(nsImage: Self.pausedIcon)
        } else {
            ZStack {
                Color.clear
                Image(.modeClassic)
                    .resizable()
                    .scaledToFit()
            }
            .frame(width: 16, height: 16)
        }
    }

    private static let pausedIcon: NSImage = {
        let size = NSSize(width: 16, height: 16)
        let base = NSImage(resource: .modeClassic)
        let image = NSImage(size: size, flipped: false) { rect in
            base.draw(in: rect)
            NSColor.systemRed.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        image.isTemplate = false
        return image
    }()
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

            Button(delegate.isPaused ? "Resume Scanning" : "Pause Scanning") {
                delegate.toggleScanning()
            }
            .disabled(delegate.status == .loadingRatings || delegate.status == .needsPermission)

            Picker("Rating Source", selection: Binding(get: { delegate.ratingSource },
                                                       set: { delegate.selectRatingSource($0) })) {
                ForEach(RatingSource.allCases) { source in
                    Text(source.displayName).tag(source)
                }
            }
            .disabled(delegate.status == .loadingRatings || delegate.status == .refreshing)

            Button("Refresh Ratings") {
                delegate.refreshRatings()
            }
            .disabled(delegate.status == .loadingRatings || delegate.status == .refreshing)

            Button("Refresh Synergy Data") {
                delegate.refreshSynergyData()
            }
            .disabled(delegate.status == .refreshing)

            Divider()

            Button("Quit") { NSApp.terminate(nil) }
        }
        .padding(8)
    }
}
