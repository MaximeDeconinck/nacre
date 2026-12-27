import Foundation
import Testing
@testable import SkyfallCore

struct ShownTests {
    private let app = "com.apple.safari"
    private func step(_ act: Shown.Step.Act, _ app: String = "com.apple.Safari") -> Shown.Step { Shown.Step(act, app: app, appName: app) }

    // MARK: What is said

    @Test(arguments: [
        ("Regarde, je te montre comment déclarer mes soins", "déclarer mes soins"), ("regarde je te montre comment je déclare mes soins", "déclare mes soins"),
        ("Regarde comment je remplis la feuille", "remplis la feuille"), ("je te montre comment faire le tri", "faire le tri"),
        ("je vais te montrer comment on range les photos", "range les photos"), ("Observe bien, je te montre comment déclarer mes soins, une seule fois", "déclarer mes soins"),
    ])
    func startsWithAName(said: String, name: String) { #expect(Shown.read(said) == .watch(name: name)) }

    @Test(arguments: ["Regarde, je te montre", "regarde ce que je fais", "apprends ce que je fais", "je te montre"])
    func startsWithoutAName(said: String) { #expect(Shown.read(said) == .watch(name: nil)) }

    @Test(arguments: [
        "regarde mes mails", "regarde", "regarde la météo", "c'est fini", "stop", "apprends-moi à plier une chemise", "montre-moi comment ça marche", "continue la lecture",
        "fais les comptes", "fais le tri", "apprends-moi comment exporter une photo", "refais la page",
    ])
    func isNothingShown(said: String) { #expect(Shown.read(said) == nil) }

    @Test(arguments: ["c'est fini", "C’est fini.", "voilà", "j'ai fini", "terminé", "voilà, c'est tout", "stop"])
    func ends(said: String) { #expect(Shown.read(said, watching: true) == .done) }

    @Test(arguments: ["fais pareil pour les autres", "Fais la même chose avec les autres factures", "continue avec le reste", "fais les autres", "fais pareil pour les 9 autres", "pareil pour les suivants"])
    func goesOn(said: String) { #expect(Shown.read(said) == .others) }

    @Test func forSomeNames() {
        #expect(Shown.read("fais pareil avec Zoé, Paul et Marie") == .with(["Zoé", "Paul", "Marie"]))
        #expect(Shown.read("refais ce que je t'ai montré") == .again)
        #expect(Shown.read("qu'est-ce que je t'ai montré ?") == .list)
        #expect(Shown.read("oublie comment déclarer mes soins") == .forget("déclarer mes soins"))
    }

    @Test func inEnglish() {
        Tongue.$fixed.withValue(.english) {
            #expect(Shown.read("Watch, I'll show you how to file my receipts") == .watch(name: "file my receipts"))
            #expect(Shown.read("let me show you how I file my receipts") == .watch(name: "file my receipts"))
            #expect(Shown.read("I'm done", watching: true) == .done)
            #expect(Shown.read("do the same for the others") == .others)
            #expect(Shown.read("do the same with Zoe and Paul") == .with(["Zoe", "Paul"]))
            #expect(Shown.read("watch a movie") == nil)
        }
    }

    @Test func isFoundByItsName() {
        let all = [Shown(name: "déclarer mes soins", steps: []), Shown(name: "ranger les photos", steps: [])]
        #expect(Shown.named("Déclare mes soins", in: all)?.name == "déclarer mes soins")
        #expect(Shown.named("tu peux déclarer mes soins stp", in: all)?.name == "déclarer mes soins")
        #expect(Shown.named("range mes photos de vacances", in: all) == nil)
        #expect(Shown.named("", in: all) == nil)
    }

    /// What the document does not hold is said before it is typed for each of the others.
    @Test func saysWhatStaysTheSame() {
        let steps = [step(.write("12/03/2026", field: "Date")), step(.write("26,50", field: "Montant"))]
        let paper = URL(fileURLWithPath: "/tmp/recu.pdf")
        let shown = Shown(name: "déclarer mes soins", steps: steps).read(from: paper, text: "Cabinet du Parc, le 12 mars 2026. Payé 26 euros et demi.")
        #expect(shown.blanks.count == 1)
        #expect(shown.lines.contains("Écrire toujours « 26,50 » dans « Montant »"))
        // Nothing of it in the document, or a document that could not be read: nothing to do for the others.
        #expect(Shown(name: "x", steps: steps).read(from: paper, text: "").blanks.isEmpty)
        #expect(Shown(name: "x", steps: steps).read(from: paper, text: "Ordonnance, repos pendant trois jours.").blanks.isEmpty)
    }

    @Test func isFoundForOneOfThem() {
        let all = [Shown(name: "déclarer mes soins", steps: [])]
        #expect(Shown.named("déclare ce soin", in: all) != nil)
        #expect(Shown.named("déclare mes soins quand même", in: all) != nil)
        #expect(Shown.insists("déclare mes soins quand même") && !Shown.insists("déclare mes soins"))
        #expect(Shown.named("déclare mes impôts", in: all) == nil)
        #expect(Shown.named("déclare un sinistre", in: all) == nil)
    }

    /// Entered once, a document is known again under another name; shown anew, the task keeps what was done.
    @Test func noneIsEnteredTwice() throws {
        let suite = "local.survol.tests.\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let (one, copy, other) = (folder.appendingPathComponent("a.txt"), folder.appendingPathComponent("b.txt"), folder.appendingPathComponent("c.txt"))
        try Data("26,50".utf8).write(to: one); try Data("26,50".utf8).write(to: copy); try Data("28,92".utf8).write(to: other)
        let mark = try #require(Shown.mark(of: one))
        #expect(Shown.mark(of: copy) == mark && Shown.mark(of: other) != mark)
        #expect(Shown.mark(of: folder.appendingPathComponent("absent.txt")) == nil)

        let store = ShownStore(defaults), first = Shown(name: "déclarer mes soins", steps: [])
        store.keep(first)
        store.did(mark, first.id); store.did(mark, first.id)
        #expect(store.all.first?.done == [mark])
        store.keep(Shown(name: "Déclarer mes soins", steps: []))
        #expect(store.all.count == 1 && store.all.first?.done == [mark])
        // Kept before there were marks.
        #expect(try JSONDecoder().decode(Shown.self, from: Data(#"{"id":"x","name":"n","steps":[],"made":0}"#.utf8)).done == nil)
    }

    // MARK: The one value that is missing

    private func gap(_ field: String, _ act: Shown.Step.Act, _ source: Shown.Step.Source, text: String, guess: String? = nil) -> Shown.Gap {
        var missing = step(act)
        missing.source = source
        return Shown.Gap(paper: "soin-07.pdf", text: text, field: field, steps: [missing, step(.press(role: "AXButton", name: "Ajouter", rank: nil))], choices: Shown.choices(for: missing, in: text), guess: guess)
    }

    @Test func takesTheNameThatIsSaid() {
        let text = "Dr Inès Vidal\nDermatologue\n14 quai de la Loire, 37000 Tours\nTours, le 26 juin 2026\nReçu de Mme Camille Aubert la somme de 60,00 €\nSignature"
        let gap = gap("Praticien", .write("Cabinet du Parc", field: "Praticien"), .paper, text: text, guess: "Dr Inès Vidal")
        #expect(gap.choices == ["Dr Inès Vidal", "Dermatologue", "Signature"])
        for said in ["Dr Inès Vidal", "c'est le docteur Inès Vidal", "docteur ines vidal"] { #expect(gap.value(in: said) == "Dr Inès Vidal", "\(said)") }
        #expect(gap.value(in: "Inès Vidal") == "Inès Vidal")
        for said in ["ouvre Safari", "quel temps fait-il demain", "supprime le reçu", "clique sur Ajouter"] { #expect(gap.value(in: said) == nil, "\(said)") }
        #expect(gap.with("Dr Inès Vidal").first?.act == .write("Dr Inès Vidal", field: "Praticien"))
        #expect(gap.question == "« soin-07.pdf » : « Praticien », c’est « Dr Inès Vidal » ?")
        // With buttons for yes and no, but not for a choice between two.
        #expect(isYesNoQuestion("C’est fait pour 8 documents.\n" + gap.question) && isYesNoQuestion("J’ai retenu « déclarer » :\n1. Ouvrir Safari\nJe continue avec les 11 autres documents ?") && isYesNoQuestion("Je continue avec l’autre document ?"))
        #expect(!isYesNoQuestion(Shown.Gap(paper: "a.pdf", text: text, field: "Praticien", steps: gap.steps, choices: gap.choices, guess: nil, either: ["Dermatologue", "Signature"]).question))
        #expect(!isYesNoQuestion(Shown.Gap(paper: "a.pdf", text: text, field: "Praticien", steps: gap.steps, choices: gap.choices, guess: nil).question))
        Tongue.$fixed.withValue(.english) { #expect(isYesNoQuestion(gap.question) && isYesNoQuestion("Shall I go on with the 11 other documents?")) }
    }

    @Test func takesTheDayTheAmountAndTheEntryThatAreSaid() {
        let text = "Facture 88 du 22 mai 2026\nSix séances à 16,13 €\ndu 4 mai au 21 mai 2026\nTotal réglé : 96,78 €"
        let day = gap("Date", .write("12/03/2026", field: "Date"), .paper, text: text)
        #expect(day.choices == ["22/05/2026", "21/05/2026"])
        #expect(day.value(in: "le 22 mai") == "22/05/2026" && day.value(in: "non, le 21 mai 2026") == "21/05/2026" && day.value(in: "22/05/2026") == "22/05/2026")
        #expect(day.value(in: "le 3 juin") == nil && day.value(in: "ouvre mon calendrier") == nil)
        var two = day
        two.either = ["21/05/2026", "22/05/2026"]
        #expect(two.question == "« soin-07.pdf » : « Date », c’est « 21/05/2026 » ou « 22/05/2026 » ?")
        #expect(two.value(in: "la deuxième") == "22/05/2026" && two.value(in: "le premier") == "21/05/2026" && day.value(in: "la deuxième") == nil)
        let paid = gap("Montant", .write("26,50", field: "Montant"), .paper, text: text)
        #expect(paid.choices.contains("96,78") && paid.value(in: "96 euros 78") == "96,78" && paid.value(in: "c'est 96,78 €") == "96,78")
        let kind = gap("Type", .choose("Médecin", field: "Type", among: ["Choisir", "Médecin", "Dentiste"]), .judged, text: text)
        #expect(kind.choices == ["Médecin", "Dentiste"] && kind.value(in: "c'est dentiste") == "Dentiste")
        #expect(kind.value(in: "clique sur Médecin") == nil)
        #expect(Shown.isPrompt("-- Poste --") && Shown.isPrompt("[Type]") && !Shown.isPrompt("Poste") && !Shown.isPrompt("Eau - gaz"))
    }

    @Test func countsWhatWasPaidInAll() {
        let shown = "Télé Service\nFacture du 11 janvier 2026\nTéléviseur 43 pouces\nTotal TTC : 359,00 €"
        let other = "Maison Bertin\nFacture du 14/02/2025\nLave-linge 8 kg  519,00 €\nLivraison  30,00 €\nTotal TTC : 549,00 €\nGarantie jusqu'au 14/02/2027"
        #expect(Shown.counted(other, like: "359,00", for: "Prix", shown: shown) == "549,00")
        #expect(Shown.counted(other, like: "11/01/2026", for: "Date", shown: shown) == "14/02/2025")
        #expect(Shown.counted(other, like: "11/01/2026", for: "Échéance", shown: shown) == nil)
        // Not what was typed from the one that was shown: nothing to say.
        #expect(Shown.counted(other, like: "12,00", for: "Prix", shown: shown) == nil && Shown.counted(other, like: "18/01/2026", for: "Date", shown: shown) == nil)
        #expect(Shown.counted("Notice d'utilisation", like: "359,00", for: "Prix", shown: shown) == nil)
    }

    // MARK: A site that refuses

    @Test func looksWhetherTheSiteTookIt() {
        func field(_ label: String, _ y: Double) -> Element { Element(id: "f\(Int(y))", role: "AXTextField", label: label, x: 0, y: y, width: 100, height: 20, enabled: true) }
        let steps = [step(.write("Optique Lumen", field: "Praticien")), step(.write("214,00", field: "Montant")), step(.press(role: "AXButton", name: "Ajouter", rank: nil))]
        var shown = Shown(name: "déclarer mes soins", steps: steps)
        // The fields are always read again before it is sent.
        #expect(shown.sending(steps, paper: "a.pdf").count == 4)
        shown.empties = true
        let sent = shown.sending(steps, paper: "a.pdf")
        #expect(sent.count == 5 && sent[4].title == "Vérifier « a.pdf »" && sent[3] == steps[2])
        // Without a press at the end there is nothing it could have refused.
        #expect(shown.sending(Array(steps.prefix(2)), paper: "a.pdf").count == 2)

        let front = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: nil)
        let screen = [field("Praticien", 10), field("Montant", 40)]
        func after(_ held: [String: String]) -> String? {
            guard case .missing(let why) = Shown.move(sent[4], screen: screen, app: front, page: nil, said: "Au-delà de 200 €, joignez un devis.", holds: { held[$0.label] }) else { return nil }
            return why
        }
        #expect(after(["Praticien": "Optique Lumen", "Montant": "214,00"]) == "Le site n’a pas pris « a.pdf ». Il dit : « Au-delà de 200 €, joignez un devis. »")
        #expect(after(["Praticien": "", "Montant": ""]) == nil)
        // Quoted: what came after this document was sent, whatever its words.
        let first: Set = ["Montant payé", "Tous les champs sont obligatoires."], before = first.union(["Cabinet du Parc 12/03/2026", "Au-delà de 200 €, joignez un devis."])
        #expect(Shown.refusal(in: Array(before) + ["Revenez après le 5 janvier."], before: before, first: first) == "Revenez après le 5 janvier.")
        // The same answer as for the document before.
        #expect(Shown.refusal(in: Array(before), before: before, first: first) == "Au-delà de 200 €, joignez un devis.")
        #expect(Shown.refusal(in: Array(first), before: first, first: first) == nil)
        // The first field empty again: the next one begins.
        #expect(after(["Praticien": "", "Montant": "214,00"]) == nil)
    }

    @Test func hearsARefusalThatEmptiesTheForm() {
        let before: Set = ["Tous les champs sont obligatoires.", "Un reçu refusé peut être renvoyé."]
        func heard(_ new: String...) -> String? { Shown.refusalAnyway(in: Array(before) + new, before: before, values: ["Optique Lumen", "214,00"]) }
        #expect(heard("Ce reçu a déjà été envoyé en novembre.") == "Ce reçu a déjà été envoyé en novembre.")
        #expect(heard("La demande n’a pas pu être enregistrée.") != nil && heard("Your request could not be saved.") != nil)
        // Taken: a thank you, the new line of the list, what stood there before.
        #expect(heard("Votre demande est enregistrée.", "Optique Lumen, déjà remboursé en partie", "Remboursement sous 5 jours, le montant doit apparaître sur votre compte.") == nil)
        #expect(heard() == nil)
    }

    @Test func sendsNothingWithAWrongValueInIt() {
        func element(_ role: String, _ label: String) -> Element { Element(id: label, role: role, label: label, x: 0, y: 0, width: 100, height: 20, enabled: true) }
        let steps = [step(.write("214,00", field: "Montant")), step(.choose("Opticien", field: "Type de soin", among: ["Médecin", "Opticien"])), step(.press(role: "AXButton", name: "Ajouter", rank: nil))]
        let check = Shown(name: "x", steps: steps).sending(steps, paper: "a.pdf")[2]
        let front = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: nil)
        func problem(_ held: [String: String], _ screen: [Element]) -> String? {
            if case .missing(let why) = Shown.move(check, screen: screen, app: front, page: nil, holds: { held[$0.label] }) { why } else { nil }
        }
        let form = [element("AXTextField", "Montant"), element("AXPopUpButton", "Type de soin")]
        #expect(problem(["Montant": "214,00", "Type de soin": "Opticien"], form) == nil)
        // The list still shows the entry of the document before.
        #expect(problem(["Montant": "214,00", "Type de soin": "Médecin"], form) == "Pour « a.pdf », la case « Type de soin » n’a pas pris « Opticien » : je n’ai rien envoyé.")
        // Written its own way, and a field that was on the page before.
        #expect(problem(["Montant": "214,00 €", "Type de soin": "Opticien"], form) == nil)
        #expect(problem(["Type de soin": "Opticien"], [form[1]]) == nil)
    }

    // MARK: Over several pages

    private func control(_ role: String, _ label: String) -> Element { Element(id: role + label, role: role, label: label, x: 0, y: 0, width: 100, height: 20, enabled: true) }
    private var browser: FrontAppInfo { FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: nil) }

    @Test func looksAtEachPageBeforeItGoesOn() {
        let steps = [
            step(.write("Optique Lumen", field: "Praticien")), step(.press(role: "AXRadioButton", name: "Pour moi", rank: nil)), step(.press(role: "AXButton", name: "Suivant", rank: nil)),
            step(.write("214,00", field: "Montant")), step(.press(role: "AXCheckBox", name: "Je certifie", rank: nil)), step(.press(role: "AXButton", name: "Envoyer", rank: nil)),
        ]
        var shown = Shown(name: "envoyer mes demandes", steps: steps)
        let looks = shown.sending(steps, paper: "a.pdf").compactMap { if case .holding(_, let fields, _) = $0.act { fields } else { nil } }
        // Each page is read for its own fields, and a box is no page of its own.
        #expect(looks == [["Praticien"], ["Montant"]])
        shown.empties = true
        let sent = shown.sending(steps, paper: "a.pdf")
        // Whether it was taken is asked once, after the last page.
        #expect(sent.count == 9)
        guard case .taken(_, let fields, _)? = sent.last?.act else { Issue.record("no look at the end"); return }
        #expect(fields == ["Montant"])
    }

    @Test func fillsInADateAndLeavesABoxThatIsOn() {
        let screen = [control("AXDateTimeArea", "Date du soin"), control("AXRadioButton", "Pour moi"), control("AXCheckBox", "Je certifie")]
        func move(_ step: Shown.Step, _ held: [String: String]) -> Shown.Move { Shown.move(step, screen: screen, app: browser, page: nil, holds: { held[$0.label] }) }
        func gestures(_ move: Shown.Move) -> Int? { if case .act(let actions, _) = move { actions.count } else { nil } }
        let date = step(.write("05/05/2026", field: "Date du soin"))
        // Its three numbers are typed over: nothing is selected first.
        #expect(gestures(move(date, ["Date du soin": ""])) == 1 && gestures(move(date, ["Date du soin": "12/03/2026"])) == 1)
        if case .nothing = move(date, ["Date du soin": "05/05/2026"]) {} else { Issue.record("typed again") }
        #expect(Shown.dayMonthYear("05/05/2026")! == (2026, 5, 5) && Shown.dayMonthYear("12 mars 2026")! == (2026, 3, 12) && Shown.dayMonthYear("hier") == nil)

        var tick = step(.press(role: "AXCheckBox", name: "Je certifie", rank: nil))
        tick.turnsOn = true
        #expect(gestures(move(tick, ["Je certifie": "0"])) == 1)
        if case .nothing = move(tick, ["Je certifie": "1"]) {} else { Issue.record("a box that is on was turned off") }
        // Shown before this was kept: clicked as it was shown.
        tick.turnsOn = nil
        #expect(gestures(move(tick, ["Je certifie": "1"])) == 1)
    }

    @Test func goesBackToTheFirstPageInTheSameTab() {
        var open = step(.open)
        open.page = "https://mutuelle.example/demande/1"
        let parts = Shown.run([[open, step(.keys("tab"))], [open, step(.keys("tab"))]])
        let opens = parts.compactMap { if case .redo(let step) = $0, case .open = step.act { step } else { nil } }
        #expect(opens.map(\.staysInTab) == [nil, true])
        func first(_ step: Shown.Step, on page: String) -> PlannedAction? { if case .act(let actions, _) = Shown.move(step, screen: [], app: browser, page: page, holds: { _ in nil }) { actions.first } else { nil } }
        if case .press? = first(opens[1], on: "https://mutuelle.example/merci") {} else { Issue.record("not in the same tab") }
        // Never over a page of another site, nor for the first document.
        if case .openURL? = first(opens[1], on: "https://autre.example/") {} else { Issue.record("over another site") }
        if case .openURL? = first(opens[0], on: "https://mutuelle.example/merci") {} else { Issue.record("over the page that was there") }
        #expect(first(opens[1], on: "https://mutuelle.example/demande/1") == nil)
    }

    /// One yes for the run only where a form is sent: not for money, a message,
    /// a signature.
    @Test func asksAgainWhereMoreIsAtStake() {
        func isOnce(_ button: String, _ around: [Element], page: String? = "https://mutuelle.example/2", mark: String? = "a", role: String = "AXButton") -> Bool {
            var send = step(.press(role: role, name: button, rank: nil))
            (send.page, send.mark) = (page, mark)
            return Shown.isSentInRun(control(role, button), step: send, screen: around + [control(role, button)])
        }
        let form = [control("AXHeading", "Votre dépense"), control("AXTextField", "Montant réglé"), control("AXPopUpButton", "Type de soin"), control("AXTextArea", "Commentaire")]
        #expect(isOnce("Envoyer", form) && isOnce("Valider ma demande", form) && isOnce("Submit", form))
        for button in ["Payer", "Envoyer le paiement", "Supprimer", "Signer et envoyer", "Valider et payer", "Commander", "Publier", "Valider le virement"] { #expect(!isOnce(button, form), "\(button)") }
        for field in ["IBAN du bénéficiaire", "Numéro de carte", "Destinataire", "Objet", "Card number", "Recipient"] { #expect(!isOnce("Envoyer", form + [control("AXTextField", field)]), "\(field)") }
        for title in ["Nouveau virement", "Envoyer de l’argent", "Votre commande", "Résiliation du contrat"] { #expect(!isOnce("Envoyer", form + [control("AXHeading", title)]), "\(title)") }
        // In an app, for no document, for a box.
        #expect(!isOnce("Envoyer", form, page: nil) && !isOnce("Envoyer", form, mark: nil) && !isOnce("Valider", form, role: "AXCheckBox"))
        // Another button than the one that was shown.
        var send = step(.press(role: "AXButton", name: "Envoyer", rank: nil))
        (send.page, send.mark) = ("https://mutuelle.example/2", "a")
        #expect(!Shown.isSentInRun(control("AXButton", "Tout envoyer"), step: send, screen: form))
    }

    @Test func countsTheDocumentsThatOneYesCovers() {
        func parts(_ marks: [String]) -> [Relay.Part] {
            marks.map { mark in
                var send = step(.press(role: "AXButton", name: "Envoyer", rank: nil))
                (send.page, send.mark) = ("https://mutuelle.example/2?n=\(mark)", mark)
                return .redo(send)
            }
        }
        func send(_ left: [String]) -> RelayRun.Send? {
            guard case .redo(let step)? = parts(["a"]).first else { return nil }
            return Shown.send(control("AXButton", "Envoyer"), step: step, screen: [], parts: parts(left))
        }
        #expect(send(["a", "b", "b", "c"])?.others == 2 && send(["a"])?.others == 0 && send([])?.others == 0)
        // The same button of the same page, whatever follows in its address.
        #expect(send(["b"])?.key == send(["a", "c"])?.key)
    }

    @Test func knowsWhenThePageSaysItIsIn() {
        let before: Set = ["Demande de remboursement", "Ajoutez vos soins un par un.", "Cabinet du Parc 12/03/2026"]
        func isListed(_ new: String...) -> Bool { Shown.isListed(["Optique Lumen", "214,00"], in: Array(before) + new, before: before) }
        #expect(isListed("Optique Lumen 05/05/2026 214,00 €") && isListed("Merci !") && isListed("Votre demande est enregistrée.") && isListed("Your request was submitted"))
        // What was there already says nothing, nor does a page that is quiet.
        #expect(!isListed() && !isListed("Chargement en cours") && !isListed("Laboratoire Biolab 31,20 €"))
    }

    @Test func aDocumentRefusedAfterAllIsNotDone() throws {
        let name = "nacre.tests.\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = ShownStore(defaults)
        var one = Shown(name: "noter mes soins", steps: []), other = Shown(name: "noter mes frais", steps: [])
        (one.done, other.done) = (["a", "b"], ["a"])
        store.all = [one, other]
        store.undid("a", one.id)
        #expect(store.all.first { $0.id == one.id }?.done == ["b"] && store.all.first { $0.id == other.id }?.done == ["a"])
    }

    // MARK: Lists that a page draws itself

    @Test func callsAListByWhatItIsFor() {
        func name(_ title: String, _ description: String, _ before: String?) -> String? { Shown.listName((title, description), textBefore: before) }
        #expect(name("Choisir", "Type de soin Choisir", "Type de soin") == "Type de soin")
        // Once an entry is chosen both say the whole of it.
        #expect(name("Type de soin Dentiste", "Type de soin Dentiste", "Type de soin") == "Type de soin")
        #expect(name("Choisir", "Type de soin : Choisir", nil) == "Type de soin")
        #expect(name("Dentiste", "Type de soin", nil) == "Type de soin")
        // Nothing but the words before it, and nothing at all.
        #expect(name("Choisir", "", "Type de soin") == "Type de soin" && name("Choisir", "Choisir", nil) == "Choisir" && name("", "", nil) == nil)
    }

    @Test func readsTheEntryAListShows() {
        func entry(_ title: String, _ description: String) -> String { Shown.entry(shownBy: (title, description), of: "Type de soin") }
        #expect(entry("Dentiste", "Type de soin Dentiste") == "Dentiste" && entry("Type de soin Dentiste", "Type de soin Dentiste") == "Dentiste")
        #expect(entry("Dentiste", "Type de soin") == "Dentiste" && entry("Type de soin", "Type de soin") == "" && entry("", "") == "")
    }

    @Test func picksWhatTheSiteProposes() {
        let screen = [control("AXComboBox", "Praticien")]
        func gestures(_ picks: Bool?, _ held: String) -> [PlannedAction] {
            var write = step(.write("Optique Lumen", field: "Praticien"))
            write.picks = picks
            if case .act(let actions, _) = Shown.move(write, screen: screen, app: browser, page: nil, holds: { _ in held }) { return actions } else { return [] }
        }
        func proposed(_ actions: [PlannedAction]) -> MacControl? { if case .openURL(let url, _)? = actions.last { MacControl(address: url) } else { nil } }
        #expect(proposed(gestures(true, "")) == .suggest("Optique Lumen", "Praticien") && gestures(true, "").count == 2)
        #expect(proposed(gestures(true, "Cabinet du Parc")) == .suggest("Optique Lumen", "Praticien") && gestures(true, "Cabinet du Parc").count == 4)
        // Typed by hand to the end: nothing to pick.
        #expect(gestures(nil, "").count == 1 && proposed(gestures(nil, "")) == nil)
        // It acts in the page in front, so that app's own permission counts.
        #expect(MacControl.suggest("a & b", "c=d").isInApp && MacControl(address: MacControl.suggest("a & b", "c=d").address) == .suggest("a & b", "c=d"))
    }

    // MARK: Line by line

    private static let trips = [["Date", "Départ", "Arrivée", "Km", "Motif"], ["14/01/2026", "Rennes", "Fougères", "51", "Collecte"], ["28/01/2026", "Rennes", "Vitré", "39", "Réunion"],
        ["20/05/2026", "Rennes", "Bain-de-Bretagne", "", "Collecte"], ["07/10/2026", "Rennes", "Vitré", "39", "Covoiturage"], ["Total", "", "", "129", ""]]
    private var trip: Shown {
        let motifs = ["Choisir", "Collecte", "Réunion", "Livraison"]
        return Shown(name: "saisir mes trajets", steps: [step(.write("14/01/2026", field: "Date du trajet")), step(.write("Rennes", field: "Ville de départ")), step(.write("Fougères", field: "Ville d’arrivée")),
            step(.write("51", field: "Distance (km)")), step(.choose("Collecte", field: "Motif", among: motifs)), step(.press(role: "AXButton", name: "Ajouter", rank: nil))])
    }

    @Test func copiesTheOtherLinesOfTheTable() throws {
        let shown = try #require(trip.read(from: Self.trips))
        #expect(shown.rows?.columns.map(\.index) == [0, 1, 2, 3, 4] && shown.lines.contains("Remplir « Date du trajet », « Ville de départ », « Ville d’arrivée », « Distance (km) » et « Motif » d’après le tableau"))
        // Neither its head nor its total; the first one was done by hand.
        let lines = shown.lines(of: Self.trips), left = lines.filter { shown.done?.contains($0.mark) != true }
        #expect(lines.count == 4 && left.count == 3 && shown.goOn(left.count) == "Je continue avec les 3 autres lignes ?" && Shown.takesYesOrNo(shown.goOn(left.count)))
        func values(_ line: Shown.Line) -> [String] {
            shown.filled(line, in: Self.trips).steps.compactMap { switch $0.act { case .write(let text, _): text; case .choose(let entry, _, _): entry; default: nil } }
        }
        #expect(values(left[0]) == ["28/01/2026", "Rennes", "Vitré", "39", "Réunion"])
        // An empty cell, and an entry the list does not have, are asked about.
        let empty = shown.filled(left[1], in: Self.trips), other = shown.filled(left[2], in: Self.trips)
        #expect(empty.missing == ["Distance (km)"] && other.missing == ["Motif"])
        let gap = try #require(shown.gap(in: left[1], of: Self.trips, done: empty))
        #expect(gap.question == "« 20/05/2026 » : je n’ai pas trouvé « Distance (km) ». Dis-le-moi, ou « non » pour le laisser.")
        #expect(gap.value(in: "44 km") == "44" && gap.value(in: "c'est 44") == "44")
        let unlisted = try #require(shown.gap(in: left[2], of: Self.trips, done: other))
        #expect(unlisted.question == "« 07/10/2026 » : « Covoiturage » n’est pas dans la liste « Motif ». Je choisis quoi ? Ou « non » pour le laisser.")
        #expect(unlisted.value(in: "Choisis Réunion") == "Réunion")
        // Told once, known the next time.
        var taught = shown
        taught.learn(unlisted, is: "Réunion")
        #expect(taught.filled(left[2], in: Self.trips).missing.isEmpty)
        // The columns in another order.
        let turned = Self.trips.map { [$0[4], $0[3], $0[2], $0[1], $0[0]] }
        #expect(shown.filled(shown.lines(of: turned)[1], in: turned).steps.compactMap { if case .write(let text, _) = $0.act { text } else { nil } } == ["28/01/2026", "Rennes", "Vitré", "39"])
    }

    @Test func knowsWhatACellHolds() {
        func bare(_ cell: String, _ title: String = "Tableau 1, 26 rangs, 5 colonnes") -> String { Shown.bare(cell, title: title, row: 12, column: 4) }
        #expect(bare("Rennes, Tableau 1, Rang : 12, Colonne : 4") == "Rennes" && bare("Tableau 1, Rang : 12, Colonne : 4").isEmpty && bare("51") == "51")
        #expect(bare("Rennes, Bretagne, Tableau 1, Rang : 12, Colonne : 4") == "Rennes, Bretagne")
        #expect(bare("12 Main St, Trips, Row 12, Column 4", "Trips, 26 rows, 5 columns") == "12 Main St")
        // A thousand rows: the figures come in groups.
        #expect(bare("John, Tableau 1, Rang : 12, Colonne : 4", "Tableau 1, 1\u{202F}000 rangs, 8 colonnes") == "John")
        #expect(bare("John, Trips, Row 12, Column 4", "Trips, 1,000 rows, 8 columns") == "John")
        #expect(Shown.bare("John, Tableau 1, Rang : 1\u{202F}204, Colonne : 4", title: "Tableau 1, 2\u{202F}000 rangs, 8 colonnes", row: 1204, column: 4) == "John")
        #expect(Shown.bare("Tableau 1, Rang : 1204, Colonne : 4", title: "Tableau 1, 2\u{202F}000 rangs, 8 colonnes", row: 1204, column: 4).isEmpty)
    }

    @Test func readsNamesCodesAndTablesWithoutHead() throws {
        let people = [["Camille Aubert", "01000", "26,50 €", "camille@exemple.fr"], ["Marie Le Goff", "35000", "8,00 €", "marie@exemple.fr"], ["Jean Pierre Martin", "75011", "12,00 €", "jp@exemple.fr"]]
        let shown = try #require(Shown(name: "x", steps: [step(.write("Camille", field: "Prénom")), step(.write("Aubert", field: "Nom")), step(.write("01000", field: "Code postal")), step(.write("26,50", field: "Montant")), step(.keys("return"))]).read(from: people))
        let lines = shown.lines(of: people)
        func values(_ line: Shown.Line) -> [String] { shown.filled(line, in: people).steps.compactMap { if case .write(let text, _) = $0.act { text } else { nil } } }
        #expect(lines.count == 3 && values(lines[1]) == ["Marie", "Le Goff", "35000", "8,00"])
        // Where the first name ends is anyone's guess.
        #expect(shown.filled(lines[2], in: people).missing == ["Prénom", "Nom"])
        #expect(values(lines[0])[2] == "01000")
        // Typed from nowhere in this table.
        #expect(trip.read(from: people) == nil)
        // The same line twice is two lines.
        #expect(Set(shown.lines(of: people + [people[1]]).map(\.mark)).count == 4)
    }

    // MARK: Attaching the document

    @Test func attachesEachDocumentAndNoOther() {
        let paper = URL(fileURLWithPath: "/soins/soin-01.pdf"), other = URL(fileURLWithPath: "/soins/soin-02.pdf")
        let page = "https://mutuelle.example/soins"
        let join = Shown.Step(.attach(role: "AXButton", name: "aucun fichier sélectionné", rank: nil, file: "soin-01.pdf"), app: "com.apple.Safari", appName: "Safari", page: page)
        let send = Shown.Step(.press(role: "AXButton", name: "Ajouter", rank: nil), app: "com.apple.Safari", appName: "Safari", page: page)
        let typed = Shown.Step(.write("26,50", field: "Montant"), app: "com.apple.Safari", appName: "Safari", page: page)
        let shown = Shown(name: "déclarer mes soins", steps: [typed, join, send]).read(from: paper, text: "Cabinet du Parc\nMontant réglé : 26,50 €")
        #expect(shown.otherFile == nil && !shown.isBlind && shown.needsReading)
        #expect(shown.lines.contains("Joindre le document"))
        // For the next one, that one.
        let steps = Shown.placed(shown.steps, for: other, mark: "m")
        guard let step = steps.first(where: { if case .attach = $0.act { true } else { false } }), case .attach(_, _, _, let file) = step.act else { Issue.record("not attached"); return }
        #expect(file == other.path && step.mark == "m" && step.title == "Joindre « soin-02.pdf »")

        let screen = [Element(id: "f", role: "AXButton", label: "aucun fichier sélectionné", x: 0, y: 0, width: 200, height: 30, enabled: true)]
        let front = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: nil)
        func moved(_ screen: [Element], _ page: String) -> [PlannedAction] { if case .act(let actions, _) = Shown.move(step, screen: screen, app: front, page: page, holds: { _ in nil }) { actions } else { [] } }
        if case .openURL(let url, _)? = moved(screen, page).last { #expect(MacControl(address: url) == .give("soin-02.pdf")) } else { Issue.record("nothing given") }
        // The file from before is still in the button.
        #expect(moved([Element(id: "f", role: "AXButton", label: "soin-01.pdf", x: 0, y: 0, width: 200, height: 30, enabled: true)], page).count == 2)
        // Another site gets nothing.
        #expect(moved(screen, "https://ailleurs.example/soins").isEmpty)
    }

    @Test func leavesAnotherFileAlone() {
        let paper = URL(fileURLWithPath: "/soins/soin-01.pdf")
        func shown(_ file: String, _ typed: String? = nil) -> Shown {
            Shown(name: "x", steps: (typed.map { [step(.write($0, field: "Montant"))] } ?? []) + [step(.attach(role: "AXButton", name: "Choisir", rank: nil, file: file)), step(.press(role: "AXButton", name: "Envoyer", rank: nil))]).read(from: paper, text: "Montant réglé : 26,50 €")
        }
        #expect(shown("rib.pdf", "26,50").otherFile == "rib.pdf")
        // Sent as it is: nothing has to be read.
        #expect(shown("soin-01.pdf").otherFile == nil && !shown("soin-01.pdf").needsReading && !shown("soin-01.pdf").blanks.isEmpty)
        // Typed from somewhere else: the others would all get the same.
        #expect(shown("soin-01.pdf", "999,99").isBlind)
        #expect(Shown.isNamed("soin…01.pdf", paper) && !Shown.isNamed("soin…02.pdf", paper) && !Shown.isNamed("…", paper) && Shown.isNamed("Choisir un fichier : soin-01.pdf", paper) && !Shown.isNamed("vieux soin-01.pdf", paper))
    }

    // MARK: Tidying

    @Test func onlyWhatCountsStays() {
        let seen = [
            step(.open, "com.apple.finder"), step(.open), step(.write("Dr Lun", field: "Praticien")), step(.write("Dr Lune", field: "Praticien")),
            step(.write("28", field: "Montant")), step(.press(role: "AXButton", name: "Ajouter", rank: nil)), step(.write("", field: "Montant")), step(.open, "com.apple.finder"),
        ]
        #expect(Shown.tidied(seen).map(\.act) == [.open, .write("Dr Lune", field: "Praticien"), .write("28", field: "Montant"), .press(role: "AXButton", name: "Ajouter", rank: nil)])
        // The same field after a press is another line.
        let twice = [step(.write("a", field: "Nom")), step(.press(role: "AXButton", name: "Ajouter", rank: nil)), step(.write("b", field: "Nom"))]
        #expect(Shown.tidied(twice).count == 3)
    }

    @Test func whatTheDocumentSaysIsABlank() {
        let shown = Shown(name: "x", steps: [
            step(.open, "com.apple.Preview"), step(.press(role: "AXButton", name: "Zoom", rank: nil), "com.apple.Preview"),
            step(.write("Cabinet du Parc", field: "Praticien")), step(.write("12/03/2026", field: "Date")), step(.write("48,90", field: "Montant")), step(.write("Camille", field: "Bénéficiaire")),
            step(.press(role: "AXButton", name: "Ajouter", rank: nil)),
        ])
        let read = shown.read(from: URL(fileURLWithPath: "/tmp/a.pdf"), text: "CABINET DU PARC\nLe 12 mars 2026\nTotal réglé : 48,90 €\nTVA 0,00 €")
        #expect(read.steps.map(\.source) == [.same, .paper, .paper, .paper, .same, .same])
        #expect(read.steps.first?.act == .open && read.steps.first?.app == "com.apple.Safari")
        #expect(read.steps[1].literal == "CABINET DU PARC" && read.steps[2].literal == "12 mars 2026")
        #expect(read.paper?.lastPathComponent == "a.pdf")
        // Nothing of it in the document: it is no document to work from.
        #expect(shown.read(from: URL(fileURLWithPath: "/tmp/b.pdf"), text: "Recette de la tarte aux pommes") == shown)
    }

    // MARK: Values

    @Test(arguments: [
        ("12/03/2026", "7 avril 2026", "07/04/2026"), ("2026-03-12", "7 avril 2026", "2026-04-07"), ("12 mars 2026", "07/04/2026", "7 avril 2026"), ("12.03.2026", "1er août 2026", "01.08.2026"),
        ("48,90", "1 250,00 €", "1250,00"), ("48,90 €", "31,5", "31,50 €"), ("48.90", "31,50 €", "31.50"), ("28", "31 €", "31"), ("28", "31,50 €", "31,50"),
        ("Cabinet du Parc", "PHARMACIE DE LA GARE", "Pharmacie de la Gare"), ("Cabinet du Parc", "Dr Lune", "Dr Lune"), ("DUPONT", "Martin", "MARTIN"),
    ])
    func isWrittenTheSameWay(typed: String, value: String, wanted: String) { #expect(Shown.written(value, like: typed) == wanted) }

    @Test func aValueOfAnotherKindIsNone() {
        #expect(Shown.written("Dr Lune", like: "12/03/2026") == nil)
        #expect(Shown.written("Le 2 avril 2026", like: "12/03/2026") == "02/04/2026")
        #expect(Shown.written("Facture n° 2026-EB-0931", like: "LOT-14-T1") == "2026-EB-0931")
        #expect(Shown.written("du 4 mai au 21 mai 2026", like: "12/03/2026") == nil)
        #expect(Shown.isPrompt("Choisir") && Shown.isPrompt("--") && Shown.isPrompt("Select one…") && !Shown.isPrompt("Médecin"))
        #expect(Shown.written("le 12 mars", like: "48,90") == nil)
        #expect(Shown.written("", like: "Dr Lune") == nil)
    }

    @Test func amountsAndDatesAreFoundInTheText() {
        let text = "Facture 2026-118 du 3 février 2026\nConsultation 25,00\nTotal 1 025,50 €"
        #expect(Shown.literal("1025,50", in: text) == "1 025,50 €")
        #expect(Shown.literal("03/02/2026", in: text) == "3 fevrier 2026" || Shown.literal("03/02/2026", in: text) == "3 février 2026")
        #expect(Shown.literal("99", in: text) == nil)
        #expect(Shown.literal("04/02/2026", in: text) == nil)
        #expect(Shown.literal("facture", in: text) == "Facture")
    }

    // MARK: Again

    private func screen(_ items: [(String, String)]) -> [Element] {
        items.enumerated().map { Element(id: "\($0.offset)", role: $0.element.0, label: $0.element.1, x: 10, y: Double($0.offset) * 40, width: 100, height: 20, enabled: true) }
    }
    private let safari = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari")

    @Test func eachStepFindsItsControl() {
        let page = screen([("AXTextField", "Praticien"), ("AXButton", "Modifier"), ("AXButton", "Modifier"), ("AXButton", "Ajouter")])
        func move(_ act: Shown.Step.Act, holds: String? = nil) -> Shown.Move { Shown.move(step(act), screen: page, app: safari, page: nil) { _ in holds } }
        if case .act(let actions, _) = move(.write("Dr Lune", field: "Praticien")) { #expect(actions.count == 1) } else { Issue.record("not written") }
        if case .act(let actions, _) = move(.write("Dr Lune", field: "Praticien"), holds: "Dr Sol") { #expect(actions.count == 3) } else { Issue.record("not replaced") }
        if case .nothing = move(.write("Dr Lune", field: "Praticien"), holds: "Dr Lune") {} else { Issue.record("written twice") }
        if case .act(_, let element) = move(.press(role: "AXButton", name: "Modifier", rank: 1)) { #expect(element?.y == 80) } else { Issue.record("wrong button") }
        if case .missing = move(.press(role: "AXButton", name: "Modifier", rank: nil)) {} else { Issue.record("pressed one of two") }
        if case .missing = move(.press(role: "AXButton", name: "Envoyer", rank: nil)) {} else { Issue.record("pressed nothing") }
        if case .missing = Shown.move(step(.press(role: "AXButton", name: "Ajouter", rank: nil), "com.apple.Notes"), screen: page, app: safari, page: nil, holds: { _ in nil }) {} else { Issue.record("another app") }
    }

    @Test func theAppIsOpenedOnce() {
        let steps = [step(.open), step(.write("a", field: "Nom")), step(.press(role: "AXButton", name: "Ajouter", rank: nil))]
        #expect(Shown.run([steps, steps]).count == 5)
        #expect(Shown(name: "x", steps: steps).with("Zoé")?[1].act == .write("Zoé", field: "Nom"))
    }

    @Test func isKeptAndForgotten() {
        let store = ShownStore(UserDefaults(suiteName: "shown-tests-\(UUID().uuidString)")!)
        store.keep(Shown(name: "Déclarer mes soins", steps: [step(.open)]))
        store.keep(Shown(name: "déclarer mes soins", steps: [step(.open), step(.keys("return"))]))
        #expect(store.all.count == 1 && store.all[0].steps.count == 2)
        store.forget(store.all[0].id)
        #expect(store.all.isEmpty)
    }
}
