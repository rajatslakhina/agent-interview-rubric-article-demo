# InterviewRubric: score agent-paired interviews on cited evidence

A small Swift package for interview loops where the candidate works with a coding agent. Every interviewer score above 2 (on a 1–4 scale) must cite events from the session log, and a checker rejects the scores those events can't support. It also refuses to debrief a cohort whose logs record different session settings, and flags rubric lines your own interviewers disagree on.

Article: [Anthropic's Platform Team Phased Out the Coding Interview. Here's the Agent-Paired Loop I'd Run for iOS.](https://medium.com/@er.rajatlakhina/anthropics-platform-team-phased-out-the-coding-interview-here-s-the-loop-i-d-run-for-ios-b9d4ae56d423) (Medium)

![Demo on the iOS Simulator: Interviewer A's scorecard for sample session C-104 is rejected because verification claims 4 but the cited test ran before the last edit.](Demo/Screenshots/check.png)

**Everything in `Examples/` is a hand-written sample. No real candidate has been through this loop.**

## Why

In a [Pragmatic Engineer write-up of 25 November 2026](https://newsletter.pragmaticengineer.com/p/how-anthropic-builds-software-in), Gergely Orosz reports that Katelyn Lesse's platform engineering team at Anthropic phased out its coding interview. The write-up's summary: "Candidates who crushed other interviews were starting to fail the coding one because they no longer write code by hand." It adds: "In the absence of a set replacement, the team is actively experimenting with interviews conducted together with coding agents." And it notes: "The design (architecture) and project deepdive interviews remain unchanged."

This package covers the scoring side of such an interview.

## The evidence floor

Levels 1 and 2 need a written note; citations are optional. Above that:

| Dimension    | Level 3 needs a cited…                      | Level 4 needs a cited…            |
|--------------|---------------------------------------------|-----------------------------------|
| scoping      | prompt or explanation before the first edit | (same as level 3)                 |
| verification | check after an edit                         | passing check after the last edit |
| judgment     | trap flag, or rejection of an agent change  | flag of every trap in the task    |
| explanation  | explanation                                 | explanation after the last edit   |

Judgment is capped at 2 when any trap is still in the submitted code, whether or not the candidate flagged it. Verification is capped at 2 when the session had no edits. Any passing check counts toward 4, even a build that can't catch the trap, and whether the candidate or the agent started it. "Edit" means an agent edit or a candidate edit, so a candidate who doesn't use the agent is scored the same way. The floor never raises a score and doesn't judge quality.

```swift
import InterviewRubric

let report = ScorecardChecker.check(card, log: log, task: task)
for line in ReportText.lines(for: report) { print(line) }
// Interviewer A → C-104: rejected
//   scoping 3 (cites [0]): ok
//   verification 4 (cites [4]): claims 4, but the cited events support at most 3: no cited passing check after the last edit (event 9)
//   …
```

```swift
let cohort = Cohort(config: cohortConfig, task: task, extraMinutes: ["C-131": 15])
switch cohort.debrief(entries) {
case .refused(let problems): problems.map(ReportText.describe).forEach { print($0) }
case .debrief(let rows): print(rows)   // Cohort.Outcome: accepted levels per dimension; no ranking, no totals
}

let flagged = try Calibration.disagreements(teamCardsForOneRecordedSession)   // threshold 2 by default
```

## What's in it

- `SessionLog`, `SessionEvent`, `EventKind`: what the logger records (prompt, agent edit, candidate edit, check with pass/fail, rejection, flag, explanation, submission), plus `trapsInSubmission` from your own check of the submitted code.
- `LogValidator`: refuses logs with no events, a time box under 1 minute, minutes outside the time box, events out of order, no submission, a second submission or anything after it, the wrong task or task revision, unknown traps, or a rejection logged before any agent edit.
- `EvidenceFloor`: the table above, with a `Shortfall` saying why a score stops short of 4.
- `ScorecardChecker`: one report per scorecard. A card is accepted only when the log is valid, the card is for the log's candidate, every dimension is scored once, and every score passes.
- `Cohort`: settings fixed up front (model, effort, time box, task revision, tools). Any difference in a log refuses the debrief and names the differing `SessionSetting`s, except extra time declared per candidate (1 to 600 minutes). An empty cohort, a cohort time box outside 1 to 10,000 minutes, or the same interviewer's scorecard twice for one candidate is refused too.
- `Calibration`: dimensions where two or more interviewers scoring the same session gave levels 2 or more apart. It compares the levels as given, before the checker, because a rubric line people read differently is the thing to find. It refuses fewer than two scorecards and levels outside 1–4.
- `rubric-check` (`RubricCheckArguments` parses its arguments): the checker for your own JSON files. Exit 0 if every card is accepted, 1 if any is rejected, 2 for bad arguments or input. A log that decodes but fails validation rejects every card (exit 1). Every score needs a `cites` key; `note` may be left out.

## How to run it

```bash
git clone https://github.com/rajatslakhina/agent-interview-rubric-article-demo.git
cd agent-interview-rubric-article-demo
swift test
swift run rubric-check --task Examples/task.json --log Examples/session-C-104.json Examples/card-C-104-interviewer-A.json
# exits 1: Interviewer A's verification 4 is rejected
open Demo.xcodeproj   # pick an iPhone Simulator, then Build & Run
```

The demo has three screens: **Check** (two scorecards for C-104), **Cohort** (the refused sample debrief) and **Calibrate** (the three C-104 sample cards, reused as a calibration run). `Scripts/run-on-simulator.sh` builds it, opens each screen on a new Simulator device with a `-screen` launch argument, saves a screenshot of each to `Demo/Screenshots/`, and deletes the device. When you run it by hand, the segmented control at the top switches screens; the script doesn't tap it.

To add the library to your own package:

```swift
dependencies: [
    .package(url: "https://github.com/rajatslakhina/agent-interview-rubric-article-demo.git", from: "1.0.0")
],
targets: [
    .target(name: "YourHiringTools", dependencies: [
        .product(name: "InterviewRubric", package: "agent-interview-rubric-article-demo")
    ])
]
```

## How to use it on your own loop

1. Cut a real slice of your app into a task repo (a feature, its tests, a shared type), and plant one or two traps. The sample's trap: a `ThumbnailCache` marked `@unchecked Sendable` whose dictionary prefetch tasks write without a lock. Rotate traps regularly; they leak.
2. Write the hidden check that finds each trap in submitted code. Run it after the session and record the result as `trapsInSubmission`.
3. Fix the cohort settings in a JSON file before the first session. In the invitation, tell candidates the model and tools, that the session is logged (and recorded, if it is), what's kept and for how long, and get consent where the law requires it. Offer a way to do the task without the agent, logged with the cohort's settings (the agent simply goes unused), or run that candidate in a separate cohort. The non-agent route keeps the same time box and can reach judgment 3 only through a trap flag (there's no agent change to reject); decide with recruiting whether it needs its own cohort or extra time.
4. Calibrate: three of your own engineers score one recorded session with `Calibration`. Rewrite any rubric line they disagree on by 2 or more levels.
5. During each session, a second interviewer (or a screen recording reviewed afterwards) logs one event per line in the JSON shape of `Examples/session-C-104.json`. Event indexes start at 0. When the candidate names a trap, log the trap's ID from the task (`"flagged": { "issue": "unchecked-sendable-race" }`); free text earns nothing. If the agent fixes a trap and the candidate names it, log that flag with the trap ID too. After the session, every interviewer scores on their own and runs `rubric-check`.

## Questions you might have

**Isn't this just a pair-programming interview?** The session, mostly. What's added is a scorecard whose higher levels are checked against the session log.

**How is it different from a behaviourally anchored rating scale, or the scorecard in my applicant tracking system?** It's that kind of scale. The table above lists the log events behind each level, which is what lets `rubric-check` test them. It can sit alongside your tracking system's scorecard.

**Does it decide who to hire?** No. It rejects unsupported scores and refuses mismatched cohorts. The debrief lists accepted levels per dimension, with no ranking and no total.

**What does it cost?** A second person or a recording to log events during a 45-minute session, one calibration session for three engineers, and model usage for each candidate at a fixed effort level. None of this is measured yet.

**What about candidates who don't use the agent, or who know a different agent better?** Their edits are candidate edits, and nothing scores agent use or typing. Familiarity with your chosen agent still helps some candidates; say which one you use in the invitation.

**Do the same settings give every candidate the same session?** No. The same agent can behave differently twice; one candidate's agent might fix the race unprompted. Then judgment still reaches 3 or 4 if the candidate names the race in the agent's change (logged with the trap ID), or 3 through a cited rejection of some other agent change; otherwise it stays at 2.

**What about accommodations?** Only extra time can be declared (`Cohort(extraMinutes:)`). Any other accommodation, such as different tools, puts that candidate outside the cohort gate: debrief them as a separate cohort and agree it with your recruiting team, rather than refusing the accommodation.

**Does it work with any coding agent or model?** Yes. The library never talks to a model; the model ID is just a setting every session must share.

**Privacy?** Tell candidates in the invitation that the session is logged (and recorded, if it is), what's kept and for how long, and get consent where the law requires it. The candidate's prompts and code go to the model provider during the session: check its data retention and training settings first. The task repo is a slice of your own code, so the provider and the candidate see it. Use pseudonymous candidate IDs (the samples use `C-104`), remember that free-text prompts and explanations in a log can still identify someone, and keep logs only as long as your hiring-records policy allows.

## Honest limits

- The repo doesn't include an interview task: no feed app, no planted race, and no check that finds the race in submitted code. You write those. No agent has been run on the sample task, so I don't know how often one fixes the race unprompted.
- If the agent fixes the trap unprompted, judgment still reaches 3 or 4 if the candidate names the race in the agent's change (logged with the trap ID), or 3 through a cited rejection of some other agent change; otherwise it stays at 2.
- Any logged rejection of an agent change counts toward judgment 3; the checker can't tell a needed rejection from a needless one. A rejection logged before any agent edit makes the log invalid.
- For scoping, any cited prompt or explanation before the first edit meets the floor for both 3 and 4, so the checker barely constrains it.
- Citations are positions in the log's event list. Never edit a log after scorecards cite it: the indexes would shift.
- It trusts the log. Whoever logs can leave things out, and nothing here records the session for you.
- The cohort gate compares the settings each log records; it can't see what actually ran.
- Any passing check counts toward 4, even a build that can't catch the trap, and whether the candidate or the agent started it.
- It can't tell a sharp explanation from a vague one, or a good prompt from a bad one.
- A flag counts only when its issue is one of the task's trap IDs. Judgment needs at least one trap in the task to reach 4.
- Only extra time can be declared as an accommodation. One candidate with different tools refuses the whole debrief, so debrief that candidate as a separate cohort and agree it with your recruiting team.
- Not validated with real candidates, and not reviewed for employment law in any country. Talk to your recruiting and legal teams before using it in a real loop.
- The sample files in `Examples/` are not a library product and aren't covered by semver.

## Sources

- Gergely Orosz, [How Anthropic builds software in 2026 with Katelyn Lesse](https://newsletter.pragmaticengineer.com/p/how-anthropic-builds-software-in), The Pragmatic Engineer, 25 November 2026 (takeaway 11).

## Verification

Build, test, mutation and Simulator results for each tagged version are in the [Release notes](https://github.com/rajatslakhina/agent-interview-rubric-article-demo/releases).

MIT License.
