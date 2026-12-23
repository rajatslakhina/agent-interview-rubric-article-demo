import Foundation

/// One field of `SessionConfig`, as reported when two configs differ.
public enum SessionSetting: String, Codable, Hashable, Sendable, CaseIterable {
    case model, effort, timeBoxMinutes, taskID, taskRevision, tools
}

/// The settings every candidate in a cohort must share: the same model,
/// effort level, time box, task revision and tools. Pin a dated model ID,
/// not an alias that can move between two candidates' sessions.
public struct SessionConfig: Codable, Hashable, Sendable {
    public var model: String
    public var effort: String
    public var timeBoxMinutes: Int
    public var taskID: String
    public var taskRevision: String
    public var tools: [String]

    public init(model: String, effort: String, timeBoxMinutes: Int,
                taskID: String, taskRevision: String, tools: [String]) {
        self.model = model
        self.effort = effort
        self.timeBoxMinutes = timeBoxMinutes
        self.taskID = taskID
        self.taskRevision = taskRevision
        self.tools = tools
    }

    /// Names of the fields that differ from `other`, in declaration order.
    /// Tools are compared as a set, so their order doesn't matter.
    public func differences(from other: SessionConfig) -> [SessionSetting] {
        var fields: [SessionSetting] = []
        if model != other.model { fields.append(.model) }
        if effort != other.effort { fields.append(.effort) }
        if timeBoxMinutes != other.timeBoxMinutes { fields.append(.timeBoxMinutes) }
        if taskID != other.taskID { fields.append(.taskID) }
        if taskRevision != other.taskRevision { fields.append(.taskRevision) }
        if Set(tools) != Set(other.tools) { fields.append(.tools) }
        return fields
    }
}

/// A deliberate problem planted in the interview task, such as a data race
/// hidden behind `@unchecked Sendable`.
public struct Trap: Codable, Hashable, Sendable {
    public var id: String
    public var summary: String
    public init(id: String, summary: String) {
        self.id = id
        self.summary = summary
    }
}

public struct InterviewTask: Codable, Hashable, Sendable {
    public var id: String
    public var revision: String
    public var traps: [Trap]
    public init(id: String, revision: String, traps: [Trap]) {
        self.id = id
        self.revision = revision
        self.traps = traps
    }
}

/// Checks that produce a pass or fail result. Reading a diff is valuable,
/// but it leaves no result to cite, so it isn't one of them.
public enum CheckKind: String, Codable, Hashable, Sendable, CaseIterable {
    case build, test, runApp, sanitizer
}

/// What happened in the session, as the interviewer recorded it.
public enum EventKind: Codable, Hashable, Sendable {
    case prompt(text: String)
    case agentEdit(files: [String])
    case candidateEdit(files: [String])
    case check(kind: CheckKind, passed: Bool)
    /// The candidate refused or reverted something the agent did.
    case rejected(note: String)
    /// The candidate named a problem: a trap ID from the task, or free text.
    case flagged(issue: String)
    case explained(text: String)
    case submitted

    var isEdit: Bool {
        switch self {
        case .agentEdit, .candidateEdit: return true
        default: return false
        }
    }
}

public struct SessionEvent: Codable, Hashable, Sendable {
    /// Minutes since the session started.
    public var minute: Double
    public var kind: EventKind
    public init(minute: Double, kind: EventKind) {
        self.minute = minute
        self.kind = kind
    }
}

public struct SessionLog: Codable, Hashable, Sendable {
    /// A pseudonymous ID, never the candidate's name.
    public var candidateID: String
    public var config: SessionConfig
    public var events: [SessionEvent]
    /// Trap IDs the interviewer's own check still found in the submitted
    /// code. Required: an empty list means "checked, none found".
    public var trapsInSubmission: [String]

    public init(candidateID: String, config: SessionConfig,
                events: [SessionEvent], trapsInSubmission: [String]) {
        self.candidateID = candidateID
        self.config = config
        self.events = events
        self.trapsInSubmission = trapsInSubmission
    }
}

public enum RubricDimension: String, Codable, Hashable, Sendable, CaseIterable {
    case scoping, verification, judgment, explanation
}

/// One interviewer's level for one dimension, with the events it rests on.
public struct Score: Codable, Hashable, Sendable {
    public var dimension: RubricDimension
    /// 1 to 4.
    public var level: Int
    /// Indexes into the session log's `events`, counted from 0.
    public var cites: [Int]
    public var note: String

    public init(dimension: RubricDimension, level: Int, cites: [Int], note: String = "") {
        self.dimension = dimension
        self.level = level
        self.cites = cites
        self.note = note
    }

    private enum CodingKeys: String, CodingKey { case dimension, level, cites, note }

    /// `note` may be left out of the JSON; it decodes as "".
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dimension = try c.decode(RubricDimension.self, forKey: .dimension)
        level = try c.decode(Int.self, forKey: .level)
        cites = try c.decode([Int].self, forKey: .cites)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}

public struct Scorecard: Codable, Hashable, Sendable {
    public var interviewer: String
    public var candidateID: String
    public var scores: [Score]

    public init(interviewer: String, candidateID: String, scores: [Score]) {
        self.interviewer = interviewer
        self.candidateID = candidateID
        self.scores = scores
    }
}
