import Foundation
import Testing
@testable import SkyfallCore

/// What people say after a request, from the trial of 240 ordinary phrases.
struct ConversationTests {
    @Test("Words that go on from a question take it and its answer along")
    func exchange() {
        let price = Conversation(request: "avec la carte, la place revient à combien ?", answer: "7,20 €.", at: 0)
        #expect(price.exchange(before: "et pour deux personnes sans la carte ?", now: 1_000)?.answer == "7,20 €.")
        #expect(price.exchange(before: "ouvre Notes", now: 1_000) == nil)
        #expect(price.exchange(before: "et pour deux personnes ?", now: 10_000_000) == nil)
        #expect(Conversation(request: "monte le son", answer: nil, at: 0).exchange(before: "et la lumière ?", now: 1_000) == nil)
        let last = Exchange(question: "combien pour un enfant ?", answer: "6,50 €.")
        #expect(Writer.goesOnCounting("et avec les lunettes ?", after: last))
        #expect(!Writer.goesOnCounting("et avec les lunettes ?", after: nil))
        #expect(!Writer.goesOnCounting("et le dimanche ?", after: Exchange(question: "à quelle heure ça ferme ?", answer: "À 19 h.")))
    }

    @Test(arguments: [
        ("monte le son", "encore, je suis un peu sourd", "monte le son"), ("monte le son", "ouh là non c'est trop fort", "baisse le son"),
        ("baisse le son", "un peu moins quand même", "monte le son"), ("mets plus de lumière sur l'écran, augmente la luminosité", "un peu moins quand même", "baisse la luminosité"),
        ("passe en mode sombre", "ah non j'aime pas, remets en blanc", "passe en mode clair"),
        ("mets un minuteur de trois minutes", "il reste combien ?", "il reste combien de temps au minuteur"), ("mets un minuteur de trois minutes", "non mets plutôt cinq minutes", "change le minuteur pour 5 minutes"),
        ("il est quelle heure ?", "et à New York ?", "il est quelle heure à new york"), ("descends un peu", "encore, encore un peu", nil),
        ("descends un peu", "encore un peu", "descends un peu"), ("descends un peu", "non trop bas", "remonte un peu"),
        ("il va pleuvoir à Nantes demain ?", "et dimanche ?", "quel temps fait-il dimanche à Nantes"), ("quel temps fait-il à Lyon", "et à Brest ?", "quel temps fait-il à brest"),
        ("itinéraire de Bordeaux à Toulouse en voiture", "et en train ?", "itinéraire de Bordeaux à Toulouse en train"),
        ("mets sur pause deux secondes", "vas-y remets", "relance la vidéo"), ("monte le son", "ouvre Safari", nil), ("ouvre Notes", "encore", nil), ("passe en mode sombre", "cherche une recette de crêpes", nil),
    ] as [(String, String, String?)])
    func aFollowUpIsSaidInFull(before: String, said: String, full: String?) {
        #expect(Conversation(request: before, answer: nil, at: 0).complete(said, now: 5000) == full, "\(before) → \(said)")
    }

    @Test func aSumGoesOn() {
        let sum = Conversation(request: "dix-sept fois vingt-trois", answer: "17 × 23 = 391", at: 0)
        #expect(sum.complete("et si j'enlève quarante", now: 9) == "calcule 391 - 40")
        #expect(sum.complete("et divisé par deux ?", now: 9) == nil || sum.complete("divise par deux", now: 9) == "calcule 391 / 2")
        #expect(Arithmetic("calcule 391 - 40")?.answer == "391 − 40 = 351")
    }

    @Test func itIsForgottenAfterAWhile() {
        #expect(Conversation(request: "monte le son", answer: nil, at: 0).complete("encore", now: 400_000) == nil)
    }

    @Test(arguments: [
        ("c'est quoi la capitale de l'Australie ?", "et y a combien d'habitants là-bas ?", "y a combien d'habitants à la capitale de l'Australie ?"),
        ("elle fait combien de mètres la tour Eiffel ?", "et elle a été construite en quelle année ?", "la tour Eiffel a été construite en quelle année ?"),
        ("clique sur Gustave Eiffel", "et lui il est mort quand ?", "Gustave Eiffel est mort quand ?"),
        ("cherche le numéro de la mairie de Tours", "elle est ouverte le samedi ?", "la mairie de Tours est ouverte le samedi ?"),
        ("cherche le numéro de la mairie de Tours", "va sur leur site, le vrai", "va sur le site de la mairie de Tours"),
        ("trouve-moi une bouilloire à moins de trente euros", "plutôt une en inox", "trouve-moi une bouilloire à moins de trente euros en inox"),
        ("cherche une recette de gratin dauphinois", "et ça reste combien de temps au four déjà", "combien de temps au four gratin dauphinois ?"),
        ("c'est qui Victor Hugo ?", "il a écrit quoi de connu ?", "Victor Hugo a écrit quoi de connu ?"), ("c'est qui Victor Hugo ?", "il fait quel temps ?", nil),
        ("fais-moi un nouveau dossier sur le bureau, appelle-le essaisurvole", "ouvre-le", "ouvre le dossier essaisurvole"), ("mets un minuteur de trois minutes", "ouvre-le", nil), ("mets-moi du jazz sur YouTube", "non plutôt du classique", "cherche du classique sur youtube"),
        ("va sur le site de la SNCF", "mets la fenêtre à gauche", nil), ("passe en mode sombre", "c'est quoi le plus grand lac de France ?", nil), ("ouvre Notes", "écris qu'il faut acheter du pain", nil),
    ] as [(String, String, String?)])
    func pronounsTakeTheWordsOfThePerson(before: String, said: String, full: String?) {
        let got = Conversation(request: before, answer: nil, at: 0).complete(said, now: 9)
        #expect(got == full, "\(got ?? "nil") | \(Conversation.subject(of: before) ?? "no subject") | \(Conversation.mayLean(said))")
    }

    @Test func theSubjectOutlivesAScroll() {
        let first = Conversation(request: "cherche la mairie de Tours", answer: nil, at: 0)
        #expect(Conversation(request: "descends un peu", answer: nil, at: 9, after: first).complete("elle est ouverte ?", now: 20) == "la mairie de Tours est ouverte ?")
    }

    @Test(arguments: [
        ("on est sept et l'addition c'est deux cent quarante, chacun donne combien", "Ça fait 34,29 € chacun."), ("un pantalon à soixante euros avec moins trente pour cent, ça fait combien", "Ça fait 42 €, soit 18 € de moins."), ("l'addition fait 90 euros on est 3 ça fait combien chacun", "Ça fait 30 € chacun."),
    ])
    func aBillIsShared(said: String, answer: String) {
        guard case .answer(let text)? = Everyday.instant(said, elements: [], front: nil)?.steps.first else { Issue.record("\(said)"); return }
        #expect(text == answer)
    }

    @Test(arguments: [
        ("mets le truc tout noir là, le mode nuit", "local.survole.mac:dark/on"), ("arrête le minuteur c'est bon", "local.survole.mac:timer/stop"),
        ("remets le son à la moitié", "local.survole.mac:volume/50"),
    ])
    func chattyOrdersAreOrders(said: String, address: String) {
        guard case .openURL(let url, _)? = Everyday.instant(said, elements: [], front: nil)?.steps.first, let control = MacControl(address: url) else { Issue.record("\(said)"); return }
        #expect(control == (address.contains("dark") ? .dark(true) : address.contains("stop") ? .stopTimers : .volume(50)))
    }

    @Test func aFolderNamedAfterwards() {
        let steps = Everyday.instant("fais-moi un nouveau dossier sur le bureau, appelle-le essaisurvole", elements: [], front: nil)?.steps ?? []
        #expect(steps.contains { if case .type(let text, _) = $0 { text == "Essaisurvole" } else { false } })
    }

    @Test(arguments: [
        ("bon tant pis, retourne en arrière et va dans la rubrique sport", "retourne en arrière et va dans la rubrique sport"), ("ferme cet onglet, juste celui-là", "ferme cet onglet"),
        ("ça raconte quoi en deux mots", "résume la page"), ("y a un machin de cookies là, refuse tout", "refuse les cookies"),
        ("clique sur le truc là, Gustave Eiffel", "clique sur Gustave Eiffel"), ("bonjour, je voudrais une recette de gratin dauphinois s'il vous plaît", "cherche recette de gratin dauphinois"),
        ("cherche plutôt les chiens, dans la recherche en haut", "cherche chiens"), ("écris à demain, merci", "écris à demain, merci"), ("ouvre Safari", "ouvre Safari"), ("bonjour", "bonjour"),
        ("avance un peu, il parle trop", "avance un peu"), ("en grand s'il te plaît, tout l'écran", "plein écran"), ("il va pleuvoir à Nantes demain ?", "quel temps fait-il à Nantes demain"),
        ("lis-moi les ingrédients, j'ai les mains dans la farine", "quels sont les ingrédients ?"), ("prends la première, elle a l'air bien", "ouvre le premier résultat"), ("bon", "bon"), ("merci beaucoup", "merci beaucoup"), ("il fait bon, non ?", "il fait bon, non ?"),
    ])
    func whatIsSaidAroundItGoes(said: String, left: String) { #expect(Plainly.said(said) == left) }

    @Test func whatThePageDoesNotSayIsOfferedToTheWeb() {
        let task = "ça vit combien de temps un chat ?"
        #expect(Project.lookUp(task, insteadOf: notOnScreen(task))?.question.hasSuffix(Project.ending) == true)
        #expect(Project.lookUp(task, insteadOf: "Quinze ans.") == nil)
    }

    @Test(arguments: [
        ("montre-moi où c'est Annecy", "maps://?q=Annecy"), ("trouve une pharmacie près de la gare de Lyon à Paris", "maps://?q=pharmacie"),
        ("itinéraire de Bordeaux à Toulouse en voiture", "maps://?daddr=Toulouse&saddr=Bordeaux&dirflg=d"),
    ])
    func plansFindsPlaces(said: String, address: String) {
        guard case .openURL(let url, _)? = Everyday.instant(said, elements: [], front: FrontAppInfo(name: "Plans", bundleId: "com.apple.Maps"))?.steps.first else { Issue.record("\(said)"); return }
        #expect(url.hasPrefix(address), "\(url)")
    }

    @Test func coupeIsNotToCut() {
        #expect(Conversation(request: "mets la vie en rose, la chanson", answer: nil, at: 0).complete("c'est bon coupe, merci", now: 9) == "mets la musique en pause")
        let music = FrontAppInfo(name: "Musique", bundleId: "com.apple.Music")
        if case .press(let key)? = Everyday.instant("coupe", elements: [], front: music)?.steps.first { #expect(key.key == "playpause") } else { Issue.record("coupe") }
        #expect(Everyday.instant("mets la vie en rose", elements: [], front: music)?.steps.count == 1)
        #expect(Plainly.said("ça sert à quoi ce logiciel ?", app: "Aperçu") == "cherche à quoi sert Aperçu sur Mac sur Google")
        #expect(!Reword.mayLookUp("tourne-la dans l'autre sens"))
    }

    @Test func theSubjectBelongsToThePage() {
        let last = Conversation(request: "cherche plutôt les chiens", answer: nil, at: 0)
        #expect(last.complete("il a écrit quoi de connu ?", now: 9, title: "Victor Hugo — Wikipédia") == "Victor Hugo a écrit quoi de connu ?")
        #expect(last.complete("il a écrit quoi de connu ?", now: 9, title: "Accueil") == nil)
        #expect(Conversation(request: "elle fait combien", answer: "La tour Eiffel fait 330 mètres.", at: 0).complete("montre-moi où c'est écrit", now: 9) == "entoure 330")
    }

    @Test func aCookieBannerIsNamed() {
        func button(_ label: String, _ id: Int) -> Element { Element(id: "\(id)", role: "AXButton", label: label, x: 100, y: Double(100 * id), width: 80, height: 30, enabled: true) }
        let banner = [button("Je n'accepte rien: Refuser notre traitement des données et fermer", 1), button("J'accepte tout: Accepter notre traitement des données et fermer", 2)]
        let task = "quels sont les ingrédients ?"
        #expect(Project.lookUp(task, insteadOf: notOnScreen(task), elements: banner)?.steps == [.step("refuse les cookies"), .step(task)])
        guard case .click(let element, _, _)? = Everyday.instant("refuse les cookies", elements: banner, front: nil)?.steps.first else { Issue.record("no click \(Everyday.instant("refuse les cookies", elements: banner, front: nil) as Any)"); return }
        #expect(element.id == "1")
    }

    @Test(arguments: [
        ("mets-moi un rendez-vous mardi à quinze heures, essaisurvole dentiste", "mets un rendez-vous essaisurvole dentiste mardi à 15:00"),
        ("rappelle-moi demain matin à neuf heures, essaisurvole sortir les poubelles", "rappelle-moi de essaisurvole sortir les poubelles demain matin à 9:00"),
        ("dans une heure fais-moi penser à appeler le plombier", "rappelle-moi de appeler le plombier dans une heure"),
        ("rappelle-moi d'appeler Paul à huit heures et demie", "rappelle-moi d'appeler Paul à 8:30"),
    ])
    func whatThenWhen(said: String, full: String) { #expect(Plainly.said(said) == full) }

    @Test func calendarViewsAndNotes() {
        let calendar = FrontAppInfo(name: "Calendrier", bundleId: "com.apple.iCal"), notes = FrontAppInfo(name: "Notes", bundleId: "com.apple.Notes")
        for (said, keys) in [("on peut voir toute la semaine ?", "⌘2"), ("non le mois plutôt", "⌘3"), ("va au mois d'après", "⌘→"), ("reviens à aujourd'hui", "⌘T")] {
            guard case .press(let key)? = Everyday.instant(Plainly.said(said), elements: [], front: calendar)?.steps.first else { Issue.record("\(said)"); continue }
            #expect(key.display == keys)
        }
        let made = Everyday.instant("fais une nouvelle note, essaisurvole courses", elements: [], front: notes)?.steps ?? []
        #expect(made.contains { if case .type(let text, _) = $0 { text == "Essaisurvole courses" } else { false } })
    }

    @Test func theHourIsOneRemindersReads() {
        let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 14, minute: 40))!
        #expect(Plainly.dated("sortir les poubelles demain matin à neuf heures", now: noon) == "sortir les poubelles demain à 9:00")
        #expect(Plainly.dated("appeler le plombier dans une heure", now: noon) == "appeler le plombier aujourd'hui à 15:40")
        #expect(Plainly.dated("sortir le chien ce soir à huit heures", now: noon) == "sortir le chien aujourd'hui à 20:00")
        #expect(Everyday.isReminder("rappelle-moi de appeler le plombier dans une heure") && !Everyday.isReminder("appelle le plombier"))
    }

    @Test func whatIsOnlyWrittenDownIsNotAskedAbout() {
        let task = "rappelle-moi demain matin à neuf heures, acheter du pain", type = PlannedAction.type(text: "acheter du pain demain à 9:00", into: nil), send = PlannedAction.press(KeyCombo(machine: "return")!)
        #expect(!needsConfirmationAction(task: task, action: type, frontAppName: "Rappels"))
        #expect(needsConfirmationAction(task: "achète du pain", action: type, frontAppName: "Safari"))
        #expect(needsConfirmationAction(task: "note ça et envoie", action: send, frontAppName: "Mail") == needsConfirmationAction(task: "envoie", action: send, frontAppName: "Mail"))
        let close = PlannedAction.press(KeyCombo(machine: "cmd+w")!)
        #expect(!needsConfirmationAction(task: "ferme cet onglet, juste celui-là", action: close, frontAppName: "Safari"))
        #expect(needsConfirmationAction(task: "range tout", action: close, frontAppName: "Safari") && needsConfirmationAction(task: "ferme cet onglet", action: close, frontAppName: "Terminal"))
    }

    @Test func intoTheNoteAndTheMessage() {
        let notes = FrontAppInfo(name: "Notes", bundleId: "com.apple.Notes"), mail = FrontAppInfo(name: "Mail", bundleId: "com.apple.mail")
        let page = Element(id: "1", role: "AXTextArea", label: "Courses", x: 0, y: 0, width: 500, height: 500, enabled: true)
        let body = Element(id: "2", role: "AXWebArea", label: "message body", x: 0, y: 0, width: 500, height: 500, enabled: true)
        func typed(_ said: String, _ on: Element, _ app: FrontAppInfo) -> [String] {
            (Everyday.instant(Plainly.said(said), elements: [on], front: app)?.steps ?? []).compactMap { if case .type(let text, _) = $0 { text } else { nil } }
        }
        #expect(typed("ajoute du lait, des œufs et euh du pain", page, notes) == ["du lait", "des œufs", "du pain"])
        #expect(typed("ah et du beurre aussi", page, notes) == ["du beurre"])
        #expect(typed("écris dedans, bonjour, je serai en retard de dix minutes", body, mail) == ["Bonjour, je serai en retard de dix minutes"])
        #expect(Everyday.instant("fais-en une liste avec des petites cases à cocher", elements: [page], front: notes)?.steps.count == 4)
    }

    @Test func aSubjectAloneLeavesTheMessageEmpty() {
        let mail = FrontAppInfo(name: "Mail", bundleId: "com.apple.mail")
        let task = FieldTask.read(Plainly.said("prépare un mail, tu mets bonjour en objet, mais tu l'envoies pas"), app: mail, elements: [])
        #expect(task?.subject == "bonjour" && task?.brief == nil && task?.body == nil && task?.sends == false)
    }

    @Test func anotherHour() {
        func texts(_ steps: [PlannedAction]) -> [String] { steps.compactMap { if case .type(let text, _) = $0 { text } else { nil } } }
        func after(_ first: String, _ then: String) -> String? { Conversation(request: first, answer: nil, at: 0).complete(then, now: 5_000) }
        #expect(after("mets-moi un rendez-vous jeudi à onze heures, coiffeur", "ah non c'est seize heures trente en fait") == "remplace par mets un rendez-vous coiffeur jeudi à 16:30")
        #expect(after("rappelle-moi demain matin à neuf heures, vaisselle", "plutôt huit heures en fait") == "remplace par rappelle-moi de vaisselle demain matin à 8:00")
        let calendar = FrontAppInfo(name: "Calendrier", bundleId: "com.apple.iCal")
        let steps = Everyday.instant("remplace par mets un rendez-vous coiffeur jeudi à 16:30", elements: [], front: calendar)?.steps ?? []
        #expect(steps.count == 4 && "\(steps[0])".contains("\"z\"") && texts(steps) == ["Rendez-vous coiffeur jeudi à 16:30"])
        let birthday = Everyday.instant("ajoute anniversaire de Paul le douze mars, toute la journée", elements: [], front: calendar)?.steps ?? []
        #expect(texts(birthday) == ["Anniversaire de Paul le 12 mars"])
        guard case .ask? = Everyday.instant("mets-moi un rendez-vous", elements: [], front: calendar)?.steps.first else { Issue.record("no question"); return }
    }

    @Test func takenBackIsNeverDone() {
        for said in ["non non laisse tomber, j'achète rien", "nan finalement non merci", "non non surtout pas, annule", "non laisse, on redémarre pas", "non attends, l'envoie pas finalement", "laisse tomber", "ne l'envoie pas"] {
            #expect(Everyday.takesBack(said), "\(said)")
        }
        for said in ["non pas du pain, enlève le pain", "annule", "annule le minuteur", "vide la corbeille", "non le mois plutôt", "vas-y achète-le", "merci", "envoie-le", "ferme pas la fenêtre mais l'onglet"] {
            #expect(!Everyday.takesBack(said), "\(said)")
        }
        for (said, label) in [("vas-y achète-le", "Acheter"), ("vas-y achète-le", "Acheter cet article"), ("commande-la-moi", "Passer la commande"), ("vas-y achète-le", "Payer"), ("commande-la-moi", "Commander")] {
            #expect(needsConfirmation(task: said, label: label), "\(said) \(label)")
        }
    }

    @Test func quantitiesAreThoseOfThePage() {
        let page = "15\ncrêpes\n50 g\nde\nbeurre\n2 cuillères à soupe\nd\u{2019}\nhuile\n300 g\nde\nfarine\n60 cl\nde\nlait"
        #expect(Quantities.checked("Il faut 15 g de farine, 60 cl de lait et 2 cuillères à soupe d'huile.", against: page) == "Il faut 300 g de farine, 60 cl de lait et 2 cuillères à soupe d'huile.")
        #expect(Quantities.checked("Il faut 20 g de sucre.", against: page).contains("À vérifier sur la page : 20 g"))
        #expect(Quantities.checked("Paris compte 2 047 602 habitants.", against: page) == "Paris compte 2 047 602 habitants.")
    }

    @Test func tooSmallIsAboutTheLetters() {
        #expect(Plainly.said("c'est trop petit, j'arrive pas à lire") == "zoome")
        let scrolled = Conversation(request: "descends un peu", answer: nil, at: 0)
        #expect(scrolled.complete("c'est trop petit, j'arrive pas à lire", now: 5_000) == "zoome")
        #expect(scrolled.complete("encore un peu", now: 5_000) == "descends un peu")
        #expect(Conversation.subject(of: "à quoi sert Aperçu sur Mac") == nil)
    }
}
