import Foundation
import Testing

@testable import SkyfallCore
@testable import SkyfallSession

@Suite struct TidyTests {
    @Test("a plan is carried out and taken back, whatever was there before")
    func thereAndBack() async throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("tidy-\(UUID().uuidString)")
        defer { try? files.removeItem(at: folder) }
        try files.createDirectory(at: folder.appendingPathComponent("Santé"), withIntermediateDirectories: true)
        try "old".write(to: folder.appendingPathComponent("Santé/a.txt"), atomically: true, encoding: .utf8)
        for name in ["a", "b", "c"] { try name.write(to: folder.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8) }
        func all() throws -> [String] { try files.subpathsOfDirectory(atPath: folder.path).sorted() }
        let before = try all()
        let plan = Tidy.sorted([("a", "Santé"), ("b", "Factures"), ("c", nil)].map { (folder.appendingPathComponent("\($0.0).txt"), $0.1) }, in: folder) { files.fileExists(atPath: $0.path) }
        let done = await Task.detached { DeskControls.move(plan) }.value
        #expect(done.problem == nil)
        #expect(try all() == ["Factures", "Factures/b.txt", "Santé", "Santé/a 2.txt", "Santé/a.txt", "c.txt"].sorted())
        #expect(try String(contentsOf: folder.appendingPathComponent("Santé/a.txt"), encoding: .utf8) == "old")
        let last = try #require(await DeskControls.lastTidy)
        let back = await Task.detached { DeskControls.putBack(last) }.value
        #expect(back.problem == nil)
        #expect(try all() == before)
    }
}
