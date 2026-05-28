import Foundation

actor CardRatingService {
    private let dataSource: any RatingDataSource

    init(dataSource: some RatingDataSource) {
        self.dataSource = dataSource
    }

    /// Returns ratings for up to three card names. Tolerates minor OCR mismatches via data source lookup.
    func ratings(for cardNames: [String]) async throws -> [CardRating] {
        var results: [CardRating] = []
        for name in cardNames {
            if let rating = try await dataSource.rating(for: name) {
                results.append(rating)
            }
        }
        return results
    }
}
