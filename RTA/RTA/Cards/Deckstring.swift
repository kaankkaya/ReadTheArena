import Foundation

/// Decodes Hearthstone deck codes (the base64 strings in `Decks.log`).
///
/// Layout: varints `0, version, format, heroCount, heroes…`, then cards with 1 copy, cards with 2 copies,
/// and cards with N copies as `(dbfId, count)` pairs. Anything after (sideboards) is ignored.
nonisolated enum Deckstring {
    struct Entry: Sendable, Equatable {
        let dbfId: Int
        let count: Int
    }

    static func decode(_ deckstring: String) -> [Entry]? {
        guard let data = Data(base64Encoded: deckstring.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }
        var reader = VarintReader(bytes: [UInt8](data))
        guard reader.next() == 0, reader.next() != nil, reader.next() != nil,
              let heroCount = reader.next() else { return nil }
        for _ in 0..<heroCount { guard reader.next() != nil else { return nil } }

        var entries: [Entry] = []
        for copies in 1...2 {
            guard let count = reader.next() else { return nil }
            for _ in 0..<count {
                guard let dbfId = reader.next() else { return nil }
                entries.append(Entry(dbfId: dbfId, count: copies))
            }
        }
        guard let multiCount = reader.next() else { return entries }
        for _ in 0..<multiCount {
            guard let dbfId = reader.next(), let copies = reader.next() else { return nil }
            entries.append(Entry(dbfId: dbfId, count: copies))
        }
        return entries
    }

    private struct VarintReader {
        let bytes: [UInt8]
        var position = 0

        mutating func next() -> Int? {
            var result = 0
            var shift = 0
            while position < bytes.count {
                let byte = bytes[position]
                position += 1
                result |= Int(byte & 0x7F) << shift
                if byte & 0x80 == 0 { return result }
                shift += 7
                if shift > 56 { return nil }
            }
            return nil
        }
    }
}
