import Foundation
import InterviewRubric

// Usage: rubric-check --task task.json --log session.json card.json [card.json ...]
// Exit codes: 0 every scorecard accepted, 1 any rejected, 2 bad arguments or input.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}

guard let paths = RubricCheckArguments.parse(Array(CommandLine.arguments.dropFirst())) else {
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
