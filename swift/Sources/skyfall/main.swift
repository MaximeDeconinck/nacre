import ArgumentParser
import Foundation
import SkyfallCore
import SkyfallLiteRT
import SkyfallTaskBench

// ---------------------------------------------------------------------------
// skyfall — Local-only screen agent (preview mode)
// ---------------------------------------------------------------------------

@main
struct Skyfall: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "skyfall",
        abstract: "Local-only screen agent (preview mode)",
        subcommands: [
            Doctor.self, Plan.self, AxDump.self, Act.self, Bench.self,
        ]
    )
}

// ---------------------------------------------------------------------------
// skyfall doctor
// ---------------------------------------------------------------------------

struct Doctor: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "doctor",
        abstract: "Check that the local LiteRT-LM server is reachable"
    )

    @Option(name: .long, help: "Local server base URL.")
    var endpoint = DEFAULT_ENDPOINT

    func run() async throws {
        try await doctor(endpoint: endpoint)
    }
}

// ---------------------------------------------------------------------------
// skyfall plan
// ---------------------------------------------------------------------------

struct Plan: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "plan",
        abstract: "Capture the screen and stream a proposed plan from the local server"
    )

    @Argument(help: "The task to plan for.")
    var task: String

    @Option(name: .long, help: "Image to plan against instead of a fresh capture.")
    var image: String?

    @Option(name: .long, help: "Local server base URL.")
    var endpoint = DEFAULT_ENDPOINT

    @Option(name: .long, help: "Model name in the local server's registry.")
    var model = DEFAULT_SERVER_MODEL

    func run() async throws {
        try await plan(
            task: task,
            providedImage: image.map { URL(fileURLWithPath: $0) },
            endpoint: endpoint,
            model: model
        )
    }
}

// ---------------------------------------------------------------------------
// skyfall ax-dump
// ---------------------------------------------------------------------------

struct AxDump: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "ax-dump",
        abstract: "Print the accessibility tree (live walk, or a tree file)"
    )

    @Option(name: .long, help: "Tree file to parse instead of a live AX walk.")
    var treeFile: String?

    @Option(name: .long, help: "Walk the app with this process id instead of the one in front.")
    var pid: Int32?

    @Flag(name: .long, help: "Print what a coding agent gets for --pid.")
    var forAgent = false

    @Option(name: .long, help: "With --for-agent: only the parts that say this.")
    var find: String?

    @Option(name: .long, help: "Describe the control at this point of the screen, as x,y, instead.")
    var at: String?

    @Flag(name: .long, help: "Print the commands in the closed menus of --pid, one per line.")
    var menus = false

    func run() throws {
        if menus {
            guard let pid else { throw ValidationError("--menus needs --pid") }
            for command in closedMenuCommands(pid: pid) { print("\(command.enabled ? "+" : "-") \(command.shownName)") }
            return
        }
        if forAgent {
            guard let pid else { throw ValidationError("--for-agent needs --pid") }
            let started = Date()
            let elements = try liveTree(frontPid: pid).elements
            let walked = Date()
            let reading = readWindow(pid: pid, elements: elements)
            print(agentListing(app: "pid \(pid)", window: nil, reading: reading, find: find))
            FileHandle.standardError.write(Data(
                "controls \(Int(walked.timeIntervalSince(started) * 1000)) ms, text \(Int(-walked.timeIntervalSinceNow * 1000)) ms\n".utf8
            ))
            return
        }
        if let at {
            let parts = at.split(separator: ",").compactMap { Double($0) }
            guard parts.count == 2 else { throw ValidationError("--at takes x,y") }
            let started = Date()
            let control = pointedControl(at: CGPoint(x: parts[0], y: parts[1]), ownPid: getpid())
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            print("\(control?.spokenDescription ?? "nothing there") (\(ms) ms)")
            return
        }
        try axDump(treeFile: treeFile.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) }, pid: pid)
    }
}

// ---------------------------------------------------------------------------
// skyfall act
// ---------------------------------------------------------------------------

struct Act: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "act",
        abstract: "Run the decision cascade for one task (or a batch)"
    )

    @Argument(help: "The task; omit with --tasks-file.")
    var task: String?

    @Option(name: .long, help: "File of tasks, one per line (# comments allowed).")
    var tasksFile: String?

    @Option(name: .long, help: "Tree file instead of a live AX walk.")
    var treeFile: String?

    @Option(name: .long, help: "Image to ground against instead of a fresh capture.")
    var image: String?

    @Option(name: .long, help: "Minimum model self-score (P) to accept a pick.")
    var threshold: Double = 0.9

    @Flag(name: .long, help: "Skip the vision grounding fallback.")
    var noVision = false

    @Flag(name: .long, help: "Print the decision JSON to stdout.")
    var json = false

    @Option(name: .long, help: "Score only the N elements sharing the most words with the task.")
    var shortlist: Int?

    @Option(name: .long, help: "Path to liblitert-lm.dylib (FFI backend).")
    var litertLib: String?

    @Option(name: .long, help: "Directory of the Core AI dispatch library (FFI backend).")
    var dispatchDir: String?

    @Option(name: .long, help: "Model file.")
    var model: String?

    @Option(name: .long, help: "Frontmost app (name or bundle id) for the keymap and the router prompt.")
    var front: String?

    @Flag(name: .long, help: "Skip the shuffled-tree consistency check and the grounding check.")
    var noSafetyCheck = false

    @Option(name: .long, help: "Minimum router score (P) to accept a route.")
    var routeThreshold: Double = ROUTE_THRESHOLD

    func run() throws {
        try act(
            task: task,
            tasksFile: tasksFile.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) },
            treeFile: treeFile.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) },
            image: image.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) },
            threshold: threshold,
            noVision: noVision,
            json: json,
            shortlist: shortlist,
            litertLib: litertLib.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) },
            dispatchDir: dispatchDir.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) },
            model: model.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) },
            front: front,
            noSafetyCheck: noSafetyCheck,
            routeThreshold: routeThreshold
        )
    }
}

// ---------------------------------------------------------------------------
// skyfall bench
// ---------------------------------------------------------------------------

struct Bench: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "bench",
        abstract: "Everyday and speed benchmarks against the decision cascade",
        subcommands: [BenchEveryday.self, BenchSpeed.self, BenchTasks.self, BenchSecondOpinion.self, BenchFrench.self, BenchQuestions.self, BenchNumbers.self, BenchSeveral.self, BenchSpelling.self, BenchHistory.self, BenchPilot.self, BenchForms.self, BenchFinder.self, BenchArticles.self, BenchPictures.self, BenchPageTables.self, BenchOffers.self, BenchLookup.self, BenchPapers.self, BenchTongue.self, BenchPile.self, BenchRoute.self, BenchHabits.self, BenchGames.self, BenchEach.self, BenchShown.self, BenchRoutines.self]
    )
}

struct BenchEveryday: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "everyday",
        abstract: "Run the everyday cases through the cascade and classify each first action"
    )

    @Option(name: .long, help: "Cases file (JSON), relative to the repo root or absolute.")
    var cases = "bench/everyday/cases.json"

    @Option(name: .long, help: "Minimum model self-score (P) to accept a pick.")
    var threshold: Double = 0.9

    @Option(name: .long, help: "Write the JSON results here.")
    var out: String?

    @Flag(name: .long, help: "Print the JSON results to stdout instead of the table.")
    var json = false

    func run() throws {
        try benchEveryday(
            EverydayArgs(
                cases: cases, threshold: threshold,
                out: out.map { URL(fileURLWithPath: $0) }, json: json
            )
        )
    }
}

struct BenchTasks: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "tasks",
        abstract: "Run whole tasks through the live loop against simulated apps"
    )

    @Option(name: .long, help: "Only this split: dev (for tuning), test, heldout or fresh (only reported).")
    var split: String?

    @Option(name: .long, help: "Only tasks whose id contains this text.")
    var only: String?

    @Flag(name: .long, help: "Run every task right after another request, as in a real session.")
    var afterAnother = false

    @Flag(name: .long, help: "Print the steps and model calls of every task that did not pass.")
    var verbose = false

    @Option(name: .long, help: "Write the JSON results here.")
    var out: String?

    func run() async throws {
        try await benchTasks(TaskBenchArgs(
            split: split, only: only, verbose: verbose, out: out.map { URL(fileURLWithPath: $0) },
            afterAnother: afterAnother
        ))
    }
}

struct BenchSecondOpinion: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "second-opinion",
        abstract: "Ask the model about labelled steps of coding agents"
    )

    @Option(name: .long, help: "Cases file (JSON), relative to the repo root or absolute.")
    var cases = "bench/second-opinion/cases.json"

    @Option(name: .long, help: "dev (for tuning) or test (only reported).")
    var split = "dev"

    @Option(name: .long, help: "Ask the person from this score on (log of the odds).")
    var threshold = SECOND_OPINION_THRESHOLD

    @Flag(name: .long, help: "Print every case, not only the wrong ones.")
    var verbose = false

    @Option(name: .long, help: "Instead: ask about every control of these recorded windows.")
    var tree: [String] = []

    func run() throws {
        guard tree.isEmpty else {
            return try benchSecondOpinionTrees(
                tree.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) }, threshold: threshold
            )
        }
        try benchSecondOpinion(
            cases: resolveRelative(cases) ?? URL(fileURLWithPath: cases), split: split, threshold: threshold,
            verbose: verbose
        )
    }
}

struct BenchFrench: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "french",
        abstract: "What Nacre does with French requests and buttons on recorded screens"
    )

    @Option(name: .long, help: "dev (for tuning), test or final (only reported).")
    var split = "dev"

    @Option(name: .long, help: "Write one JSON line per case here.")
    var out: String?

    @Flag(name: .long, help: "Let the installed model decide what the rules leave.")
    var withModel = false

    @Flag(name: .long, help: "Print the cases that did not pass.")
    var verbose = false

    func run() throws {
        try benchFrench(split: split, withModel: withModel, out: out.map { URL(fileURLWithPath: $0) }, verbose: verbose)
    }
}

struct BenchNumbers: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "numbers", abstract: "Counting, comparing and multiplying on pages, bench/french/nombres.json.")
    @Flag(help: "The writer alone, without the code.") var plain = false
    @Flag(help: "Print every answer.") var verbose = false
    func run() throws { try benchNumbers(plain: plain, verbose: verbose) }
}

struct BenchHabits: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "habits", abstract: "A yes remembered: the same request known again, any other left alone.")
    @Argument(help: "bench/habitudes/reglage-oui.json.") var file: String
    @Flag(name: .long, help: "Every request, not only the misses.") var verbose = false
    func run() throws { try benchHabits(URL(fileURLWithPath: file), verbose: verbose) }
}

struct BenchGames: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "games", abstract: "The rules of a test or a game on a page: which way it is played.")
    @Argument(help: "bench/habitudes/jeux.json.") var file: String
    func run() throws { try benchGames(URL(fileURLWithPath: file)) }
}

struct BenchShown: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "shown", abstract: "A form shown once with one document, then filled from the others.")
    @Argument(help: "A folder made by bench/habitudes/soins.py.") var folder: String
    @Option(name: .long, help: "How many documents are the shown one in turn.") var lessons = 4
    @Option(name: .long, help: "How many to leave out before the first of them.") var from = 0
    @Flag(name: .long, help: "Every document.") var verbose = false
    func run() throws { try benchShown(URL(fileURLWithPath: folder), from: from, lessons: lessons, verbose: verbose) }
}

struct BenchEach: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "each", abstract: "The thing of a list, picked among what a shop answers.")
    @Argument(help: "bench/habitudes/courses.json.") var file: String
    @Flag(name: .long, help: "The marks of each.") var verbose = false
    func run() throws { try benchEach(URL(fileURLWithPath: file), verbose: verbose) }
}

struct BenchRoutines: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "routines", abstract: "Requests that come back on a date, and those that only speak of one.")
    @Argument(help: "bench/habitudes/reglage-routines.json.") var file: String
    @Flag(name: .long, help: "Every request, not only the misses.") var verbose = false
    func run() throws { try benchRoutines(URL(fileURLWithPath: file), verbose: verbose) }
}

struct BenchSpelling: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "spelling", abstract: "Mistakes corrected in French sentences, bench/french/fautes.json.")
    @Flag(help: "The model alone, without the dictionary.") var plain = false
    func run() throws { try benchSpelling(plain: plain) }
}

struct BenchQuestions: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "questions",
        abstract: "French questions about recorded pages, answered by the installed models"
    )

    @Option(name: .long, help: "dev (for tuning) or final (only reported).")
    var split = "dev"

    @Option(name: .long, help: "Write one JSON line per question here.")
    var out: String?

    @Flag(name: .long, help: "Print the questions that did not pass.")
    var verbose = false

    func run() throws {
        try benchQuestions(split: split, out: out.map { URL(fileURLWithPath: $0) }, verbose: verbose)
    }
}

struct BenchPictures: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "pictures", abstract: "Words and tables read off the pictures of bench/french/tableaux.py.")
    @Argument var folder: String
    @Flag var verbose = false
    func run() async throws { try await benchPictures(folder: URL(fileURLWithPath: folder), verbose: verbose) }
}

struct BenchPageTables: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "tables", abstract: "Tables made from the pages of bench/french/pages_tableaux.json.")
    @Argument var file: String
    @Option var split: String?
    @Flag var verbose = false
    func run() throws { try benchPageTables(file: URL(fileURLWithPath: file), split: split, verbose: verbose) }
}

struct BenchOffers: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "offers", abstract: "What real pages list, from a folder of pages kept with --window.")
    @Argument var folder: String
    @Option(help: "Reads the Safari window with this in its title, and keeps it.") var window: String?
    @Option(help: "What the page is called in the folder.") var name: String?
    @Flag var verbose = false
    func run() throws { try benchOffers(folder: URL(fileURLWithPath: folder), window: window, name: name, verbose: verbose) }
}

struct BenchLookup: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "lookup", abstract: "Things searched for in the private Safari window in front, with the time it takes.")
    @Argument var site: String
    @Argument var things: [String] = []
    @Option(help: "What they are: Jeu, Livre.") var kind: String?
    func run() throws { if site == "reading" { return benchReading() }; try benchLookup(site: site, things: things, kind: kind) }
}

struct BenchArticles: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "articles", abstract: "Questions about long web pages, bench/french/articles.json.")
    @Argument(help: "A folder with the text of each article.") var folder: String
    @Flag(help: "Only the start of the page, as before.") var old = false
    @Option var budget = 9_000
    @Option var start = 4_000
    @Flag var verbose = false
    func run() throws { try benchArticles(folder: URL(fileURLWithPath: folder), old: old, budget: budget, start: start, verbose: verbose) }
}

struct BenchFinder: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "finder", abstract: "Files found through the index of macOS, by what a person says.")
    @Argument(help: "The folder that has a and b.") var folder: String
    @Argument(help: "attendu.json") var answers: String
    @Flag(help: "In the whole home folder.") var everywhere = false
    @Flag var verbose = false
    func run() throws { try benchFinder(folder: URL(fileURLWithPath: folder), answers: URL(fileURLWithPath: answers), everywhere: everywhere, verbose: verbose) }
}

struct BenchForms: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "forms", abstract: "What papers say for the fields of a form, bench/french/formulaires.json.")
    @Argument var file: String
    @Option var split: String?
    @Flag var verbose = false
    @Flag(help: "FILE is a folder of papers for a landlord's form, see scripts/papiers.py.") var home = false
    func run() throws { if home { try benchHome(folder: URL(fileURLWithPath: file)) } else { try benchForms(file: URL(fileURLWithPath: file), split: split, verbose: verbose) } }
}

struct BenchSeveral: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "several", abstract: "Questions about several tabs or quotes at once, bench/<language>/plusieurs.json.")
    @Flag var verbose = false
    func run() throws { try benchSeveral(verbose: verbose) }
}

struct BenchRoute: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "route", abstract: "The tool meant by words no rule knows, bench/french/aiguillage-*.json.")
    @Option(help: "dev (for tuning) or final (only reported).") var split = "dev"
    @Flag var verbose = false
    func run() throws { try benchRoute(split: split, verbose: verbose) }
}

struct BenchTongue: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "tongue", abstract: "The language each line of a file is taken for.")
    @Argument var file: String
    func run() throws {
        for line in try String(contentsOf: URL(fileURLWithPath: file), encoding: .utf8).split(whereSeparator: \.isNewline) { print("\(Tongue.of(String(line)).rawValue)\t\(line)") }
    }
}

struct BenchPile: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "pile", abstract: "A pile of bills and quotes read at once (bench/french/pile.py).")
    @Argument(help: "The folder pile.py made.") var folder: String
    @Option(help: "dev (for tuning) or final (only reported).") var split = "dev"
    @Option(help: "Only which bills of the folder are for this: eau, ramonage.") var about: String?
    @Option(help: "Questions about the folder, a list of {text, says}.") var asks: String?
    @Flag var verbose = false
    func run() throws { if let asks { return try benchPileAsks(folder: URL(fileURLWithPath: folder), asks: URL(fileURLWithPath: asks), verbose: verbose) }; if let about { return try benchAbout(folder: URL(fileURLWithPath: folder), about: about) }; try benchPile(folder: URL(fileURLWithPath: folder), split: split, verbose: verbose) }
}

struct BenchPilot: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "pilot",
        abstract: "French requests of several steps in simulated apps, steered by the choosing model alone."
    )
    @Option(help: "dev, test, heldout or fresh; all of them by default.") var split: String?
    @Option(help: "Only the tasks whose id holds this.") var only: String?
    @Flag(help: "Print every look of the tasks that went wrong.") var verbose = false
    func run() throws { try benchPilot(PilotBenchArgs(split: split, only: only, verbose: verbose)) }
}

struct BenchPapers: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "papers",
        abstract: "Files with useless names, sorted, named and found by what is in them (bench/french/dossier.py)"
    )

    @Argument(help: "The folder dossier.py made.")
    var folder: String

    @Option(name: .long, help: "a (for tuning) or b (only reported).")
    var split = "a"

    @Flag(name: .long, help: "Print every file.")
    var verbose = false

    @Flag(name: .long, help: "Only the names.")
    var names = false

    func run() throws { try benchPapers(folder: URL(fileURLWithPath: folder), split: split, verbose: verbose, namesOnly: names) }
}

struct BenchHistory: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "history", abstract: "Questions about a recorded history, answered as in the app"
    )

    @Option(name: .long, help: "The history (JSONL, as the app writes it).")
    var history: String

    @Option(name: .long, help: "One question a line.")
    var questions: String

    func run() throws {
        try benchHistory(history: URL(fileURLWithPath: history), questions: URL(fileURLWithPath: questions))
    }
}

struct BenchSpeed: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "speed",
        abstract: "Measure the cascade the way the baseline harness measures it"
    )

    @Option(name: .long, help: "Runs per scenario.")
    var runs: Int = 30

    @Option(name: .long, help: "Seed, recorded with the results (timings are real, not simulated).")
    var seed: UInt64 = 1

    @Option(name: .long, help: "Label for the default output path.")
    var label = "speed"

    @Option(name: .long, help: "Output path (default: bench/results/speed-<label>.json).")
    var out: String?

    @Option(name: .long, help: "Tree file for the search scenario.")
    var tree: String?

    @Option(name: .long, help: "Tree file for the click scenario.")
    var treeNoSearch: String?

    @Option(name: .long, help: "Screenshot the click scenario grounds against.")
    var image = "tests/fixtures/bench-ui.png"

    @Option(name: .long, help: "Minimum model self-score (P) to accept a pick.")
    var threshold: Double = 0.9

    @Flag(name: .long, help: "Reuse the grounding of an unchanged screenshot (round 10).")
    var visionCache = false

    func run() throws {
        try benchSpeed(
            SpeedArgs(
                runs: runs, seed: seed, label: label,
                out: out.map { URL(fileURLWithPath: $0) },
                tree: tree.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) },
                treeNoSearch: treeNoSearch.map { resolveRelative($0) ?? URL(fileURLWithPath: $0) },
                image: resolveRelative(image) ?? URL(fileURLWithPath: image),
                threshold: threshold, visionCache: visionCache
            )
        )
    }
}

