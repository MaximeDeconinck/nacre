import Foundation
import Testing
@testable import SkyfallCore

/// What must be certain once d1 has chosen a tool for a request in English:
/// what it is about, over which months, and whether something is only asked.
@Suite struct EnglishPicksTests {
    private func english<T>(_ work: () throws -> T) rethrows -> T { try Tongue.$fixed.withValue(.english) { try work() } }
    private let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 3, day: 14))!

    @Test func overWhichMonths() {
        func when(_ said: String) -> Pile.When? { english { ToolPick.when(said, now: now) } }
        #expect(when("how much did I spend on electricity this year") == Pile.When(year: 2026))
        #expect(when("and in November?") == Pile.When(year: 2025, month: 11))
        #expect(when("what have we paid since January") == Pile.When(year: 2026, month: 1, isSince: true))
        #expect(when("the bills from last month") == Pile.When(year: 2026, month: 2))
        #expect(when("what did I spend in 2024") == Pile.When(year: 2024))
        // A verb, and nothing about time.
        #expect(when("may I see the water bill") == nil && when("which bill is the biggest") == nil)
    }

    @Test func whatItIsAbout() {
        english {
            #expect(ToolPick.spentOn("how much did I spend on electricity this year") == "electricity")
            #expect(ToolPick.spentOn("how much has the car cost me this year") == "car")
            #expect(ToolPick.spentOn("how much did I spend altogether") == nil)
            #expect(ToolPick.next("and the broadband?") == "broadband" && ToolPick.next("what about water?") == "water")
            #expect(ToolPick.next("And water, where are we at?") == "water" && ToolPick.next("and water, what are we up to") == "water" && ToolPick.next("and where are we now?") == nil)
            #expect(ToolPick.next("and what time does it close?") == nil)
            #expect(English.billFor("show me the biggest electricity bill") == "electricity" && English.billFor("the last bill from the dentist") == "dentist")
            #expect(English.billFor("which bill is the biggest") == nil)
        }
    }

    @Test func askedOrOrdered() {
        english {
            #expect(ToolPick.onlyAsks("when does my contract end?") && ToolPick.onlyAsks("which of these is the cheapest"))
            #expect(!ToolPick.onlyAsks("where is the sharing and click it") && ToolPick.onlyAsks("where is Find and Replace"))
            #expect(!ToolPick.onlyAsks("can you delete it?") && !ToolPick.onlyAsks("put all these bills in a spreadsheet"))
            #expect(ToolPick.meansOneOfThem("which one is closest to the station") && ToolPick.meansOneOfThem("do any of them ask for a deposit"))
            #expect(ToolPick.isOwn("when does my contract end") && !ToolPick.isOwn("when does the shop close"))
            #expect(English.end("the oldest bill") == .oldest && English.end("my latest bill") == .latest && English.end("the cheapest one") == .least && English.end("which bill is the biggest") == .most)
            #expect(English.with("fill in this form with my electricity bill") != nil && English.with("fill in this form with my papers") == nil)
        }
    }

    @Test func twoToolsThatAreClose() {
        #expect(English.sure(.read, "how much did the plumber cost me", title: nil) == .total)
        #expect(English.sure(.sort, "give them proper names", title: nil) == .rename)
        #expect(English.sure(.extreme, "which of these builders is the cheapest", title: nil) == .quotes)
        #expect(English.sure(.read, "when does the lease end", title: nil) == .read)
    }

    /// The same pages, a question each: what is not that, and what is denied.
    @Test func whatALineDenies() {
        #expect(English.deniesIt("No parking", "do any of them have free parking?") && !English.deniesIt("Free parking", "do any of them have free parking?"))
        #expect(!English.deniesIt("Cats welcome, no dogs", "which one takes cats?") && English.deniesIt("Cats welcome, no dogs", "which one takes dogs?"))
        #expect(English.deniesIt("Breakfast £12 per person", "is there one that includes breakfast?") && !English.deniesIt("Breakfast £12 per person", "is there one that does breakfast?"))
        #expect(!English.deniesIt("Non-refundable", "is there one you can't cancel"))
        #expect(English.listed(["A", "B", "C"]) == "A, B and C" && English.listed(["A", "B"]) == "A and B")
    }

    @Test func titlesOfTheTable() {
        let pages = ["Aldo 14\n$949.00", "Corvid Book\n$799.00"]
        #expect(English.tabColumns(["Laptop", "Product name (or model)", "Rating/reviews"], pages) == ["Laptop", "Price", "Rating"])
        #expect(English.tabColumns(["Flat", "Rent", "Town"], pages) == ["Flat", "Rent", "Town"])
        #expect(English.tabColumns(["Job", "Town"], ["Baker\nLeeds", "Cook\nYork"]) == ["Job", "Town"])
    }
}
