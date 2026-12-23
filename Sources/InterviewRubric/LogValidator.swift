import Foundation

/// Why a session log can't be scored. A log with any of these is refused
/// outright: the checker never scores a log it can't trust the shape of.
public enum LogProblem: Hashable, Sendable {
    case noEvents
    case badTimeBox(Int)
    /// The minute is not finite, is negative, or is past the time box.
    case badMinute(event: Int)
    case outOfOrder(event: Int)
    case noSubmission
    case submittedTwice(event: Int)
    case eventAfterSubmission(event: Int)
    /// The log's task ID or revision isn't the task it's checked against.
    case wrongTask
    /// `trapsInSubmission` names a trap the task doesn't have.
    case unknownTrap(String)
    /// A rejection logged before any agent edit: there was nothing to reject.
    case rejectionBeforeAgentEdit(event: Int)
}

public enum LogValidator {
    public static func problems(in log: SessionLog, for task: InterviewTask) -> [LogProblem] {
        var found: [LogProblem] = []
        if log.config.taskID != task.id || log.config.taskRevision != task.revision {
            found.append(.wrongTask)
        }
        let box = log.config.timeBoxMinutes
        if box < 1 { found.append(.badTimeBox(box)) }
        let known = Set(task.traps.map(\.id))
        for trap in log.trapsInSubmission where !known.contains(trap) {
            found.append(.unknownTrap(trap))
        }
        guard !log.events.isEmpty else { return found + [.noEvents] }

        var submission: Int?
        var sawAgentEdit = false
        for (i, event) in log.events.enumerated() {
            switch event.kind {
            case .agentEdit: sawAgentEdit = true
            case .rejected where !sawAgentEdit: found.append(.rejectionBeforeAgentEdit(event: i))
            default: break
            }
            let m = event.minute
            if !m.isFinite || m < 0 || m > Double(box) {
                found.append(.badMinute(event: i))
            }
            if i > 0, m < log.events[i - 1].minute {
                found.append(.outOfOrder(event: i))
            }
            if submission != nil {
                if event.kind == .submitted {
                    found.append(.submittedTwice(event: i))
                } else {
                    found.append(.eventAfterSubmission(event: i))
                }
            } else if event.kind == .submitted {
                submission = i
            }
        }
        if submission == nil { found.append(.noSubmission) }
        return found
    }
}
