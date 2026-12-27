import Testing
@testable import SkyfallCore

@Suite struct LeftOutTests {
    @Test("A request that speaks of something without giving it", arguments: ["mets la référence dans une note", "trouve une vidéo pour faire ce plat", "jusqu'à quand je peux y aller, rappelle-le-moi"])
    func out(_ request: String) { #expect(Relay.leavesOut(request)) }

    @Test("Questions and orders about the thing in front", arguments: ["ça coûte combien pour un adulte", "mets ce mail à la poubelle", "cette note ne sert plus à rien", "ouvre Safari ce soir"])
    func whole(_ request: String) { #expect(!Relay.leavesOut(request)) }

    @Test("What the destination takes, when the page has it") func needed() {
        let page = "Cabinet du Lac\n12 rue des Lilas, 49100 Angers\nTél. 02 61 91 14 27\ncontact@lac.exemple.fr\nRendez-vous le 14 janvier 2027 à 10h"
        #expect(Relay.needed("ajoute le rendez-vous à mon agenda", on: page) == .date)
        #expect(Relay.needed("il me faudrait le calendrier", on: page) == nil)
        #expect(Relay.needed("ajoute dentiste demain à 9h au calendrier", on: page) == nil)
        #expect(Relay.needed("prépare un mail pour annuler", on: page) == .email)
        #expect(Relay.needed("prépare un mail pour Paul", on: page) == nil)
        #expect(Relay.needed("itinéraire vers la gare de Quimper", on: page) == nil)
        #expect(Relay.needed("rappelle-moi d'appeler la banque", on: page) == nil)
        #expect(Relay.named(kindIn: "garde mon numéro client") == .code)
    }
}
