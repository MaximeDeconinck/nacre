import Foundation
import Testing
@testable import SkyfallCore

@Suite struct DrawingTests {
    @Test("What is asked to be drawn, and around what", arguments: [
        ("entoure le total", ScreenMark.Shape.circle, Drawing.Target.named("le total")), ("tu peux entourer tous les prix ?", .circle, .all(.amount)),
        ("souligne les dates", .underline, .all(.date)), ("encadre les boutons", .box, .controls(["AXButton", "AXPopUpButton", "AXMenuButton"])),
        ("mets une flèche sur Commander", .arrow, .named("Commander")), ("dessine un cœur au milieu de l'écran", .heart, .spot(x: 0.5, y: 0.5)),
        ("dessine une étoile en haut à droite", .star, .spot(x: 0.8, y: 0.25)), ("efface les dessins", .circle, .nothing),
    ])
    func read(_ request: String, _ shape: ScreenMark.Shape, _ target: Drawing.Target) {
        let drawing = Drawing.read(request)
        #expect(drawing?.shape == shape && drawing?.target == target, "\(String(describing: drawing))")
    }

    @Test("Other requests are none", arguments: [
        "ajoute une étoile à ce dépôt GitHub", "mets un mail à Paul", "supprime le message", "fais une croix dans la case", "efface tout", "enlève la ligne 3", "ajoute une ligne au tableau", "fais défiler", "annote",
    ])
    func other(_ request: String) { #expect(Drawing.read(request) == nil, "\(String(describing: Drawing.read(request)))") }

    @Test("Figures, pictures and words over the screen", arguments: [
        ("Dessine un petit smiley sur mon écran", ScreenMark.Shape.smiley, nil as String?, 1, 90.0), ("dessine-moi un mouton", .emoji, "🐑", 1, 150), ("dessine une fusée", .emoji, "🚀", 1, 150),
        ("dessine trois grandes étoiles bleues en haut", .star, nil, 3, 300), ("tu peux dessiner un sapin de Noël ?", .emoji, "🎄", 1, 150), ("mets un smiley triste sur l'écran", .sad, nil, 1, 150),
        ("écris bravo en grand sur l'écran", .words, "Bravo", 1, 300), ("dessine des cœurs", .heart, nil, 3, 150), ("gribouille une spirale", .spiral, nil, 1, 150),
    ])
    func figures(_ request: String, _ shape: ScreenMark.Shape, _ text: String?, _ count: Int, _ size: Double) {
        let drawing = Drawing.read(request)
        #expect(drawing?.shape == shape && drawing?.note == text && drawing?.count == count && drawing?.size == size, "\(String(describing: drawing))")
    }

    @Test("Several stand in a row on the screen, each in its colour") func row() {
        let marks = Drawing.read("dessine un soleil jaune et une maison rouge en bas à droite")?.marks(on: [], screen: (1000, 800)) ?? []
        #expect(marks.map(\.shape) == [.sun, .house] && marks.map(\.color) == ["jaune", "rouge"])
        #expect(marks.allSatisfy { $0.x >= 0 && $0.x + $0.width <= 1000 && $0.y > 400 })
    }

    @Test("What cannot be drawn is said, and another order is left alone") func unknown() {
        #expect(Drawing.read("dessine un organigramme")?.target == .unknown("un organigramme"))
        for other in ["dessine un smiley et ouvre Notes", "écris bonjour", "affiche les photos à l'écran", "ajoute un cœur à cette photo", "fais une capture de l'écran", "mets une photo sur l'écran d'accueil"] {
            #expect(Drawing.read(other) == nil, "\(other): \(String(describing: Drawing.read(other)))")
        }
    }

    @Test("A note goes with its mark") func note() {
        #expect(Drawing.read("annote le total : à vérifier") == Drawing(shape: .box, target: .named("le total"), note: "à vérifier"))
    }

    @Test("Every price on the page is marked once") func prices() {
        func text(_ label: String, _ y: Double) -> Element { Element(id: "\(y)", role: "AXStaticText", label: label, x: 10, y: y, width: 90, height: 18, enabled: true) }
        let page = [text("Chaise 45 €", 10), text("Livraison offerte", 40), text("12,50 €", 70), text("12,50 €", 71)]
        let marks = Drawing(shape: .circle, target: .all(.amount)).marks(on: page, screen: (1000, 800))
        #expect(marks.map(\.y) == [10, 70])
        #expect(Drawing(shape: .circle, target: .named("la livraison")).marks(on: page, screen: (1000, 800)).map(\.y) == [40])
        #expect(Drawing(shape: .circle, target: .named("le stock")).marks(on: page, screen: (1000, 800)).isEmpty)
    }
}

@Suite struct AppChoiceTests {
    @Test("The app for a kind of task", arguments: [
        ("utilise Apple Mail pour les mails", AppChoice.Task.mail, "Apple Mail"), ("pour les itinéraires, utilise toujours Google Maps", .maps, "Google Maps"),
        ("à partir de maintenant utilise Chrome pour ouvrir les liens", .web, "Chrome"), ("cherche toujours sur Ecosia", .search, "Ecosia"), ("mets toujours mes notes dans Bear", .notes, "Bear"),
    ])
    func read(_ said: String, _ task: AppChoice.Task, _ name: String) throws {
        guard case .add(let order)? = StandingOrders.read(said) else { return #expect(Bool(false), "\(said)") }
        #expect(AppChoice.read(order) == AppChoice(task: task, name: name))
    }

    @Test("For this once, it is no order", arguments: ["utilise Chrome pour ce lien", "ouvre Mail", "écris un mail à Paul", "cherche des chaussures sur Vinted", "utilise la calculette", "mets la note dans le dossier Recettes"])
    func once(_ said: String) { #expect(StandingOrders.read(said) == nil) }

    @Test("Places and searches go where the person wants, unless they say another") func adapted() {
        let orders = StandingOrders(["Utilise Google Maps pour les itinéraires", "Cherche toujours sur Ecosia"])
        #expect(orders.adapted(.openURL(url: "maps://?daddr=Lyon", browser: nil), request: "itinéraire vers Lyon").description == "open \"" + "https://www.google.com/maps/dir/?api=1&destination=Lyon" + "\"")
        #expect(orders.adapted(.openURL(url: "maps://?q=Lyon", browser: nil), request: "montre Lyon dans Plans").description == "open \"" + "maps://?q=Lyon" + "\"")
        #expect(orders.adapted(.openURL(url: "https://www.google.com/search?q=pain", browser: nil), request: "cherche du pain").description == "open \"" + "https://www.ecosia.org/search?q=pain" + "\"")
        #expect(orders.writing.isEmpty)
    }

    @Test("The newest choice for a task replaces the one before") func replaced() {
        var orders = StandingOrders(["Cherche toujours sur Ecosia"])
        _ = orders.apply(.add("Utilise Qwant pour les recherches"))
        #expect(orders.all == ["Utilise Qwant pour les recherches"])
        #expect(orders.apply(.add("Utilise Zorglub42 pour les mails")).contains("Je ne trouve pas"))
        #expect(orders.all.count == 1)
    }
}

@Suite struct ProjectTests {
    private let now = Date(timeIntervalSince1970: 1_798_100_000)

    @Test("What a project is about", arguments: [
        ("organise mon week-end à Lille", "week-end à Lille"), ("je pars randonner dans le Vercors, prépare tout", "randonner dans le Vercors"),
        ("prépare l'anniversaire de ma fille samedi", "anniversaire de ma fille"), ("je veux apprendre à faire du pain", "faire du pain"), ("Bon, mes impôts, je n'y comprends rien", "impôts"),
    ])
    func about(_ request: String, _ query: String) { #expect(Project.query(request) == query) }

    @Test("A search with a name, a month or a number nobody said is not kept") func search() {
        #expect(Project.kept("idées pique-nique Lyon", for: "prépare mon pique-nique à Lyon") == "idées pique-nique Lyon")
        #expect(Project.kept("suggestions week-end Lille mai", for: "organise mon week-end à Lille") == nil)
        #expect(Project.kept("canapé style Rome", for: "aide-moi à trouver un canapé") == nil)
        #expect(Project.kept("tendances meubles", for: "aide-moi à trouver un canapé") == nil)
    }

    @Test("The steps are in the person's words, with a date only when they gave one") func steps() {
        let with = Project.steps("prépare l'anniversaire de ma fille samedi", video: 0.2, goes: 0.1, list: 0.9, things: ["Choisir un gâteau", "Inviter les copains"], now: now)
        #expect(with.count == 3)
        #expect(with.contains { if case .event = $0 { true } else { false } })
        let trip = Project.steps("organise mon week-end à Lille", video: 0.2, goes: 0.9, list: 0.1, things: [], now: now)
        #expect(trip.contains(.visit("maps://?q=Lille", "Montrer Lille dans Plans")))
        #expect(!trip.contains { if case .event = $0 { true } else { false } })
        #expect(isYesNoQuestion(Project(steps: trip).question))
    }

    @Test("A list keeps short lines without invented names") func things() {
        #expect(Project.things("- Choisir le parc\nRéserver chez Marcel\nAppeler le 06\n- Choisir le parc\nVoulez-vous plus ?", for: "pique-nique") == ["Choisir le parc"])
    }
}
