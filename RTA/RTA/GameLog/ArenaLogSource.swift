import Foundation

/// Provides the current Arena draft state from the game's logs.
nonisolated protocol ArenaLogSource: Sendable {
    /// Reads any new log lines and returns the updated state, or nil when no Arena log exists yet.
    func poll() async -> ArenaDraftState?
}
