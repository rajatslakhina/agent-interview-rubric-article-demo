import Foundation

/// The wording shared by the command-line checker and the demo app, so the
/// two never describe the same problem differently.
public enum ReportText {
    public static func describe(_ problem: ScoreProblem) -> String {
        switch problem {
        case .levelOutOfRange(let level):
            return "level \(level) is outside 1–4"
        case .citesMissingEvent(let i):
            return "cites event \(i), which isn't in the log"
        case .unsupported(let claimed, let supported, let shortfall):
            return "claims \(claimed), but the cited events support at most \(supported): " + describe(shortfall)
        case .noteRequired:
            return "levels 1 and 2 need a written note"
        }
    }

    public static func describe(_ shortfall: Shortfall) -> String {
        switch shortfall {
        case .noPlanBeforeFirstEdit: return "no cited prompt or explanation before the first edit"
        case .noEdits: return "the session has no edits to verify"
        case .noCheckAfterAnEdit: return "no cited check after an edit"
        case .noPassingCheckAfterLastEdit(let i): return "no cited passing check after the last edit (event \(i))"
        case .trapInSubmission(let ids): return "still in the submitted code: " + ids.joined(separator: ", ")
        case .noTrapFlagOrRejection: return "no cited trap flag or rejection of an agent change"
        case .notEveryTrapFlagged(let ids): return "traps not flagged: " + ids.joined(separator: ", ")
        case .noTrapsInTask: return "the task has no traps, so judgment can't reach 4"
        case .noExplanation: return "no cited explanation"
        case .noExplanationAfterLastEdit(let i): return "no cited explanation after the last edit (event \(i))"
        }
    }

    public static func describe(_ problem: CardProblem) -> String {
        switch problem {
        case .wrongCandidate(let card, let log):
            return "scorecard is for \(card), but the log is for \(log)"
        case .invalidLog(let problems):
            return "the session log can't be scored: " + problems.map(describe).joined(separator: "; ")
        case .missingDimension(let d):
            return "no score for \(d.rawValue)"
        case .duplicateDimension(let d):
            return "more than one score for \(d.rawValue)"
        }
    }

    public static func describe(_ problem: LogProblem) -> String {
        switch problem {
        case .noEvents: return "no events"
        case .badTimeBox(let m): return "time box of \(m) minutes"
        case .badMinute(let i): return "event \(i) has a minute outside the time box"
        case .outOfOrder(let i): return "event \(i) is earlier than the event before it"
        case .noSubmission: return "no submission"
        case .submittedTwice(let i): return "event \(i) is a second submission"
        case .eventAfterSubmission(let i): return "event \(i) comes after the submission"
        case .wrongTask: return "the log is for a different task or task revision"
        case .unknownTrap(let id): return "trap \"\(id)\" isn't in the task"
        case .rejectionBeforeAgentEdit(let i): return "event \(i) rejects an agent change before the agent edited anything"
        }
    }

    public static func describe(_ problem: Cohort.Problem) -> String {
        switch problem {
        case .taskMismatch:
            return "the cohort settings name a different task or revision"
        case .noCandidates:
            return "no candidates to debrief"
        case .invalidTimeBox(let minutes):
            return "the cohort's time box of \(minutes) minutes is outside 1–10,000"
        case .duplicateScorecard(let id, let interviewer):
            return "\(interviewer) has more than one scorecard for \(id)"
        case .duplicateCandidate(let id):
            return "\(id) appears twice"
        case .invalidAccommodation(let id, let minutes):
            return "\(id)'s extra time of \(minutes) minutes is outside 1–600"
        case .configMismatch(let id, let fields):
            return "\(id) ran with different settings: " + fields.map(\.rawValue).joined(separator: ", ")
        case .invalidLog(let id, let problems):
            return "\(id)'s log can't be scored: " + problems.map(describe).joined(separator: "; ")
        case .noScorecards(let id):
            return "\(id) has no scorecards"
        case .rejectedScorecard(let id, let interviewer):
            return "\(interviewer)'s scorecard for \(id) was rejected"
        }
    }

    /// One line per score, plus card-level problems, for a terminal.
    public static func lines(for report: CardReport) -> [String] {
        var out = ["\(report.interviewer) → \(report.candidateID): "
                   + (report.accepted ? "accepted" : "rejected")]
        out += report.cardProblems.map { "  card: " + describe($0) }
        for result in report.scores {
            let s = result.score
            let status = result.problems.isEmpty ? "ok" : result.problems.map(describe).joined(separator: "; ")
            out.append("  \(s.dimension.rawValue) \(s.level) (cites \(s.cites)): \(status)")
        }
        return out
    }
}
