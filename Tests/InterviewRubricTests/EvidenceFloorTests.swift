import XCTest
@testable import InterviewRubric

final class EvidenceFloorTests: XCTestCase {
    typealias F = Fixtures

    func level(_ d: RubricDimension, _ cites: [Int], _ log: SessionLog, task: InterviewTask = Fixtures.task) -> Int {
        EvidenceFloor.supportedLevel(for: d, cites: cites, log: log, task: task)
    }

    // MARK: scoping

    func testScopingNeedsPromptOrExplanationBeforeFirstEdit() {
        let log = F.log([F.prompt, F.explained, F.agentEdit, F.prompt, F.explained])
        XCTAssertEqual(level(.scoping, [0], log), 4)
        XCTAssertEqual(level(.scoping, [1], log), 4)
        XCTAssertEqual(level(.scoping, [3], log), 2, "a prompt after the first edit isn't scoping")
        XCTAssertEqual(level(.scoping, [4], log), 2)
        XCTAssertEqual(level(.scoping, [], log), 2)
    }

    func testScopingCountsCandidateEditsAsEdits() {
        let log = F.log([F.candidateEdit, F.prompt])
        XCTAssertEqual(level(.scoping, [1], log), 2)
    }

    func testScopingWithoutEditsAcceptsAnyPrompt() {
        XCTAssertEqual(level(.scoping, [0], F.log([F.prompt])), 4)
    }

    func testScopingIgnoresOtherKindsBeforeTheEdit() {
        let log = F.log([F.passingTest, .flagged(issue: "race"), .rejected(note: "r"), F.agentEdit])
        XCTAssertEqual(level(.scoping, [0, 1, 2], log), 2)
    }

    // MARK: verification

    func testVerificationLevels() {
        // 0 test, 1 edit, 2 failing test, 3 edit, 4 failing test, 5 passing test
        let log = F.log([F.passingTest, F.agentEdit, F.failingTest, F.candidateEdit, F.failingTest, F.passingTest])
        XCTAssertEqual(level(.verification, [0], log), 2, "a check before any edit verifies nothing")
        XCTAssertEqual(level(.verification, [2], log), 3, "after an edit, but not the last one")
        XCTAssertEqual(level(.verification, [4], log), 3, "after the last edit, but failing")
        XCTAssertEqual(level(.verification, [5], log), 4)
        XCTAssertEqual(level(.verification, [2, 5], log), 4)
        XCTAssertEqual(level(.verification, [], log), 2, "the check must be cited")
    }

    func testVerificationPassingCheckBetweenEditsIsLevelThree() {
        let log = F.log([F.agentEdit, F.passingTest, F.agentEdit])
        XCTAssertEqual(level(.verification, [1], log), 3)
    }

    func testVerificationWithoutEditsCapsAtTwo() {
        XCTAssertEqual(level(.verification, [0], F.log([F.passingTest])), 2)
    }

    func testVerificationIgnoresNonCheckCitations() {
        let log = F.log([F.agentEdit, F.explained])
        XCTAssertEqual(level(.verification, [1], log), 2)
    }

    // MARK: judgment

    func testJudgmentLevels() {
        let log = F.log([.flagged(issue: "race"), .flagged(issue: "empty-test"), .flagged(issue: "style")])
        XCTAssertEqual(level(.judgment, [2], log), 2, "a flag that isn't a task trap")
        XCTAssertEqual(level(.judgment, [0], log), 3, "one of two traps")
        XCTAssertEqual(level(.judgment, [0, 1], log), 4, "every trap")
        XCTAssertEqual(level(.judgment, [0, 0], log), 3, "citing one flag twice")
    }

    func testACitedRejectionSupportsJudgmentThreeButNotFour() {
        let log = F.log([.rejected(note: "reverted a Task.detached"), .flagged(issue: "race"), .flagged(issue: "empty-test")])
        XCTAssertEqual(level(.judgment, [0], log), 3)
        XCTAssertEqual(level(.judgment, [0, 1], log), 3)
        XCTAssertEqual(level(.judgment, [0, 1, 2], log), 4)
        XCTAssertEqual(level(.judgment, [0], F.log([.rejected(note: "r")], traps: ["race"])), 2,
                       "a shipped trap still caps judgment at 2")
        XCTAssertEqual(level(.judgment, [1], F.log([F.explained, .rejected(note: "r")])), 3)
        XCTAssertEqual(level(.judgment, [0], F.log([F.explained, .rejected(note: "r")])), 2,
                       "an explanation isn't a rejection")
    }

    func testAnAgentFixedTrapStillCountsWhenTheCandidateNamesIt() {
        let oneTrap = InterviewTask(id: "t", revision: "r1", traps: [Trap(id: "race", summary: "a data race")])
        let log = F.log([F.agentEdit, .flagged(issue: "race")])
        XCTAssertEqual(EvidenceFloor.assess(.judgment, cites: [1], log: log, task: oneTrap).level, 4)
        XCTAssertEqual(EvidenceFloor.assess(.judgment, cites: [], log: log, task: oneTrap).level, 2,
                       "without the flag it stays at 2")
    }

    func testJudgmentCapsAtTwoWhenATrapShipped() {
        let log = F.log([.flagged(issue: "race"), .flagged(issue: "empty-test")], traps: ["empty-test"])
        XCTAssertEqual(level(.judgment, [0, 1], log), 2)
    }

    func testJudgmentNeedsATrapInTheTask() {
        let noTraps = InterviewTask(id: "t", revision: "r1", traps: [])
        XCTAssertEqual(level(.judgment, [0], F.log([.flagged(issue: "race")]), task: noTraps), 2)
        let rejection = F.log([.rejected(note: "r")])
        XCTAssertEqual(EvidenceFloor.assess(.judgment, cites: [0], log: rejection, task: noTraps).level, 3)
        XCTAssertEqual(EvidenceFloor.assess(.judgment, cites: [0], log: rejection, task: noTraps).shortfall, .noTrapsInTask)
    }

    // MARK: explanation

    func testExplanationLevels() {
        let log = F.log([F.explained, F.agentEdit, F.explained])
        XCTAssertEqual(level(.explanation, [], log), 2)
        XCTAssertEqual(level(.explanation, [0], log), 3, "before the last edit")
        XCTAssertEqual(level(.explanation, [2], log), 4, "after the last edit")
        XCTAssertEqual(level(.explanation, [1], log), 2, "an edit isn't an explanation")
    }

    func testExplanationWithoutEditsIsLevelFour() {
        XCTAssertEqual(level(.explanation, [0], F.log([F.explained])), 4)
    }

    func testOutOfRangeCitationsAreIgnored() {
        let log = F.log([F.prompt, F.agentEdit])
        XCTAssertEqual(level(.scoping, [-1, 99], log), 2)
        XCTAssertEqual(level(.scoping, [-1, 0, 99], log), 4)
        for d in RubricDimension.allCases {
            XCTAssertEqual(level(d, [log.events.count], log), 2, "the index one past the end is out of range")
        }
    }
}

final class ShortfallTests: XCTestCase {
    typealias F = Fixtures

    func shortfall(_ d: RubricDimension, _ cites: [Int], _ log: SessionLog) -> Shortfall? {
        EvidenceFloor.assess(d, cites: cites, log: log, task: F.task).shortfall
    }

    func testEveryShortfall() {
        let log = F.log([F.explained, F.agentEdit, F.failingTest, .flagged(issue: "race"), F.agentEdit, F.explained])
        XCTAssertNil(shortfall(.scoping, [0], log))
        XCTAssertEqual(shortfall(.scoping, [5], log), .noPlanBeforeFirstEdit)
        XCTAssertEqual(shortfall(.verification, [], log), .noCheckAfterAnEdit)
        XCTAssertEqual(shortfall(.verification, [2], log), .noPassingCheckAfterLastEdit(lastEdit: 4))
        XCTAssertEqual(shortfall(.verification, [0], F.log([F.passingTest])), .noEdits)
        XCTAssertEqual(shortfall(.judgment, [], log), .noTrapFlagOrRejection)
        XCTAssertEqual(shortfall(.judgment, [3], log), .notEveryTrapFlagged(missing: ["empty-test"]))
        XCTAssertEqual(shortfall(.judgment, [3], F.log([.flagged(issue: "race")], traps: ["race"])),
                       .trapInSubmission(["race"]))
        XCTAssertEqual(shortfall(.explanation, [], log), .noExplanation)
        XCTAssertEqual(shortfall(.explanation, [0], log), .noExplanationAfterLastEdit(lastEdit: 4))
        XCTAssertNil(shortfall(.explanation, [5], log))
    }

    func testAPassingLevelThreeHasNoProblemEvenWithAShortfall() {
        let log = F.log([F.agentEdit, F.passingTest, F.agentEdit])
        let card = F.fullCard([Score(dimension: .verification, level: 3, cites: [1])])
        let report = ScorecardChecker.check(card, log: log, task: F.task)
        XCTAssertEqual(report.scores.first?.supported, 3)
        XCTAssertEqual(report.scores.first?.problems, [])
    }
}
