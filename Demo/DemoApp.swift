import InterviewRubric
import SwiftUI

@main
struct DemoApp: App {
    /// Loaded once at launch, not every time the scene is re-evaluated.
    private let model = DemoModel.load()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model, initialScreen: DemoScreen.fromLaunchArguments())
                .onAppear { DemoScreen.markRendered() }
        }
    }
}

enum DemoScreen: String, CaseIterable, Identifiable {
    case check = "Check"
    case cohort = "Cohort"
    case calibrate = "Calibrate"
    var id: String { rawValue }

    var argument: String { rawValue.lowercased() }

    /// `-screen cohort` or `-screen calibrate` opens that screen (used for screenshots).
    static func fromLaunchArguments() -> DemoScreen {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-screen"), i + 1 < args.count else { return .check }
        return allCases.first { $0.argument == args[i + 1] } ?? .check
    }

    /// Writes Documents/rendered-<screen> so Scripts/run-on-simulator.sh can
    /// wait for the first frame instead of sleeping for a fixed time.
    static func markRendered() {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? Data().write(to: docs.appendingPathComponent("rendered-\(fromLaunchArguments().argument)"))
    }
}

/// Runs the library on the hand-written sample files in Examples/, which
/// ship inside the demo bundle.
struct DemoModel {
    var log: SessionLog?
    var reports: [CardReport] = []
    var cohortResult: Cohort.Outcome?
    var cohortConfig: SessionConfig?
    var disagreements: [Disagreement] = []
    var error: String?

    static func load() -> DemoModel {
        do {
            guard let dir = Bundle.main.url(forResource: "Examples", withExtension: nil) else {
                return DemoModel(error: "Examples folder is missing from the bundle")
            }
            func file<T: Decodable>(_ t: T.Type, _ name: String) throws -> T {
                try RubricFiles.load(T.self, at: dir.appendingPathComponent(name))
            }
            let task = try file(InterviewTask.self, "task.json")
            let log104 = try file(SessionLog.self, "session-C-104.json")
            let log117 = try file(SessionLog.self, "session-C-117.json")
            let cards104 = try ["A", "B", "C"].map { try file(Scorecard.self, "card-C-104-interviewer-\($0).json") }
            let card117 = try file(Scorecard.self, "card-C-117-interviewer-B.json")
            let config = try file(SessionConfig.self, "cohort-config.json")

            var model = DemoModel(log: log104)
            model.reports = cards104.prefix(2).map { ScorecardChecker.check($0, log: log104, task: task) }
            model.cohortConfig = config
            model.cohortResult = Cohort(config: config, task: task).debrief([
                CohortEntry(log: log104, cards: Array(cards104.prefix(2))),
                CohortEntry(log: log117, cards: [card117])
            ])
            model.disagreements = try Calibration.disagreements(cards104)
            return model
        } catch {
            return DemoModel(error: String(describing: error))
        }
    }
}
