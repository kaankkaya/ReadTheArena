import Foundation

/// Where card ratings come from; chosen in the menu bar.
nonisolated enum RatingSource: String, CaseIterable, Sendable, Identifiable {
    case hearthArena
    case hsReplayArena
    case hsReplayUnderground

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hearthArena:         "HearthArena"
        case .hsReplayArena:       "HSReplay (Arena)"
        case .hsReplayUnderground: "HSReplay (Underground)"
        }
    }

    static let defaultsKey = "ratingSource"

    /// The source saved in UserDefaults, HearthArena by default.
    static var saved: RatingSource {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(RatingSource.init(rawValue:)) ?? .hearthArena
    }
}
