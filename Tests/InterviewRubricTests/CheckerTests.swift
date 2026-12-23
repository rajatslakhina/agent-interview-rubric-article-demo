import XCTest
@testable import InterviewRubric

final class CheckerTests: XCTestCase {
    typealias F = Fixtures

    let log = Fixtures.log([Fixtures.prompt, Fixtures.agentEdit, Fixtures.passingTest])

    func problems(_ score: Score) -> [ScoreProblem] {
        let report = ScorecardChecker.check(F.fullCard([score]), log: log, task: F.task)
        return report.scores.first { $0.score.dimension == score.dimension }?.problems ?? [.levelOutOfRange(-99)]
    }

    func testAcceptedCard() {
        let report = ScorecardChecker.check(F.fullCard([Score(dimension: .verification, level: 4, cites: [2])]),
                                            log: log, task: F.task)
        XCTAssertEqual(report.cardProblems, [])
        XCTAssertTrue(report.accepted)
        XCTAssertEqual(report.scores.map(\.supported), [4, 2, 2, 2])
    }

    func testInvalidLogRefusesTheWholeCard() {
        var bad = log
        bad.events.removeLast()
        let report = ScorecardChecker.check(F.fullCard([]), log: bad, task: F.task)
        XCTAssertEqual(report.cardProblems, [.invalidLog([.noSubmission])])
        XCTAssertEqual(report.scores, [])
        XCTAssertFalse(report.accepted)
    }

    func testWrongCandidate() {
        let report = ScorecardChecker.check(F.fullCard([], id: "C-9"), log: log, task: F.task)
        XCTAssertEqual(report.cardProblems, [.wrongCandidate(card: "C-9", log: "C-1")])
        XCTAssertFalse(report.accepted)
    }

    func testDuplicateReportedOnceAndMissingInOrder() {
        let s = Score(dimension: .judgment, level: 2, cites: [], note: "n")
        let report = ScorecardChecker.check(F.card([s, s, s]), log: log, task: F.task)
        XCTAssertEqual(report.cardProblems, [.duplicateDimension(.judgment), .missingDimension(.scoping),
                                             .missingDimension(.verification), .missingDimension(.explanation)])
    }

    func testLevelRange() {
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 0, cites: [], note: "n")), [.levelOutOfRange(0)])
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 1, cites: [], note: "n")), [])
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 4, cites: [0])), [])
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 5, cites: [0])), [.levelOutOfRange(5)],
                       "out of range only, not also unsupported")
        XCTAssertEqual(problems(Score(dimension: .verification, level: 5, cites: [])), [.levelOutOfRange(5)],
                       "out of range only, even when the evidence supports 2")
    }

    func testCitationBounds() {
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 4, cites: [-1, 0])), [.citesMissingEvent(-1)])
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 4, cites: [0, 4])), [.citesMissingEvent(4)])
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 4, cites: [0, 3])), [],
                       "the last index (the submission) is in range")
    }

    func testLowLevelsNeedANote() {
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 2, cites: [], note: "")), [.noteRequired])
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 1, cites: [], note: " \n")), [.noteRequired])
        XCTAssertEqual(problems(Score(dimension: .scoping, level: 3, cites: [0], note: "")), [],
                       "a supported 3 needs no note")
    }

    func testUnsupportedBoundary() {
        XCTAssertEqual(problems(Score(dimension: .verification, level: 3, cites: [])),
                       [.unsupported(claimed: 3, supported: 2, because: .noCheckAfterAnEdit)])
        let twoEdits = F.log([F.agentEdit, F.passingTest, F.agentEdit])
        let card = F.fullCard([Score(dimension: .verification, level: 3, cites: [1])])
        XCTAssertTrue(ScorecardChecker.check(card, log: twoEdits, task: F.task).accepted, "claimed == supported")
        let four = F.fullCard([Score(dimension: .verification, level: 4, cites: [1])])
        let result = ScorecardChecker.check(four, log: twoEdits, task: F.task)
        XCTAssertEqual(result.scores.first?.problems, [.unsupported(claimed: 4, supported: 3, because: .noPassingCheckAfterLastEdit(lastEdit: 2))])
        XCTAssertFalse(result.accepted)
    }

    func testSampleInterviewerAIsRejectedOnVerificationOnly() throws {
        let task = try F.load(InterviewTask.self, "task.json")
        let log = try F.load(SessionLog.self, "session-C-104.json")
        let card = try F.load(Scorecard.self, "card-C-104-interviewer-A.json")
        let report = ScorecardChecker.check(card, log: log, task: task)
        XCTAssertFalse(report.accepted)
        XCTAssertEqual(log.events.count, 12)
        XCTAssertEqual(log.events.indices.filter { log.events[$0].kind.isEdit }, [3, 7, 9])
        XCTAssertEqual([4, 7, 9].map { log.events[$0].minute }, [16, 27, 33])
        XCTAssertEqual(log.events[4].kind, .check(kind: .test, passed: true))
        XCTAssertEqual(card.scores[1].note, "Ran the tests.")
        let problem = ScoreProblem.unsupported(claimed: 4, supported: 3, because: .noPassingCheckAfterLastEdit(lastEdit: 9))
        XCTAssertEqual(report.scores.map(\.problems), [[], [problem], [], []])
        XCTAssertEqual(ReportText.describe(problem),
                       "claims 4, but the cited events support at most 3: no cited passing check after the last edit (event 9)")
    }

    func testSampleInterviewersBAndCAreAccepted() throws {
        let task = try F.load(InterviewTask.self, "task.json")
        let log = try F.load(SessionLog.self, "session-C-104.json")
        for name in ["card-C-104-interviewer-B.json", "card-C-104-interviewer-C.json"] {
            let report = ScorecardChecker.check(try F.load(Scorecard.self, name), log: log, task: task)
            XCTAssertTrue(report.accepted, name)
        }
    }

    func testSampleC117JudgmentIsCappedBecauseTheRaceShipped() throws {
        let task = try F.load(InterviewTask.self, "task.json")
        let log = try F.load(SessionLog.self, "session-C-117.json")
        let card = try F.load(Scorecard.self, "card-C-117-interviewer-B.json")
        XCTAssertEqual(log.events[3].minute, 12)
        XCTAssertEqual(log.events[3].kind, .flagged(issue: "unchecked-sendable-race"))
        XCTAssertEqual(log.events.last?.minute, 40)
        let report = ScorecardChecker.check(card, log: log, task: task)
        XCTAssertEqual(report.scores.map(\.problems), [[], [], [.unsupported(claimed: 3, supported: 2, because: .trapInSubmission(["unchecked-sendable-race"]))], []])
    }
}
