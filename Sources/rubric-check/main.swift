import Foundation
import InterviewRubric

// Usage: rubric-check --task task.json --log session.json card.json [card.json ...]
// Exit codes: 0 every scorecard accepted, 1 any rejected, 2 bad arguments or input.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}

/// Splits the arguments into the task file, the log file and the scorecards.
func parse(_ arguments: [String]) -> (task: String, log: String, cards: [String])? {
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
    return (task, log, rest)
}

guard let paths = parse(Array(CommandLine.arguments.dropFirst())) else {
    fail("usage: rubric-check --task task.json --log session.json card.json [card.json ...]")
}

do {
    let task = try RubricFiles.load(InterviewTask.self, at: URL(fileURLWithPath: paths.task))
    let log = try RubricFiles.load(SessionLog.self, at: URL(fileURLWithPath: paths.log))
    let cards = try paths.cards.map { try RubricFiles.load(Scorecard.self, at: URL(fileURLWithPath: $0)) }
    var allAccepted = true
    for card in cards {
        let report = ScorecardChecker.check(card, log: log, task: task)
        ReportText.lines(for: report).forEach { print($0) }
        allAccepted = allAccepted && report.accepted
    }
    exit(allAccepted ? 0 : 1)
} catch {
    fail("rubric-check: \(error)")
}
