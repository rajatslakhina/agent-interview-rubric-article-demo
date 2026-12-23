import Foundation

/// One candidate's session and every interviewer's scorecard for it.
public struct CohortEntry: Hashable, Sendable {
    public var log: SessionLog
    public var cards: [Scorecard]
    public init(log: SessionLog, cards: [Scorecard]) {
        self.log = log
        self.cards = cards
    }
}

/// A set of candidates who must have had the same session settings.
/// The settings are fixed up front, not taken from the first candidate,
/// so a cohort can't drift one session at a time.
public struct Cohort: Hashable, Sendable {
    public let config: SessionConfig
    public let task: InterviewTask
    /// Declared extra time per candidate ID (an accommodation), 1 to 600
    /// minutes. That candidate's time box is the cohort's plus this; every
    /// other setting must still match.
    public let extraMinutes: [String: Int]

    public init(config: SessionConfig, task: InterviewTask, extraMinutes: [String: Int] = [:]) {
        self.config = config
        self.task = task
        self.extraMinutes = extraMinutes
    }

    public enum Problem: Hashable, Sendable {
        /// The cohort's own config names a different task or revision.
        case taskMismatch
        /// Nothing to debrief: an empty cohort never passes.
        case noCandidates
        /// The cohort's own time box is outside 1 to 10,000 minutes.
        case invalidTimeBox(Int)
        /// The same interviewer's scorecard appears twice for one candidate.
        case duplicateScorecard(candidate: String, interviewer: String)
        case duplicateCandidate(String)
        /// Extra time outside 1 to 600 minutes.
        case invalidAccommodation(candidate: String, minutes: Int)
        case configMismatch(candidate: String, fields: [SessionSetting])
        case invalidLog(candidate: String, problems: [LogProblem])
        case noScorecards(candidate: String)
        case rejectedScorecard(candidate: String, interviewer: String)
    }

    /// The accepted levels for one candidate, per dimension, lowest first.
    public struct Row: Hashable, Sendable {
        public let candidateID: String
        public let levels: [RubricDimension: [Int]]
        public init(candidateID: String, levels: [RubricDimension: [Int]]) {
            self.candidateID = candidateID
            self.levels = levels
        }
    }

    public enum Outcome: Hashable, Sendable {
        /// Every session matched the cohort settings and every scorecard was
        /// accepted. Rows keep the input order: there is no ranking or total.
        case debrief([Row])
        case refused([Problem])
    }

    public func debrief(_ entries: [CohortEntry]) -> Outcome {
        var problems: [Problem] = []
        if config.taskID != task.id || config.taskRevision != task.revision {
            problems.append(.taskMismatch)
        }
        if entries.isEmpty { problems.append(.noCandidates) }
        let boxIsValid = config.timeBoxMinutes >= 1 && config.timeBoxMinutes <= 10_000
        if !boxIsValid { problems.append(.invalidTimeBox(config.timeBoxMinutes)) }
        var seen: Set<String> = []
        var rows: [Row] = []
        for entry in entries {
            let id = entry.log.candidateID
            if !seen.insert(id).inserted { problems.append(.duplicateCandidate(id)) }
            var expected = config
            if let extra = extraMinutes[id] {
                if extra < 1 || extra > 600 {
                    problems.append(.invalidAccommodation(candidate: id, minutes: extra))
                } else if boxIsValid {
                    expected.timeBoxMinutes += extra
                }
            }
            let fields = entry.log.config.differences(from: expected)
            if !fields.isEmpty { problems.append(.configMismatch(candidate: id, fields: fields)) }
            let logProblems = LogValidator.problems(in: entry.log, for: task)
            if !logProblems.isEmpty {
                problems.append(.invalidLog(candidate: id, problems: logProblems))
                continue
            }
            if entry.cards.isEmpty { problems.append(.noScorecards(candidate: id)) }
            var levels: [RubricDimension: [Int]] = [:]
            var interviewers: Set<String> = []
            for card in entry.cards {
                if !interviewers.insert(card.interviewer).inserted {
                    problems.append(.duplicateScorecard(candidate: id, interviewer: card.interviewer))
                    continue
                }
                let report = ScorecardChecker.check(card, log: entry.log, task: task)
                if !report.accepted {
                    problems.append(.rejectedScorecard(candidate: id, interviewer: card.interviewer))
                    continue
                }
                for score in card.scores { levels[score.dimension, default: []].append(score.level) }
            }
            rows.append(Row(candidateID: id, levels: levels.mapValues { $0.sorted() }))
        }
        return problems.isEmpty ? .debrief(rows) : .refused(problems)
    }
}
