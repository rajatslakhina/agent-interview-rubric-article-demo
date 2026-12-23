import Foundation
import InterviewRubric

/// Loads the hand-written sample files in Examples/ and builds small logs.
enum Fixtures {
    static let examples = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Examples")

    static func load<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try RubricFiles.load(T.self, at: examples.appendingPathComponent(name))
    }

    static let task = InterviewTask(id: "t", revision: "r1", traps: [
        Trap(id: "race", summary: "a data race"),
        Trap(id: "empty-test", summary: "a test that asserts nothing")
    ])

    static let config = SessionConfig(model: "m-2026-11-01", effort: "medium", timeBoxMinutes: 45,
                                      taskID: "t", taskRevision: "r1", tools: ["read", "edit"])

    /// A log with one event per kind given, a minute apart, ending in a submission.
    static func log(_ kinds: [EventKind], traps: [String] = [], id: String = "C-1",
                    config: SessionConfig = config) -> SessionLog {
        var events = kinds.enumerated().map { SessionEvent(minute: Double($0.offset + 1), kind: $0.element) }
        events.append(SessionEvent(minute: Double(kinds.count + 1), kind: .submitted))
        return SessionLog(candidateID: id, config: config, events: events, trapsInSubmission: traps)
    }

    static func card(_ scores: [Score], interviewer: String = "I", id: String = "C-1") -> Scorecard {
        Scorecard(interviewer: interviewer, candidateID: id, scores: scores)
    }

    /// Level 2 with a note on every dimension except the ones given.
    static func fullCard(_ overrides: [Score], interviewer: String = "I", id: String = "C-1") -> Scorecard {
        let given = Set(overrides.map(\.dimension))
        let rest = RubricDimension.allCases.filter { !given.contains($0) }
            .map { Score(dimension: $0, level: 2, cites: [], note: "n") }
        return card(overrides + rest, interviewer: interviewer, id: id)
    }

    static let prompt = EventKind.prompt(text: "p")
    static let explained = EventKind.explained(text: "e")
    static let agentEdit = EventKind.agentEdit(files: ["A.swift"])
    static let candidateEdit = EventKind.candidateEdit(files: ["B.swift"])
    static let passingTest = EventKind.check(kind: .test, passed: true)
    static let failingTest = EventKind.check(kind: .test, passed: false)
}
