import Foundation

/// The files `rubric-check` was given: `--task task.json --log session.json card.json [card.json ...]`.
public struct RubricCheckArguments: Hashable, Sendable {
    public let task: String
    public let log: String
    public let cards: [String]

    public init(task: String, log: String, cards: [String]) {
        self.task = task
        self.log = log
        self.cards = cards
    }

    /// Nil when `--task` or `--log` is missing or has no value, or when no
    /// scorecard file is given. The flags can appear anywhere.
    public static func parse(_ arguments: [String]) -> RubricCheckArguments? {
        var rest = arguments
        var task: String?
        var log: String?
        for flag in ["--task", "--log"] {
            guard let i = rest.firstIndex(of: flag), i + 1 < rest.count else { return nil }
            let path = rest[i + 1]
            rest.removeSubrange(i...(i + 1))
            if flag == "--task" { task = path } else { log = path }
        }
        guard let task, let log, !rest.isEmpty else { return nil }
        return RubricCheckArguments(task: task, log: log, cards: rest)
    }
}
