import Foundation

/// A dimension where interviewers scoring the same session are far apart.
public struct Disagreement: Hashable, Sendable {
    public let dimension: RubricDimension
    public let lowest: Int
    public let highest: Int
    /// Interviewer name to the level they gave.
    public let levels: [String: Int]

    public init(dimension: RubricDimension, lowest: Int, highest: Int, levels: [String: Int]) {
        self.dimension = dimension
        self.lowest = lowest
        self.highest = highest
        self.levels = levels
    }
}

public enum CalibrationError: Error, Hashable, Sendable {
    case noScorecards
    /// One scorecard has nothing to disagree with.
    case tooFewScorecards(Int)
    case levelOutOfRange(interviewer: String, level: Int)
    /// Calibration compares scorecards for one recorded session only.
    case mixedCandidates([String])
    case thresholdTooSmall(Int)
    case duplicateInterviewer(String)
}

/// Run the rubric on your own team before using it on candidates: several
/// engineers score the same recorded session, and any dimension whose
/// levels are `threshold` or more apart is a rubric line to rewrite.
public enum Calibration {
    public static func disagreements(_ cards: [Scorecard], threshold: Int = 2) throws -> [Disagreement] {
        guard threshold >= 1 else { throw CalibrationError.thresholdTooSmall(threshold) }
        guard !cards.isEmpty else { throw CalibrationError.noScorecards }
        guard cards.count >= 2 else { throw CalibrationError.tooFewScorecards(cards.count) }
        let candidates = Set(cards.map(\.candidateID))
        guard candidates.count == 1 else { throw CalibrationError.mixedCandidates(candidates.sorted()) }
        var interviewers: Set<String> = []
        for card in cards where !interviewers.insert(card.interviewer).inserted {
            throw CalibrationError.duplicateInterviewer(card.interviewer)
        }
        for card in cards {
            for score in card.scores where score.level < 1 || score.level > 4 {
                throw CalibrationError.levelOutOfRange(interviewer: card.interviewer, level: score.level)
            }
        }

        var found: [Disagreement] = []
        for dimension in RubricDimension.allCases {
            var levels: [String: Int] = [:]
            for card in cards {
                if let score = card.scores.first(where: { $0.dimension == dimension }) {
                    levels[card.interviewer] = score.level
                }
            }
            guard let lowest = levels.values.min(), let highest = levels.values.max() else { continue }
            if highest - lowest >= threshold {
                found.append(Disagreement(dimension: dimension, lowest: lowest,
                                          highest: highest, levels: levels))
            }
        }
        return found
    }
}
