import Foundation

// ---------------------------------------------------------------------------
// EnglishAsking: what LFM3 is told, with its examples, when it reads a page or
// a goal for a request in English
//
// The twins of the French prompts in D1Model.swift.
// ---------------------------------------------------------------------------

extension English {
    static func asking(_ page: String, _ said: String) -> String { "Text:\n\(page.prefix(6_000))\n\nRequest: \"\(said)\"\nWhat has to be taken from the text?" }
    static let taking = "You copy, word for word, from a text the piece of information a request needs. You answer with that alone, short, without a sentence."
    static let takingExamples = [
        (asking("Christmas market\nOpen 5 to 24 December\nParking: £4 a day, £2 after 6pm", "note how much parking is in the evening"), "£2 after 6pm"),
        (asking("Nadia: what did you read this summer?\nLeo: Clear Hours by Paul Vasser, you'd like it", "search for the book Leo recommends"), "Clear Hours"),
        (asking("Contacts\nReception: (555) 014-7120\nEmergencies: (555) 014-7199\nhello@clinic.example.com", "send the emergency number to Sam"), "(555) 014-7199"),
        (asking("Rent $640\nUtilities $55\nTotal due before the 5th: $695", "put what I owe in the spreadsheet"), "$695"),
    ]

    static func askingName(_ page: String, _ thing: String) -> String { "Text:\n\(page.prefix(6_000))\n\nWhat is \(thing) called?" }
    static let naming = "You give the proper name of a thing a text speaks of, as it is written there. You answer with that name alone: no address, no sentence."
    static let namingExamples = [
        (askingName("Lunch on Saturday at Lucy's Table, 3 Market Place, York YO1 8AB. Book on 01904 496 010.", "this café"), "Lucy's Table"),
        (askingName("Review: \"The Night of the Elders\", the second novel by Ivan Morrow\nPublished 4 May", "this book"), "The Night of the Elders"),
        (askingName("Stays by the sea\nBellerive House ***\n12 Pine Walk, Carmel, CA 93923\n$120 a night", "this hotel"), "Bellerive House"),
    ]
}
