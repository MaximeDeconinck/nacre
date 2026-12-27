import Foundation

// ---------------------------------------------------------------------------
// Small talk: "ça va ?" is said to Nacre and not about the page
//
// The usual words have their answer here, at once and without a model. For
// the rest d1 says whether the person only talks to the assistant, and LFM3
// then answers without the page.
// ---------------------------------------------------------------------------

/// From here on the person only talks: 17 of 20 such phrases were above it,
/// and 1 of 139 others ("non rien", left out below).
let SMALL_TALK_THRESHOLD = 0.6
/// From here on the person asks about the history.
let HISTORY_THRESHOLD = 0.6

enum SmallTalk {
    static let prompt = """
        Tu es Nacre, un assistant français qui agit sur ce Mac à la voix : ouvrir des apps et des sites, cliquer, écrire, chercher, \
        calculer, répondre sur la page affichée. Tout reste sur ce Mac. La personne te parle. Réponds en français, en une ou deux \
        phrases courtes, simples et chaleureuses. Tutoie toujours la personne. N'invente aucun fait.
        """

    static let englishPrompt = """
        You are Nacre, an assistant that acts on this Mac by voice: open apps and sites, click, type, search, do sums, answer questions about the page in front. \
        Everything stays on this Mac. The person is talking to you. Answer in English, in one or two short, simple, warm sentences. Never make up a fact.
        """

    static let jokes = [
        "Que fait une fraise sur un cheval ? Tagada tagada !",
        "Quel est le comble pour un électricien ? De ne pas être au courant.",
        "Pourquoi les plongeurs plongent-ils toujours en arrière ? Parce que sinon ils tomberaient dans le bateau.",
        "C'est l'histoire d'un pingouin qui respire par les fesses. Un jour il s'assoit, et il meurt.",
        "Que dit un escargot quand il croise une limace ? « Oh, un naturiste ! »",
    ]

    private static let hello = "(?:bonjour|bonsoir|salut|coucou|hello|hey|yo)"
    private static let how = "(?:(?:comment )?(?:ca va|vas tu|tu vas|ca roule|ca se passe)|(?:tu vas|vas tu|ca va) bien|la forme|quoi de neuf)(?: toi| bien)?(?: aujourd hui| ce soir| ce matin)?"

    private static let replies: [(pattern: String, reply: String)] = [
        ("(?:\(hello) )?(?:et )?(?:toi )?\(how)(?: et toi)?", "Oui, tout va bien, merci ! Et toi ? Dis-moi ce que je peux faire."),
        ("bonsoir", "Bonsoir ! Qu’est-ce que je peux faire pour toi ?"),
        ("\(hello)(?: \(hello))?", "Salut ! Qu’est-ce que je peux faire pour toi ?"),
        ("(?:ok |super |parfait |genial |cool |top )?merci(?: beaucoup| bien| a toi| mille fois)?|je te remercie", "Avec plaisir !"),
        ("(?:euh |bon |ben )*(?:non )?(?:mais )?(?:rien|laisse tomber|laisse|oublie|c est rien|c est bon laisse|pas grave)(?: en fait| finalement| merci)?", "D’accord."),
        ("joyeux noel|bonnes fetes(?: de fin d annee)?|bonne annee", "Merci, à toi aussi !"),
        ("(?:quel age (?:as tu|tu as|t as)|(?:tu as|t as) quel age)", "Je suis un programme, je n’ai pas d’âge."),
        ("bonne nuit", "Bonne nuit !"), ("bonne (?:soiree|journee)", "Merci, à toi aussi !"),
        ("au revoir|a plus(?: tard)?|a bientot|a demain|ciao|bye", "À bientôt !"),
        (
            "(?:t es|tu es|es tu|vous etes) (?:qui|quoi)(?: toi)?|(?:qui|qu) (?:es tu|est ce que tu es|t es|tu es)|c est quoi (?:nacre|survole?)"
                + "|(?:tu t appelles comment|comment tu t appelles|comment t appelles tu|c est quoi ton (?:nom|prenom)|quel est ton (?:nom|prenom))",
            "Je suis Nacre, ton assistant sur ce Mac. Tu me parles, et je clique, j’écris, je cherche ou je réponds. Tout reste sur ton Mac."
        ),
        (
            "(?:tu sais|tu peux|sais tu|peux tu) faire quoi|(?:qu est ce que|que) (?:tu sais|tu peux|sais tu|peux tu) faire(?: pour moi)?|a quoi tu sers|tu sers a quoi|aide|aide moi"
                + "|comment (?:ca marche|tu marches|je t utilise)",
            "Je peux ouvrir une app ou un site, cliquer, écrire, chercher sur internet, régler le son, calculer, et répondre à une question sur la page. "
                + "Essaie : « va sur la page de Marie Curie »."
        ),
    ]

    static func reply(_ task: String) -> String? {
        if Tongue.current == .english { return English.smallTalk(task) }
        var said = French.plain(task).joined(separator: " ")
        for name in ["nacre", "survole", "survol", "s il te plait", "stp"] where said.hasSuffix(" " + name) { said = String(said.dropLast(name.count + 1)) }
        for name in ["dis nacre ", "dis survole ", "hey nacre ", "hey survole ", "ok nacre ", "ok survole ", "dis survol ", "hey survol ", "ok survol ", "nacre ", "survole ", "survol ", "alors "] where said.hasPrefix(name) { said = String(said.dropFirst(name.count)) }
        func fits(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        if fits("(?:(?:raconte|dis|fais)(?: moi)? |tu (?:connais|as) |t as |tu peux (?:me )?raconter |encore )?(?:une |des )?(?:autre |bonne |petite )?blagues?(?: (?:drole|nulle|courte))?") {
            return jokes.randomElement()
        }
        return replies.first { fits($0.pattern) }?.reply
    }

    /// LFM3 greets at each reply and likes emoji; told not to, it recites
    /// the instruction. So that goes here.
    static func tidied(_ reply: String) -> String {
        var text = String(String.UnicodeScalarView(reply.unicodeScalars.filter { !($0.properties.isEmojiPresentation || $0.value == 0xFE0F) }))
        text = text.replacingOccurrences(of: "\\s*\\([^)]*\\)", with: "", options: .regularExpression)
        let short = text.replacingOccurrences(of: "^(?:Bonjour|Salut|Bonsoir|Hello|Hi|Hey)[^!.]{0,12}[!.]\\s*", with: "", options: .regularExpression)
        return (short.isEmpty ? text : short).replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// "Fais voir ce que j'ai déjà coché" is on the screen and "défais ce que
    /// je viens de faire" is a key: the history is asked for with a word for
    /// what one did, or for the time it took.
    static func isAboutThePast(_ task: String) -> Bool {
        if Tongue.current == .english { return English.isAboutThePast(task) }
        let words = Set(French.plain(task))
        guard words.isDisjoint(with: ["defais", "defaire", "annule", "annuler", "refais", "refaire", "supprime", "efface", "copie", "colle"]) else { return false }
        return !words.isDisjoint(with: [
            "fait", "faits", "faite", "faites", "faire", "foutu", "fichu", "fabrique", "bosse", "travaille", "demande", "demandes", "cherche", "recherche", "recherches", "ouvert", "ouverts",
            "visite", "visites", "regarde", "consulte", "consultes", "utilise", "historique", "journee", "matinee", "soiree", "apres", "semaine", "hier", "activite", "activites", "recap", "recapitule", "etais", "occupe",
        ])
    }

    /// Taking back a request is no conversation, and a long one says more.
    static func mayBe(_ task: String) -> Bool {
        let words = French.plain(task)
        return words.count <= 14 && !["non rien", "rien", "non", "laisse tomber", "attends", "euh attends non", "stop", "no", "never mind", "nevermind", "forget it", "nothing", "wait"].contains(words.joined(separator: " "))
    }
}
