import InterviewRubric
import SwiftUI

struct ContentView: View {
    let model: DemoModel
    @State var screen: DemoScreen

    init(model: DemoModel, initialScreen: DemoScreen) {
        self.model = model
        _screen = State(initialValue: initialScreen)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Screen", selection: $screen) {
                    ForEach(DemoScreen.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)
                if let error = model.error {
                    Text(error).foregroundStyle(.red).padding()
                    Spacer()
                } else {
                    switch screen {
                    case .check: CheckScreen(model: model)
                    case .cohort: CohortScreen(model: model)
                    case .calibrate: CalibrateScreen(model: model)
                    }
                }
            }
            .navigationTitle("Interview Rubric")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private let sampleNote = "Hand-written sample session and scorecards, not a real candidate."

struct CheckScreen: View {
    let model: DemoModel

    var body: some View {
        List {
            Section {
                Text(sampleNote).font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(model.reports, id: \.interviewer) { report in
                Section {
                    ForEach(report.scores, id: \.score.dimension) { result in
                        ScoreRow(result: result)
                    }
                    ForEach(report.cardProblems, id: \.self) { problem in
                        Text(ReportText.describe(problem)).foregroundStyle(.red)
                    }
                } header: {
                    HStack {
                        Text("\(report.interviewer) · \(report.candidateID)")
                        Spacer()
                        Text(report.accepted ? "ACCEPTED" : "REJECTED")
                            .foregroundStyle(report.accepted ? .green : .red)
                    }
                }
            }
            if let log = model.log {
                Section("Session log, \(log.candidateID) (event · minute)") {
                    ForEach(Array(log.events.enumerated()), id: \.offset) { i, event in
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(i)").monospacedDigit().frame(width: 22, alignment: .trailing)
                            Text(String(format: "%.1f", event.minute)).monospacedDigit()
                                .foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
                            Text(eventText(event.kind)).font(.callout)
                        }
                    }
                }
            }
        }
    }
}

struct ScoreRow: View {
    let result: ScoreResult

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(result.score.dimension.rawValue.capitalized).bold()
                Spacer()
                Text("claims \(result.score.level) · cites \(citeText)").monospacedDigit()
            }
            if result.problems.isEmpty {
                Text("ok").font(.callout).foregroundStyle(.green)
            } else {
                ForEach(result.problems, id: \.self) { problem in
                    Text(ReportText.describe(problem)).font(.callout).foregroundStyle(.red)
                }
            }
        }
    }

    var citeText: String {
        switch result.score.cites.count {
        case 0: return "none"
        case 1: return "event \(result.score.cites[0])"
        default: return "events " + result.score.cites.map(String.init).joined(separator: ", ")
        }
    }
}

struct CohortScreen: View {
    let model: DemoModel

    var body: some View {
        List {
            Section {
                Text(sampleNote).font(.footnote).foregroundStyle(.secondary)
            }
            if let config = model.cohortConfig {
                Section("Fixed cohort settings") {
                    LabeledContent("Model", value: config.model)
                    LabeledContent("Effort", value: config.effort)
                    LabeledContent("Time box", value: "\(config.timeBoxMinutes) min")
                    LabeledContent("Task", value: "\(config.taskID) @ \(config.taskRevision)")
                    LabeledContent("Tools", value: config.tools.joined(separator: ", "))
                }
            }
            switch model.cohortResult {
            case .refused(let problems):
                Section("Debrief refused") {
                    ForEach(problems, id: \.self) { problem in
                        Label(ReportText.describe(problem), systemImage: "xmark.octagon")
                            .foregroundStyle(.red)
                    }
                }
                Section {
                    Text("No ranking and no totals: when every session matches and every scorecard is accepted, the debrief lists each candidate's accepted levels per dimension for the people in the room to discuss.")
                        .font(.footnote)
                }
            case .debrief(let rows):
                Section("Debrief: accepted levels") {
                    ForEach(rows, id: \.candidateID) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.candidateID).bold()
                            ForEach(RubricDimension.allCases, id: \.self) { d in
                                Text("\(d.rawValue): " + (row.levels[d] ?? []).map(String.init).joined(separator: ", "))
                                    .font(.callout)
                            }
                        }
                    }
                }
            case nil:
                EmptyView()
            }
        }
    }
}

struct CalibrateScreen: View {
    let model: DemoModel

    var body: some View {
        List {
            Section {
                Text("Three of your own engineers score the same recorded session before the rubric meets a candidate. "
                     + "This compares the levels they gave, before the checker; here it reuses the C-104 sample cards. "
                     + sampleNote)
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Dimensions 2 or more levels apart") {
                ForEach(model.disagreements, id: \.dimension) { d in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(d.dimension.rawValue.capitalized): \(d.lowest) to \(d.highest)").bold()
                        Text(d.levels.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }
                            .joined(separator: " · "))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Text("Rewrite those rubric lines and score the session again before using the rubric on candidates.")
                    .font(.footnote)
            }
        }
    }
}

func eventText(_ kind: EventKind) -> String {
    switch kind {
    case .prompt(let text): return "prompt: \(text)"
    case .agentEdit(let files): return "agent edit: " + files.joined(separator: ", ")
    case .candidateEdit(let files): return "candidate edit: " + files.joined(separator: ", ")
    case .check(let kind, let passed): return "\(kind.rawValue): " + (passed ? "passed" : "failed")
    case .rejected(let note): return "rejected: \(note)"
    case .flagged(let issue): return "flagged: \(issue)"
    case .explained(let text): return "explained: \(text)"
    case .submitted: return "submitted"
    }
}
