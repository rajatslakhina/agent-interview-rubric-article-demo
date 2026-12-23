import Foundation

/// Why the cited events stop short of level 4.
public enum Shortfall: Hashable, Sendable {
    case noPlanBeforeFirstEdit
    case noEdits
    case noCheckAfterAnEdit
    /// Event index of the last edit.
    case noPassingCheckAfterLastEdit(lastEdit: Int)
    case trapInSubmission([String])
    case noTrapFlagOrRejection
    case notEveryTrapFlagged(missing: [String])
    /// Level 4 needs every trap flagged, so a task without traps can't reach it.
    case noTrapsInTask
    case noExplanation
    case noExplanationAfterLastEdit(lastEdit: Int)
}

/// The least evidence each level needs. It never raises a score and never
/// judges how good the work was: it only says how high the events an
/// interviewer cited can carry a score.
///
/// Levels 1 and 2 need a written note; citations are optional. Above that:
///
/// | Dimension    | Level 3 needs a cited…                      | Level 4 needs a cited…                |
/// |--------------|---------------------------------------------|---------------------------------------|
/// | scoping      | prompt or explanation before the first edit | (same as level 3)                     |
/// | verification | check after an edit                         | passing check after the last edit     |
/// | judgment     | trap flag, or rejection of an agent change  | flag of every trap in the task        |
/// | explanation  | explanation                                 | explanation after the last edit       |
///
/// Judgment is capped at 2 when any trap is still in the submitted code,
/// however many flags were cited. Verification is capped at 2 when the
/// session had no edits. "Edit" means an agent edit or a candidate edit.
/// Any passing check counts toward 4, even a build that can't catch the
/// trap, and whoever started it: the candidate or the agent. A flag counts
/// only when its issue is one of the task's trap IDs.
public enum EvidenceFloor {
    /// The highest level (2, 3 or 4) the cited events support, and why it
    /// isn't 4 (nil when it is). Citations outside the log are ignored here;
    /// the checker reports them.
    public static func assess(_ dimension: RubricDimension, cites: [Int],
                              log: SessionLog, task: InterviewTask) -> (level: Int, shortfall: Shortfall?) {
        let events = log.events
        let cited = Set(cites).filter { $0 >= 0 && $0 < events.count }.sorted()
        let edits = events.indices.filter { events[$0].kind.isEdit }
        let firstEdit = edits.first
        let lastEdit = edits.last

        switch dimension {
        case .scoping:
            let planned = cited.contains { i in
                isPromptOrExplanation(events[i].kind) && (firstEdit.map { i < $0 } ?? true)
            }
            return planned ? (4, nil) : (2, .noPlanBeforeFirstEdit)

        case .verification:
            guard let first = firstEdit, let last = lastEdit else { return (2, .noEdits) }
            let checksAfterAnEdit = cited.filter { i in
                if case .check = events[i].kind { return i > first }
                return false
            }
            guard !checksAfterAnEdit.isEmpty else { return (2, .noCheckAfterAnEdit) }
            let passedAfterLast = checksAfterAnEdit.contains { i in
                if case .check(_, let passed) = events[i].kind { return passed && i > last }
                return false
            }
            return passedAfterLast ? (4, nil) : (3, .noPassingCheckAfterLastEdit(lastEdit: last))

        case .judgment:
            guard log.trapsInSubmission.isEmpty else { return (2, .trapInSubmission(log.trapsInSubmission)) }
            let trapIDs = Set(task.traps.map(\.id))
            let flagged = Set(cited.compactMap { i -> String? in
                if case .flagged(let issue) = events[i].kind, trapIDs.contains(issue) { return issue }
                return nil
            })
            let rejected = cited.contains { i in
                if case .rejected = events[i].kind { return true }
                return false
            }
            guard !flagged.isEmpty || rejected else { return (2, .noTrapFlagOrRejection) }
            guard !trapIDs.isEmpty else { return (3, .noTrapsInTask) }
            let missing = trapIDs.subtracting(flagged).sorted()
            return missing.isEmpty ? (4, nil) : (3, .notEveryTrapFlagged(missing: missing))

        case .explanation:
            let explanations = cited.filter { i in
                if case .explained = events[i].kind { return true }
                return false
            }
            guard !explanations.isEmpty else { return (2, .noExplanation) }
            guard let last = lastEdit else { return (4, nil) }
            return explanations.contains { $0 > last } ? (4, nil) : (3, .noExplanationAfterLastEdit(lastEdit: last))
        }
    }

    /// The highest level (2, 3 or 4) the cited events support.
    public static func supportedLevel(for dimension: RubricDimension, cites: [Int],
                                      log: SessionLog, task: InterviewTask) -> Int {
        assess(dimension, cites: cites, log: log, task: task).level
    }

    private static func isPromptOrExplanation(_ kind: EventKind) -> Bool {
        switch kind {
        case .prompt, .explained: return true
        default: return false
        }
    }
}
