import Foundation

struct Card: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let hearthstoneClass: String?
}
