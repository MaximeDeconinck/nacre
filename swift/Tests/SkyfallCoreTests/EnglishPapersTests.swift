import Foundation
import Testing
@testable import SkyfallCore

/// Bills, quotes and papers in English, British and American: what the code
/// reads in them. What the models do is measured by the benches.
@Suite struct EnglishPapersTests {
    private func english<T>(_ work: () throws -> T) rethrows -> T { try Tongue.$fixed.withValue(.english) { try work() } }
    private func french<T>(_ work: () throws -> T) rethrows -> T { try Tongue.$fixed.withValue(.french) { try work() } }
    private let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 1))!

    @Test func whatIsPaid() {
        let paid: [(String, Int)] = [
            ("Subtotal excluding VAT £27.49\nVAT at 20% £5.50\nTotal to pay £32.99", 3_299),
            ("Account number: 5590 1177 02\nPrevious balance $208.77\nPayment received -$208.77\nCurrent charges $154.31\nTotal amount due $154.31", 15_431),
            // Last month's bill is not paid twice.
            ("Balance brought forward from last bill £32.99\nCharges on this bill including VAT £35.98\nTotal to pay now £68.97", 3_598),
            // Nor is a price what is left of it.
            ("Total including VAT £1,249.90\nDeposit paid on 20 October £400.00\nBalance due £849.90", 124_990),
            ("SUBTOTAL 15.55\nTAX 0.95\nTOTAL $16.50\nCASH 20.00\nCHANGE 3.50", 1_650),
            ("Order total: £549.00\nof which VAT £91.50", 54_900),
            ("Total for this bill £118.64\nPrice per litre: £0.0029", 11_864),
        ]
        for (text, cents) in paid { #expect(English.amount(in: text) == cents, "\(text)") }
    }

    @Test func aFrenchPaperForAnEnglishRequest() {
        let bill = "Voltéa Énergie\nVotre facture d'électricité du 12 mai 2026\nTVA 16,03 €\nTotal TTC 1 096,15 €\nPrélevé le 28 mai 2026"
        #expect(!English.isPaper(bill))
        #expect(english { Pile.amount(in: bill) } == 109_615)
        #expect(english { Pile.day(in: bill) }.map { [$0.day, $0.month, $0.year] } == [12, 5, 2026])
        let quote = "Your electricity bill, 14 January 2026\nTotal amount due £1,131.42"
        #expect(French.plain(french { Pile.amount(in: quote) }.map(String.init) ?? "") == ["113142"])
    }

    @Test func monthOrDayFirst() {
        func read(_ text: String) -> [Int]? { English.day(in: text, now: now).map { [$0.day, $0.month, $0.year] } }
        #expect(read("Total $96.50\nDate: 03/04/2026") == [4, 3, 2026])
        #expect(read("Total £96.50\nDate: 03/04/2026") == [3, 4, 2026])
        #expect(read("Date: 03/21/2026") == [21, 3, 2026])
        #expect(read("Order placed 28 August 2026\nInvoice date 30 August 2026") == [30, 8, 2026])
        #expect(read("Statement date: February 9, 2026\nDue date: February 28, 2026") == [9, 2, 2026])
    }

    @Test func howLong() {
        // As a PDF gives it: three lines in one.
        let quote = "Total £7,840.00 Work will take 12 days All work guaranteed for 10 years 20% deposit"
        #expect(English.length(in: quote, isWarranty: false) == "12 days")
        #expect(English.length(in: quote, isWarranty: true) == "10 years")
        #expect(English.length(in: "Time to complete: 4 days Warranty: 10 years 30% deposit on signing", isWarranty: true) == "10 years")
        #expect(English.length(in: "Allow 1 week for the job Good for 60 days", isWarranty: true) == nil)
        #expect(English.length(in: "Area covered 1,030 sq ft Total price $3,985.00 Allow 1 week for the job Good for 60 days", isWarranty: false) == "1 week")
        #expect(English.length(in: "Lead time: 6 weeks 5-year guarantee", isWarranty: true) == "5 years")
        #expect(English.days("2 to 3 weeks") == 21 && English.days("ten working days")! > English.days("10 days")!)
    }

    @Test func amountsInTheirOwnMoney() {
        #expect(Coin.of("Total $1,284.16").write(128_416) == "$1,284.16")
        #expect(Coin.of("Total £12").write(1_250) == "£12.50")
        #expect(Coin.of("Total 12,50 €") == .euro)
    }
}
