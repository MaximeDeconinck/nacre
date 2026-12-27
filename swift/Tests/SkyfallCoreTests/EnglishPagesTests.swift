import Foundation
import Testing
@testable import SkyfallCore

/// Prices, recipes, tables and tabs asked in English.
@Suite struct EnglishPagesTests {
    private func english<T>(_ work: () throws -> T) rethrows -> T { try Tongue.$fixed.withValue(.english) { try work() } }

    @Test func recipesForMore() {
        #expect(English.scaled("1 1/2 cups (180 g) flour", 2) == "3 cups (360 g) flour")
        #expect(English.scaled("2 (15 oz) cans kidney beans", 0.5) == "1 (15 oz) can kidney beans")
        #expect(English.scaled("1 onion", 3) == "3 onions")
        #expect(English.scaled("3/4 cup sugar", 2) == "1 1/2 cups sugar")
        #expect(English.scaled("500ml stock", 2.5) == "1250ml stock")
        #expect(English.scaled("½ tsp salt", 2) == "1 tsp salt")
        for (said, count) in [("and for eight people?", 8), ("what about for 12?", 12), ("the ingredients for 3 people", 3), ("make it for two", 2)] { #expect(English.recipeWish(said)?.people == count, "\(said)") }
        for said in ["find me a hotel for two people", "book a table for four", "how much is it for two nights"] { #expect(English.recipeWish(said) == nil, "\(said)") }
    }

    @Test func whenItIsReady() {
        let page = "Prep time: 20 mins\nCook time: 1 hr 10 mins\nServes 4"
        #expect(English.ready("if I start at 6, what time will it be ready?") { page } == "At about 7:30: 20 minutes prep, 1 hour and 10 minutes cooking.")
        #expect(English.ready("I want to eat at 8pm, when should I start?") { page } == "Start at about 6:30pm: 20 minutes prep, 1 hour and 10 minutes cooking.")
        #expect(English.ready("what time does it close") { page } == nil)
    }

    @Test func pricesWithACommaOrNot() {
        #expect(Counting.price("$1,249.90") == 1249.9 && Counting.price("£1,450") == 1450)
        #expect(Counting.price("1 249,90 €") == 1249.9 && Counting.price("17,50 €") == 17.5)
        #expect(English.budget("I've got £30 max, what can I get?") == 30 && English.budget("anything under twenty five dollars") == 25)
        #expect(English.budget("I have 2 kids, what can we do") == nil)
        #expect(english { Counting.instalments("if I pay in three instalments how much is each one") { "Total to pay £100.00" } } == "£100 in 3 payments: £33.33 each, and £33.34 for the last.")
    }

    @Test func columnsAsked() {
        #expect(English.columns("put these trains in a table with the departure time, the arrival time and the price") == ["Train", "Departure time", "Arrival time", "Price"])
        #expect(English.columns("make a table of these laptops with their price and battery life") == ["Laptop", "Price", "Battery life"])
        #expect(English.tableApp("put these bikes in Excel") == nil || English.tableApp("put these bikes in an Excel sheet") == "Excel")
        #expect(English.tableApp("make a table of these lamps") == "Numbers" && English.tableApp("book a table for two") == nil && English.tableApp("copy this table into Numbers") == nil)
        #expect(PageTable.signed("23.40", on: "tolls $23.40, bikes $48") == "$23.40" && PageTable.signed("12", on: "gate 12") == "12")
    }

    @Test func tabsCompared() {
        #expect(English.tabsWish("compare my open tabs") != nil && English.tabsWish("compare these two phones") == nil)
        #expect(English.tabsWish("compare the hotels in my tabs by price and rating")?.columns == ["Price", "Rating"])
        #expect(English.pricedAt("show me the one at £94") == 94 && English.pricedAt("open the $249 one") == 249 && English.pricedAt("how much is the first one") == nil)
        #expect(English.wantsLeast("which one is closest to the station") == true && English.wantsLeast("which one is the most expensive") == false && English.wantsLeast("which one has a pool") == nil)
        #expect(English.measure("0.6 miles from the station").map { Int($0.value) } == 965)
    }

    @Test func filesOfAFolder() {
        let finder = FrontAppInfo(name: "Finder", bundleId: "com.apple.finder")
        func command(_ said: String) -> String? { English.fileCommand(said, front: finder) }
        #expect(command("sort these by size") == "trie les fichiers par taille")
        #expect(command("rename the file budget to budget 2026") == "renomme budget en budget 2026")
        #expect(command("put all the invoices in a folder called Taxes") == "mets les invoices dans un dossier qui s'appelle Taxes")
        #expect(command("sort these files") == nil && command("give them proper names") == nil)
        #expect(English.fileCommand("sort by price", front: FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari")) == nil)
    }

    @Test func wordsOfAPicture() {
        #expect(English.pictureWish("copy the text from this picture", pictured: false) == .text)
        #expect(English.pictureWish("copy the text", pictured: false) == nil && English.pictureWish("copy the text", pictured: true) == .text)
        #expect(English.pictureWish("put this table in Excel", pictured: true) == .table(into: "Excel"))
    }
}
