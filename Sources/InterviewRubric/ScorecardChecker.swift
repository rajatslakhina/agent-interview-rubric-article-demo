import Foundation

public enum ScoreProblem: Hashable, Sendable {
    case levelOutOfRange(Int)
    case citesMissingEvent(Int)
    /// The cited events support at most `supported`, for the reason given.
    case unsupported(claimed: Int, supported: Int, because: Shortfall)
    /// Levels 1 and 2 need a written note.
    case noteRequired
}

public enum CardProblem: Hashable, Sendable {
    case wrongCandidate(card: String, log: String)
    case invalidLog([LogProblem])
    case missingDimension(RubricDimension)
    case duplicateDimension(RubricDimension)
}

public struct ScoreResult: Hashable, Sendable {
    public let score: Score
    /// The highest level the cited events support (2, 3 or 4).
    public let supported: Int
    public let problems: [ScoreProblem]

    public init(score: Score, supported: Int, problems: [ScoreProblem]) {
        self.score = score
        self.supported = supported
        self.problems = problems
    }
}

public struct CardReport: Hashable, Sendable {
    public let interviewer: String
    public let candidateID: String
    public let cardProblems: [CardProblem]
    public let scores: [ScoreResult]

    public init(interviewer: String, candidateID: String,
                cardProblems: [CardProblem], scores: [ScoreResult]) {
        self.interviewer = interviewer
        self.candidateID = candidateID
        self.cardProblems = cardProblems
        self.scores = scores
    }

    /// True only when the card and every score on it have no problems.
    public var accepted: Bool {
        cardProblems.isEmpty && scores.allSatisfy { $0.problems.isEmpty }
    }
}

public enum ScorecardChecker {
    /// Checks one interviewer's scorecard against the session log. Refuses
    /// the whole card (no score results) when the log itself is invalid.
    public static func check(_ card: Scorecard, log: SessionLog, task: InterviewTask) -> CardReport {
        let logProblems = LogValidator.problems(in: log, for: task)
        guard logProblems.isEmpty else {
            return CardReport(interviewer: card.interviewer, candidateID: card.candidateID,
                              cardProblems: [.invalidLog(logProblems)], scores: [])
        }

        var cardProblems: [CardProblem] = []
        if card.candidateID != log.candidateID {
            cardProblems.append(.wrongCandidate(card: card.candidateID, log: log.candidateID))
        }
        var seen: Set<RubricDimension> = []
        for score in card.scores where !seen.insert(score.dimension).inserted {
            if !cardProblems.contains(.duplicateDimension(score.dimension)) {
                cardProblems.append(.duplicateDimension(score.dimension))
            }
        }
        for dimension in RubricDimension.allCases where !seen.contains(dimension) {
            cardProblems.append(.missingDimension(dimension))
        }

        let results = card.scores.map { score -> ScoreResult in
            var problems: [ScoreProblem] = []
            if score.level < 1 || score.level > 4 {
                problems.append(.levelOutOfRange(score.level))
            }
            for i in score.cites where i < 0 || i >= log.events.count {
                problems.append(.citesMissingEvent(i))
            }
            let (supported, shortfall) = EvidenceFloor.assess(score.dimension, cites: score.cites,
                                                              log: log, task: task)
            if score.level <= 2 {
                if score.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    problems.append(.noteRequired)
                }
            } else if score.level <= 4, score.level > supported, let shortfall {
                problems.append(.unsupported(claimed: score.level, supported: supported, because: shortfall))
            }
            return ScoreResult(score: score, supported: supported, problems: problems)
        }
        return CardReport(interviewer: card.interviewer, candidateID: card.candidateID,
                          cardProblems: cardProblems, scores: results)
    }
}
