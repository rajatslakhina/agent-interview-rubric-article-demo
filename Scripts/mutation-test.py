#!/usr/bin/env python3
"""Flips each guard and comparison once and checks that `swift test` fails.

Each pattern must occur exactly once in its file (checked before any run),
so a refactor that moves code makes this script fail loudly instead of
silently testing nothing. Restores every file afterwards.

Not mutated, as equivalent: in EvidenceFloor, `i < $0` (scoping) flipped
to `<=`, and `i > first`, `i > last` (verification) and `$0 > last` flipped to `>=`:
the index equal to an edit's index is that edit, which is never a prompt,
check or explanation, so no input can tell the two versions apart.
A mutant that doesn't compile is reported as BUILD-FAIL and isn't a kill.
Usage: python3 Scripts/mutation-test.py   (exit 0 only if every mutant compiles and is killed)
"""
import pathlib, subprocess, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
S = "Sources/InterviewRubric/"
V, E, C, K, B, M, L, A = (S + f for f in ["LogValidator.swift", "EvidenceFloor.swift", "ScorecardChecker.swift",
                                          "Cohort.swift", "Calibration.swift", "Model.swift", "Loading.swift",
                                          "CommandLine.swift"])
MUTANTS = [
    (V, "if box < 1 {", "if box < 0 {"),
    (V, "if !m.isFinite || m < 0 || m > Double(box) {", "if m < 0 || m > Double(box) {"),
    (V, "if !m.isFinite || m < 0 || m > Double(box) {", "if !m.isFinite || m <= 0 || m > Double(box) {"),
    (V, "if !m.isFinite || m < 0 || m > Double(box) {", "if !m.isFinite || m < 0 || m >= Double(box) {"),
    (V, "if i > 0, m < log.events[i - 1].minute {", "if i > 0, m <= log.events[i - 1].minute {"),
    (V, "found.append(.submittedTwice(event: i))", "found.append(.eventAfterSubmission(event: i))"),
    (V, "submission = i", "submission = nil"),
    (V, "if submission == nil { found.append(.noSubmission) }", ""),
    (V, "if log.config.taskID != task.id || log.config.taskRevision != task.revision {", "if log.config.taskID != task.id {"),
    (V, "if log.config.taskID != task.id || log.config.taskRevision != task.revision {", "if log.config.taskRevision != task.revision {"),
    (V, "where !known.contains(trap)", "where known.contains(trap)"),
    (V, "guard !log.events.isEmpty else { return found + [.noEvents] }", "guard !log.events.isEmpty else { return found }"),
    (E, "let cited = Set(cites).filter { $0 >= 0 && $0 < events.count }.sorted()", "let cited = Set(cites).filter { $0 > 0 && $0 < events.count }.sorted()"),
    (E, "(firstEdit.map { i < $0 } ?? true)", "(firstEdit.map { i < $0 } ?? false)"),
    (E, "return planned ? (4, nil)", "return planned ? (3, nil)"),
    (E, "if case .check = events[i].kind { return i > first }", "if case .check = events[i].kind { return true }"),
    (E, "return passed && i > last", "return i > last"),
    (E, "return passed && i > last", "return passed"),
    (E, "guard !checksAfterAnEdit.isEmpty else { return (2, .noCheckAfterAnEdit) }", ""),
    (E, "guard log.trapsInSubmission.isEmpty else { return (2, .trapInSubmission(log.trapsInSubmission)) }", ""),
    (E, "if case .flagged(let issue) = events[i].kind, trapIDs.contains(issue) { return issue }", "if case .flagged(let issue) = events[i].kind { return issue }"),
    (E, "return missing.isEmpty ? (4, nil)", "return missing.count <= 1 ? (4, nil)"),
    (E, "guard !trapIDs.isEmpty else { return (3, .noTrapsInTask) }", ""),
    (E, "guard !flagged.isEmpty || rejected else { return (2, .noTrapFlagOrRejection) }", ""),
    (E, "guard !flagged.isEmpty || rejected else { return (2, .noTrapFlagOrRejection) }", "guard !flagged.isEmpty else { return (2, .noTrapFlagOrRejection) }"),
    (E, "if case .rejected = events[i].kind { return true }", "if case .rejected = events[i].kind { return false }"),
    (E, "guard !explanations.isEmpty else { return (2, .noExplanation) }", ""),
    (E, "guard let last = lastEdit else { return (4, nil) }", "guard let last = lastEdit else { return (3, .noExplanation) }"),
    (E, "return explanations.contains { $0 > last }", "return explanations.contains { $0 < last }"),
    (E, "case .prompt, .explained: return true", "case .prompt: return true"),
    (M, "case .agentEdit, .candidateEdit: return true", "case .agentEdit: return true"),
    (C, "if score.level < 1 || score.level > 4 {", "if score.level < 0 || score.level > 4 {"),
    (C, "if score.level < 1 || score.level > 4 {", "if score.level < 1 || score.level > 5 {"),
    (C, "for i in score.cites where i < 0 || i >= log.events.count {", "for i in score.cites where i < -1 || i >= log.events.count {"),
    (C, "for i in score.cites where i < 0 || i >= log.events.count {", "for i in score.cites where i < 0 || i > log.events.count {"),
    (C, "if score.level <= 2 {", "if score.level < 2 {"),
    (C, "} else if score.level <= 4, score.level > supported, let shortfall {", "} else if score.level <= 4, score.level >= supported, let shortfall {"),
    (C, "} else if score.level <= 4, score.level > supported, let shortfall {", "} else if score.level > supported, let shortfall {"),
    (C, "if card.candidateID != log.candidateID {", "if card.candidateID == log.candidateID {"),
    (C, "if !cardProblems.contains(.duplicateDimension(score.dimension)) {", "if true {"),
    (C, "for dimension in RubricDimension.allCases where !seen.contains(dimension) {", "for dimension in RubricDimension.allCases where seen.contains(dimension) {"),
    (C, "guard logProblems.isEmpty else {", "guard logProblems.isEmpty || true else {"),
    (C, ".trimmingCharacters(in: .whitespacesAndNewlines).isEmpty", ".isEmpty"),
    (C, "cardProblems.isEmpty && scores.allSatisfy { $0.problems.isEmpty }", "scores.allSatisfy { $0.problems.isEmpty }"),
    (C, "cardProblems.isEmpty && scores.allSatisfy { $0.problems.isEmpty }", "cardProblems.isEmpty"),
    (K, "if config.taskID != task.id || config.taskRevision != task.revision {", "if config.taskID != task.id {"),
    (K, "if config.taskID != task.id || config.taskRevision != task.revision {", "if config.taskRevision != task.revision {"),
    (K, "if !seen.insert(id).inserted { problems.append(.duplicateCandidate(id)) }", "seen.insert(id)"),
    (K, "if !fields.isEmpty { problems.append(.configMismatch(candidate: id, fields: fields)) }", "if fields.isEmpty { problems.append(.configMismatch(candidate: id, fields: fields)) }"),
    (K, "problems.append(.invalidLog(candidate: id, problems: logProblems))\n                continue", "problems.append(.invalidLog(candidate: id, problems: logProblems))"),
    (K, "if entry.cards.isEmpty { problems.append(.noScorecards(candidate: id)) }", ""),
    (K, "if !report.accepted {", "if report.accepted {"),
    (K, "if entries.isEmpty { problems.append(.noCandidates) }", ""),
    (K, "config.timeBoxMinutes >= 1 && config.timeBoxMinutes <= 10_000", "config.timeBoxMinutes >= 0 && config.timeBoxMinutes <= 10_000"),
    (K, "config.timeBoxMinutes >= 1 && config.timeBoxMinutes <= 10_000", "config.timeBoxMinutes >= 1 && config.timeBoxMinutes < 10_000"),
    (K, "if !boxIsValid { problems.append(.invalidTimeBox(config.timeBoxMinutes)) }", ""),
    (V, "case .rejected where !sawAgentEdit: found.append(.rejectionBeforeAgentEdit(event: i))", "case .rejected where false: found.append(.rejectionBeforeAgentEdit(event: i))"),
    (V, "case .agentEdit: sawAgentEdit = true", "case .agentEdit, .candidateEdit: sawAgentEdit = true"),
    (K, "if !interviewers.insert(card.interviewer).inserted {", "if false {"),
    (K, "if extra < 1 || extra > 600 {", "if extra < 0 || extra > 600 {"),
    (K, "if extra < 1 || extra > 600 {", "if extra < 1 || extra >= 600 {"),
    (K, "expected.timeBoxMinutes += extra", "expected.timeBoxMinutes += 0"),
    (K, "if let extra = extraMinutes[id] {", "if let extra = extraMinutes[config.taskID] {"),
    (K, "levels.mapValues { $0.sorted() }", "levels"),
    (K, "return problems.isEmpty ? .debrief(rows) : .refused(problems)", "return .debrief(rows)"),
    (M, "if model != other.model { fields.append(.model) }", ""),
    (M, "if effort != other.effort { fields.append(.effort) }", ""),
    (M, "if timeBoxMinutes != other.timeBoxMinutes { fields.append(.timeBoxMinutes) }", ""),
    (M, "if taskID != other.taskID { fields.append(.taskID) }", ""),
    (M, "if taskRevision != other.taskRevision { fields.append(.taskRevision) }", ""),
    (M, "if Set(tools) != Set(other.tools) { fields.append(.tools) }", "if tools != other.tools { fields.append(.tools) }"),
    (M, "if Set(tools) != Set(other.tools) { fields.append(.tools) }", ""),
    (B, "guard threshold >= 1 else", "guard threshold >= 0 else"),
    (B, "guard !cards.isEmpty else { throw CalibrationError.noScorecards }", ""),
    (B, "guard candidates.count == 1 else", "guard candidates.count >= 1 else"),
    (B, "for card in cards where !interviewers.insert(card.interviewer).inserted {", "for card in cards where false {"),
    (B, "if highest - lowest >= threshold {", "if highest - lowest > threshold {"),
    (B, "if let score = card.scores.first(where: { $0.dimension == dimension }) {", "if let score = card.scores.first(where: { $0.dimension != dimension }) {"),
    (L, "guard !data.isEmpty else { throw LoadError.emptyFile(name) }", ""),
    (E, "$0 >= 0 && $0 < events.count", "$0 >= 0 && $0 <= events.count"),
    (V, "if i > 0, m < log.events[i - 1].minute {", "if i >= 0, m < log.events[i - 1].minute {"),
    (B, "guard cards.count >= 2 else", "guard cards.count >= 1 else"),
    (B, "where score.level < 1 || score.level > 4 {", "where score.level < 0 || score.level > 4 {"),
    (B, "where score.level < 1 || score.level > 4 {", "where score.level < 1 || score.level > 5 {"),
    (A, "guard let i = rest.firstIndex(of: flag), i + 1 < rest.count else { return nil }", "guard let i = rest.firstIndex(of: flag), i + 1 <= rest.count else { return nil }"),
    (A, "guard let task, let log, !rest.isEmpty else { return nil }", "guard let task, let log else { return nil }"),
]


def check_patterns() -> int:
    bad = 0
    for path, old, _ in MUTANTS:
        n = (ROOT / path).read_text().count(old)
        if n != 1:
            print(f"BAD pattern ({n} matches) in {path}: {old}")
            bad += 1
    return bad


def main() -> int:
    if check_patterns():
        return 1
    if "--check" in sys.argv:
        print(f"all {len(MUTANTS)} patterns match exactly once")
        return 0
    start = time.time()
    killed = 0
    for i, (path, old, new) in enumerate(MUTANTS, 1):
        f = ROOT / path
        original = f.read_text()
        f.write_text(original.replace(old, new, 1))
        try:
            b = subprocess.run(["swift", "build", "--build-tests"], cwd=ROOT, capture_output=True, text=True, timeout=600)
            if b.returncode != 0:
                status = "BUILD-FAIL"  # not a kill: the mutant must compile to count
            else:
                r = subprocess.run(["swift", "test"], cwd=ROOT, capture_output=True, text=True, timeout=600)
                status = "killed" if r.returncode != 0 else "SURVIVED"
        except subprocess.TimeoutExpired:
            status = "SURVIVED (timeout)"
        finally:
            f.write_text(original)
        if status == "killed":
            killed += 1
        print(f"{i:3d} {status:18s} {path.split('/')[-1]}: {old[:70]!r}", flush=True)
    print(f"{killed} of {len(MUTANTS)} mutants killed in {time.time() - start:.0f} s")
    return 0 if killed == len(MUTANTS) else 1


if __name__ == "__main__":
    sys.exit(main())
