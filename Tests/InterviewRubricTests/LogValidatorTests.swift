import XCTest
@testable import InterviewRubric

final class LogValidatorTests: XCTestCase {
    typealias F = Fixtures

    func testValidLogHasNoProblems() {
        XCTAssertEqual(LogValidator.problems(in: F.log([F.prompt]), for: F.task), [])
    }

    func testNoEvents() {
        let log = SessionLog(candidateID: "C", config: F.config, events: [], trapsInSubmission: [])
        XCTAssertEqual(LogValidator.problems(in: log, for: F.task), [.noEvents])
    }

    func testTimeBoxBoundary() {
        var c = F.config
        c.timeBoxMinutes = 0
        var log = SessionLog(candidateID: "C", config: c,
                             events: [SessionEvent(minute: 0, kind: .submitted)], trapsInSubmission: [])
        XCTAssertEqual(LogValidator.problems(in: log, for: F.task), [.badTimeBox(0)])
        log.config.timeBoxMinutes = 1
        XCTAssertEqual(LogValidator.problems(in: log, for: F.task), [])
    }

    func testMinuteBoundaries() {
        func problems(_ minute: Double) -> [LogProblem] {
            let log = SessionLog(candidateID: "C", config: F.config,
                                 events: [SessionEvent(minute: minute, kind: .submitted)], trapsInSubmission: [])
            return LogValidator.problems(in: log, for: F.task)
        }
        XCTAssertEqual(problems(0), [])
        XCTAssertEqual(problems(45), [], "on the time box is allowed")
        XCTAssertEqual(problems(45.01), [.badMinute(event: 0)])
        XCTAssertEqual(problems(-0.01), [.badMinute(event: 0)])
        XCTAssertEqual(problems(.nan), [.badMinute(event: 0)])
        XCTAssertEqual(problems(.infinity), [.badMinute(event: 0)])
    }

    func testOrderAllowsEqualMinutesButNotEarlier() {
        var log = F.log([F.prompt, F.agentEdit])
        log.events[1].minute = log.events[0].minute
        XCTAssertEqual(LogValidator.problems(in: log, for: F.task), [])
        log.events[1].minute = log.events[0].minute - 0.5
        XCTAssertEqual(LogValidator.problems(in: log, for: F.task), [.outOfOrder(event: 1)])
    }

    func testSubmissionRules() {
        var log = F.log([F.prompt])
        log.events.removeLast()
        XCTAssertEqual(LogValidator.problems(in: log, for: F.task), [.noSubmission])

        log = F.log([F.prompt])
        log.events.append(SessionEvent(minute: 10, kind: F.explained))
        XCTAssertEqual(LogValidator.problems(in: log, for: F.task), [.eventAfterSubmission(event: 2)])

        log = F.log([F.prompt])
        log.events.append(SessionEvent(minute: 10, kind: .submitted))
        XCTAssertEqual(LogValidator.problems(in: log, for: F.task), [.submittedTwice(event: 2)])
    }

    func testWrongTaskByIDOrRevision() {
        var c = F.config
        c.taskID = "other"
        XCTAssertEqual(LogValidator.problems(in: F.log([], config: c), for: F.task), [.wrongTask])
        c = F.config
        c.taskRevision = "r2"
        XCTAssertEqual(LogValidator.problems(in: F.log([], config: c), for: F.task), [.wrongTask])
    }

    func testARejectionNeedsAnEarlierAgentEdit() {
        XCTAssertEqual(LogValidator.problems(in: F.log([.rejected(note: "r"), F.agentEdit]), for: F.task),
                       [.rejectionBeforeAgentEdit(event: 0)])
        XCTAssertEqual(LogValidator.problems(in: F.log([F.candidateEdit, .rejected(note: "r")]), for: F.task),
                       [.rejectionBeforeAgentEdit(event: 1)], "a candidate edit isn't an agent change")
        XCTAssertEqual(LogValidator.problems(in: F.log([F.agentEdit, .rejected(note: "r")]), for: F.task), [])
    }

    func testUnknownTrapInSubmission() {
        XCTAssertEqual(LogValidator.problems(in: F.log([], traps: ["race", "nope"]), for: F.task),
                       [.unknownTrap("nope")])
    }
}
