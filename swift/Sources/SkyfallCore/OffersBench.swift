import AppKit
import Foundation

/// What the pages of a folder list, each kept as it was read from the browser;
/// `window`: reads the one with this title now, and keeps it there.
public func benchOffers(folder: URL, window: String?, name: String?, verbose: Bool) throws {
    if let window, let name {
        guard let browser = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Safari").first else { return print("Safari is not open") }
        let started = Date()
        guard let tree = Offers.tree(pid: browser.processIdentifier, window: window) else { return print("no page in “\(window)”") }
        print(String(format: "read in %.2f s", Date().timeIntervalSince(started)))
        try JSONEncoder().encode(tree).write(to: folder.appendingPathComponent(name + ".json"))
    }
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" && (name == nil || $0.deletingPathExtension().lastPathComponent == name) }
    for file in files.sorted(by: { $0.path < $1.path }) {
        let offers = Offers.offers(in: try JSONDecoder().decode(Offers.Node.self, from: Data(contentsOf: file)))
        let priced = offers.filter { $0.price != nil }.count, rated = offers.filter { $0.rating != nil }.count, linked = offers.filter { $0.address != nil }.count
        print("\(file.deletingPathExtension().lastPathComponent): \(offers.count) offers, \(priced) with a price, \(rated) with a rating, \(linked) with an address")
        for offer in verbose ? offers[...] : offers.prefix(3) {
            print("   \(offer.name.prefix(70)) | \(offer.price ?? "-") | \(offer.rating ?? "-") | \(offer.reviews.map(String.init) ?? "-") | \(offer.details.map { "\($0.name)=\($0.text)" }.joined(separator: " ; ").prefix(110)) | \(offer.address?.prefix(80) ?? "-")")
        }
    }
}

/// Searches in the Safari window in front, one after the other, with the time
/// each part takes; it has to be a private one.
public func benchLookup(site: String, things: [String], kind: String?) throws {
    guard let site = Lookup.Site(rawValue: site), let browser = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Safari").first else { return print("no such site, or Safari is not open") }
    let pid = browser.processIdentifier
    guard BrowserTab.isPrivate(pid: pid) else { return print("the window of Safari in front is not a private one") }
    let plan = Lookup.plan([[kind ?? "Article"]] + things.map { [$0] }, on: site)
    for line in plan?.lines ?? [] {
        guard let address = site.address(of: line.search) else { continue }
        let start = Date(), before = BrowserTab.address(pid: pid)
        let went = BrowserTab.go(to: address, pid: pid), gone = Date()
        let arrived = BrowserTab.settled(pid: pid, not: before, whole: !site.isShop), there = Date()
        let offers = BrowserTab.offers(pid: pid), read = Date()
        let figures = Lookup.figures(line, in: offers)
        print(String(format: "%@ | address %.1f s, page %.1f s, offers %.1f s | %@ | %d offers, %@", line.name, gone.timeIntervalSince(start), there.timeIntervalSince(gone), read.timeIntervalSince(there), went && arrived ? "ok" : "no page", offers.count,
            figures.map { "\($0.count) fit, median \($0.median), \($0.low) to \($0.high), first: \($0.first.name.prefix(80)) \($0.first.price ?? "")" } ?? "none fits"))
    }
}

/// How long the page in front takes to be read, and to be understood.
public func benchReading() {
    guard let browser = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Safari").first, BrowserTab.isPrivate(pid: browser.processIdentifier) else { return print("the window of Safari in front is not a private one") }
    for _ in 0..<4 {
        let start = Date()
        guard let tree = Offers.tree(pid: browser.processIdentifier) else { return print("no page") }
        let read = Date(), offers = Offers.offers(in: tree), done = Date()
        func count(_ node: Offers.Node) -> Int { 1 + node.children.reduce(0) { $0 + count($1) } }
        print(String(format: "%d elements in %.2f s, %d offers in %.2f s", count(tree), read.timeIntervalSince(start), offers.count, done.timeIntervalSince(read)))
    }
}
