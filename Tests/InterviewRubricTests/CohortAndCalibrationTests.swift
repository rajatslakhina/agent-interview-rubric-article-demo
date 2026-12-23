import XCTest
@testable import InterviewRubric

final class CohortTests: XCTestCase {
    typealias F = Fixtures

    func testConfigDifferencesPerField() {
        let base = F.config
        XCTAssertEqual(base.differences(from: base), [])
        var c = base; c.model = "x"
        XCTAssertEqual(c.differences(from: base), [.model])
        c = base; c.effort = "high"
        XCTAssertEqual(c.differences(from: base), [.effort])
        c = base; c.timeBoxMinutes = 60
        XCTAssertEqual(c.differences(from: base), [.timeBoxMinutes])
        c = base; c.taskID = "u"
        XCTAssertEqual(c.differences(from: base), [.taskID])
        c = base; c.taskRevision = "r2"
        XCTAssertEqual(c.differences(from: base), [.taskRevision])
        c = base; c.tools = ["edit", "read"]
        XCTAssertEqual(c.differences(from: base), [], "tool order doesn't matter")
        c.tools = ["read"]
        XCTAssertEqual(c.differences(from: base), [.tools])
        c = base; c.model = "x"; c.tools = []
        XCTAssertEqual(c.differences(from: base), [.model, .tools])
    }

    func testSampleCohortIsRefusedWithEveryReason() throws {
        let task = try F.load(InterviewTask.self, "task.json")
        XCTAssertEqual(try F.load(SessionConfig.self, "cohort-config.json").effort, "medium")
        XCTAssertEqual(try F.load(SessionLog.self, "session-C-117.json").config.effort, "high")
        let cohort = Cohort(config: try F.load(SessionConfig.self, "cohort-config.json"), task: task)
        let result = cohort.debrief([
            CohortEntry(log: try F.load(SessionLog.self, "session-C-104.json"), cards: [
                try F.load(Scorecard.self, "card-C-104-interviewer-A.json"),
                try F.load(Scorecard.self, "card-C-104-interviewer-B.json")
            ]),
            CohortEntry(log: try F.load(SessionLog.self, "session-C-117.json"), cards: [
                try F.load(Scorecard.self, "card-C-117-interviewer-B.json")
            ])
        ])
        XCTAssertEqual(result, .refused([
            .rejectedScorecard(candidate: "C-104", interviewer: "Interviewer A"),
            .configMismatch(candidate: "C-117", fields: [.effort]),
            .rejectedScorecard(candidate: "C-117", interviewer: "Interviewer B")
        ]))
        XCTAssertEqual(ReportText.describe(Cohort.Problem.configMismatch(candidate: "C-117", fields: [.effort])),
                       "C-117 ran with different settings: effort")
    }

    func testDebriefKeepsInputOrderAndSortsLevels() {
        let cohort = Cohort(config: F.config, task: F.task)
        let log1 = F.log([F.prompt], id: "C-2")
        let log2 = F.log([F.prompt], id: "C-1")
        let s = Score(dimension: .scoping, level: 4, cites: [0])
        let result = cohort.debrief([
            CohortEntry(log: log1, cards: [F.fullCard([s], interviewer: "X", id: "C-2"),
                                           F.fullCard([], interviewer: "Y", id: "C-2")]),
            CohortEntry(log: log2, cards: [F.fullCard([], id: "C-1")])
        ])
        guard case .debrief(let rows) = result else { return XCTFail("\(result)") }
        XCTAssertEqual(rows.map(\.candidateID), ["C-2", "C-1"])
        XCTAssertEqual(rows[0].levels[.scoping], [2, 4])
        XCTAssertEqual(rows[1].levels[.verification], [2])
    }

    func testTaskMismatchDuplicateAndMissingCards() {
        var config = F.config
        config.taskRevision = "r9"
        let mismatched = Cohort(config: config, task: F.task)
        guard case .refused(let p1) = mismatched.debrief([]) else { return XCTFail() }
        XCTAssertEqual(p1, [.taskMismatch, .noCandidates])
        config = F.config
        config.taskID = "other"
        guard case .refused(let p0) = Cohort(config: config, task: F.task).debrief([]) else { return XCTFail() }
        XCTAssertEqual(p0, [.taskMismatch, .noCandidates])
        XCTAssertEqual(Cohort(config: F.config, task: F.task).debrief([]), .refused([.noCandidates]))
        let card = F.fullCard([], interviewer: "X")
        XCTAssertEqual(Cohort(config: F.config, task: F.task).debrief([CohortEntry(log: F.log([F.prompt]), cards: [card, card])]),
                       .refused([.duplicateScorecard(candidate: "C-1", interviewer: "X")]))
        XCTAssertEqual(ReportText.describe(Cohort.Problem.duplicateScorecard(candidate: "C-1", interviewer: "X")),
                       "X has more than one scorecard for C-1")

        let cohort = Cohort(config: F.config, task: F.task)
        let log = F.log([F.prompt])
        guard case .refused(let p2) = cohort.debrief([CohortEntry(log: log, cards: []),
                                                       CohortEntry(log: log, cards: [])]) else { return XCTFail() }
        XCTAssertEqual(p2, [.noScorecards(candidate: "C-1"), .duplicateCandidate("C-1"),
                            .noScorecards(candidate: "C-1")])
    }

    func testDeclaredExtraTimeIsTheOnlyAllowedDifference() {
        var longer = F.config
        longer.timeBoxMinutes = 60
        let log = F.log([F.prompt], config: longer)
        let entry = CohortEntry(log: log, cards: [F.fullCard([])])
        XCTAssertEqual(Cohort(config: F.config, task: F.task).debrief([entry]),
                       .refused([.configMismatch(candidate: "C-1", fields: [.timeBoxMinutes])]))
        guard case .debrief = Cohort(config: F.config, task: F.task, extraMinutes: ["C-1": 15]).debrief([entry])
        else { return XCTFail("15 extra minutes on a 45-minute box is 60") }
        XCTAssertEqual(Cohort(config: F.config, task: F.task, extraMinutes: ["C-1": 14]).debrief([entry]),
                       .refused([.configMismatch(candidate: "C-1", fields: [.timeBoxMinutes])]))
        XCTAssertEqual(Cohort(config: F.config, task: F.task, extraMinutes: ["C-9": 15]).debrief([entry]),
                       .refused([.configMismatch(candidate: "C-1", fields: [.timeBoxMinutes])]),
                       "extra time is per candidate")
        var otherModel = longer
        otherModel.model = "other"
        let entry2 = CohortEntry(log: F.log([F.prompt], config: otherModel), cards: [F.fullCard([])])
        XCTAssertEqual(Cohort(config: F.config, task: F.task, extraMinutes: ["C-1": 15]).debrief([entry2]),
                       .refused([.configMismatch(candidate: "C-1", fields: [.model])]))
    }

    func testCohortTimeBoxBounds() {
        func result(box: Int, extra: Int? = nil) -> Cohort.Outcome {
            var c = F.config
            c.timeBoxMinutes = box
            let extraMinutes = extra.map { ["C-1": $0] } ?? [:]
            return Cohort(config: c, task: F.task, extraMinutes: extraMinutes)
                .debrief([CohortEntry(log: SessionLog(candidateID: "C-1", config: c,
                                                      events: [SessionEvent(minute: 0, kind: .submitted)],
                                                      trapsInSubmission: []),
                                      cards: [F.fullCard([])])])
        }
        guard case .debrief = result(box: 1) else { return XCTFail("1 minute is allowed") }
        guard case .debrief = result(box: 10_000) else { return XCTFail("10,000 minutes is allowed") }
        XCTAssertEqual(result(box: 0), .refused([.invalidTimeBox(0), .invalidLog(candidate: "C-1", problems: [.badTimeBox(0)])]))
        guard case .refused(let p) = result(box: 10_001) else { return XCTFail() }
        XCTAssertEqual(p.first, .invalidTimeBox(10_001))
        guard case .refused(let q) = result(box: Int.max, extra: 600) else { return XCTFail("no overflow trap") }
        XCTAssertEqual(q.first, .invalidTimeBox(Int.max))
        XCTAssertEqual(ReportText.describe(Cohort.Problem.invalidTimeBox(0)), "the cohort's time box of 0 minutes is outside 1–10,000")
    }

    func testAccommodationBounds() {
        func result(_ extra: Int, box: Int) -> Cohort.Outcome {
            var c = F.config
            c.timeBoxMinutes = box
            return Cohort(config: F.config, task: F.task, extraMinutes: ["C-1": extra])
                .debrief([CohortEntry(log: F.log([F.prompt], config: c), cards: [F.fullCard([])])])
        }
        guard case .debrief = result(1, box: 46) else { return XCTFail("1 minute is allowed") }
        guard case .debrief = result(600, box: 645) else { return XCTFail("600 minutes is allowed") }
        XCTAssertEqual(result(0, box: 45), .refused([.invalidAccommodation(candidate: "C-1", minutes: 0)]))
        XCTAssertEqual(result(601, box: 45), .refused([.invalidAccommodation(candidate: "C-1", minutes: 601)]))
        XCTAssertEqual(result(Int.max, box: 45), .refused([.invalidAccommodation(candidate: "C-1", minutes: Int.max)]))
    }

    func testInvalidLogSkipsItsCards() {
        var log = F.log([F.prompt])
        log.events.removeLast()
        let cohort = Cohort(config: F.config, task: F.task)
        XCTAssertEqual(cohort.debrief([CohortEntry(log: log, cards: [])]),
                       .refused([.invalidLog(candidate: "C-1", problems: [.noSubmission])]))
    }
}

final class CalibrationTests: XCTestCase {
    typealias F = Fixtures

    func testSampleCalibrationFlagsScopingAndVerification() throws {
        let cards = try ["A", "B", "C"].map { try F.load(Scorecard.self, "card-C-104-interviewer-\($0).json") }
        let found = try Calibration.disagreements(cards)
        XCTAssertEqual(found.map(\.dimension), [.scoping, .verification])
        XCTAssertEqual(found.map(\.lowest), [2, 2])
        XCTAssertEqual(found.map(\.highest), [4, 4])
        XCTAssertEqual(found.first?.levels, ["Interviewer A": 3, "Interviewer B": 2, "Interviewer C": 4])
        XCTAssertEqual(found.last?.levels, ["Interviewer A": 4, "Interviewer B": 3, "Interviewer C": 2])
    }

    func testThresholdBoundary() throws {
        func cards(_ a: Int, _ b: Int) -> [Scorecard] {
            [F.card([Score(dimension: .scoping, level: a, cites: [])], interviewer: "X"),
             F.card([Score(dimension: .scoping, level: b, cites: [])], interviewer: "Y")]
        }
        XCTAssertEqual(try Calibration.disagreements(cards(2, 4)).count, 1, "spread == threshold is flagged")
        XCTAssertEqual(try Calibration.disagreements(cards(3, 4)).count, 0)
        XCTAssertEqual(try Calibration.disagreements(cards(3, 4), threshold: 1).count, 1)
        XCTAssertThrowsError(try Calibration.disagreements(cards(3, 4), threshold: 0)) {
            XCTAssertEqual($0 as? CalibrationError, .thresholdTooSmall(0))
        }
    }

    func testRefusesBadInput() {
        XCTAssertThrowsError(try Calibration.disagreements([])) {
            XCTAssertEqual($0 as? CalibrationError, .noScorecards)
        }
        XCTAssertThrowsError(try Calibration.disagreements([F.card([], id: "B"), F.card([], interviewer: "J", id: "A")])) {
            XCTAssertEqual($0 as? CalibrationError, .mixedCandidates(["A", "B"]))
        }
        XCTAssertThrowsError(try Calibration.disagreements([F.card([]), F.card([])])) {
            XCTAssertEqual($0 as? CalibrationError, .duplicateInterviewer("I"))
        }
        XCTAssertThrowsError(try Calibration.disagreements([F.card([])])) {
            XCTAssertEqual($0 as? CalibrationError, .tooFewScorecards(1))
        }
        for bad in [0, 5] {
            let cards = [F.card([Score(dimension: .scoping, level: 2, cites: [])], interviewer: "X"),
                         F.card([Score(dimension: .scoping, level: bad, cites: [])], interviewer: "Y")]
            XCTAssertThrowsError(try Calibration.disagreements(cards)) {
                XCTAssertEqual($0 as? CalibrationError, .levelOutOfRange(interviewer: "Y", level: bad))
            }
        }
        let edges = [F.card([Score(dimension: .scoping, level: 1, cites: [])], interviewer: "X"),
                     F.card([Score(dimension: .scoping, level: 4, cites: [])], interviewer: "Y")]
        XCTAssertEqual(try Calibration.disagreements(edges).count, 1, "levels 1 and 4 are in range")
    }
}

final class ArgumentTests: XCTestCase {
    func testParse() {
        let full = RubricCheckArguments.parse(["--task", "t.json", "--log", "l.json", "a.json", "b.json"])
        XCTAssertEqual(full, RubricCheckArguments(task: "t.json", log: "l.json", cards: ["a.json", "b.json"]))
        XCTAssertEqual(RubricCheckArguments.parse(["a.json", "--log", "l.json", "--task", "t.json"]),
                       RubricCheckArguments(task: "t.json", log: "l.json", cards: ["a.json"]), "flags anywhere")
        XCTAssertNil(RubricCheckArguments.parse(["--task", "t.json", "--log", "l.json"]), "no scorecards")
        XCTAssertNil(RubricCheckArguments.parse(["a.json", "--log", "l.json", "--task"]), "--task without a value")
        XCTAssertNil(RubricCheckArguments.parse(["--task", "t.json", "a.json"]), "no --log")
    }
}

final class FileTests: XCTestCase {
    typealias F = Fixtures

    func testEventJSONShapes() throws {
        let submitted = try JSONEncoder().encode(EventKind.submitted)
        XCTAssertEqual(String(decoding: submitted, as: UTF8.self), #"{"submitted":{}}"#)
        let check = try RubricFiles.decode(EventKind.self, from: Data(#"{"check":{"kind":"test","passed":false}}"#.utf8),
                                           name: "x")
        XCTAssertEqual(check, .check(kind: .test, passed: false))
    }

    func testEveryEventKindRoundTrips() throws {
        let all: [EventKind] = [.prompt(text: "p"), .agentEdit(files: ["a"]), .candidateEdit(files: ["b"]),
                                .check(kind: .sanitizer, passed: true), .rejected(note: "r"),
                                .flagged(issue: "race"), .explained(text: "e"), .submitted]
        for kind in all {
            let back = try JSONDecoder().decode(EventKind.self, from: JSONEncoder().encode(kind))
            XCTAssertEqual(back, kind)
        }
    }

    func testNoteMayBeOmittedButCitesMayNot() throws {
        let score = try RubricFiles.decode(Score.self, from: Data(#"{"dimension":"scoping","level":3,"cites":[0]}"#.utf8), name: "s")
        XCTAssertEqual(score, Score(dimension: .scoping, level: 3, cites: [0], note: ""))
        let noted = try RubricFiles.decode(Score.self, from: Data(#"{"dimension":"scoping","level":2,"cites":[],"note":"n"}"#.utf8), name: "s")
        XCTAssertEqual(noted.note, "n")
        XCTAssertThrowsError(try RubricFiles.decode(Score.self, from: Data(#"{"dimension":"scoping","level":3}"#.utf8), name: "s"))
        let back = try JSONDecoder().decode(Score.self, from: JSONEncoder().encode(noted))
        XCTAssertEqual(back, noted)
    }

    func testEmptyAndInvalidFilesAreErrors() {
        XCTAssertThrowsError(try RubricFiles.decode(Scorecard.self, from: Data(), name: "e.json")) {
            XCTAssertEqual($0 as? LoadError, .emptyFile("e.json"))
        }
        XCTAssertThrowsError(try RubricFiles.decode(Scorecard.self, from: Data("nope".utf8), name: "b.json")) {
            guard case .invalidJSON("b.json", _)? = $0 as? LoadError else { return XCTFail("\($0)") }
        }
    }

    func testEveryExampleFileDecodes() throws {
        _ = try F.load(InterviewTask.self, "task.json")
        _ = try F.load(SessionConfig.self, "cohort-config.json")
        for name in ["session-C-104.json", "session-C-117.json"] { _ = try F.load(SessionLog.self, name) }
        for name in ["card-C-104-interviewer-A.json", "card-C-104-interviewer-B.json",
                     "card-C-104-interviewer-C.json", "card-C-117-interviewer-B.json"] {
            _ = try F.load(Scorecard.self, name)
        }
    }
}
