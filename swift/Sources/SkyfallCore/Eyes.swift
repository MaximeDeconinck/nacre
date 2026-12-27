import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// ---------------------------------------------------------------------------
// Eyes: a question about what only shows, a picture, a chart, a scanned page
//
// The text of a window is read first: it is exact and quicker. A picture of
// the front window is taken when the question is about a picture, or when the
// text does not hold the answer. It is taken for that question, never before,
// and never written to the disk.
// ---------------------------------------------------------------------------

public enum Eyes {
    /// "C'est quoi cette image", "de quelle couleur est …": the text cannot say.
    static func isAboutAPicture(_ said: String) -> Bool {
        if Tongue.current == .english { return English.isAboutAPicture(said) }
        let plain = " " + French.plain(said).joined(separator: " ") + " "
        return plain.range(
            of: " (?:images?|photos?|dessins?|dessine[es]*|graphiques?|courbes?|schemas?|diagrammes?|logos?|illustrations?|couleurs?|captures?|affiches?|icones?|personnages?|animal|animaux|a quoi (?:ca )?ressemblent?|tu vois quoi|que vois tu|qu est ce que tu vois|decris) ",
            options: .regularExpression
        ) != nil
    }

    /// "La somme de ces chiffres": about what is in front, not the world.
    static func pointsAtTheScreen(_ said: String) -> Bool {
        if Tongue.current == .english { return English.pointsAtTheScreen(said) }
        return !Set(French.plain(said)).isDisjoint(with: ["ce", "cet", "cette", "ces", "ca", "ici", "ecran", "affiche", "affiches"]) || isAboutAPicture(said)
    }

    /// Aperçu names its window after the file.
    public static func isPicture(window title: String?) -> Bool {
        title?.range(of: "\\.(?:jpe?g|png|heic|gif|webp|tiff?|bmp)\\b", options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// An answer that says there is none.
    /// An hour is given and another one asked: that is reckoned, not seen. The
    /// image model said "180 minutes" for an oven at 180 °C.
    static func wouldReckon(_ task: String) -> Bool {
        if Tongue.current == .english { return English.wouldReckon(task) }
        let said = Daily.withDigits(task)
        return said.range(of: "\\b[0-9]{1,2} ?(?:h|heures?)\\b", options: .regularExpression) != nil && said.range(of: "\\bquelle heure\\b|\\bcombien de temps\\b", options: .regularExpression) != nil
    }
    /// "I don't have access to external links": about itself, not about the page.
    static func excusesItself(_ answer: String) -> Bool {
        answer.range(of: "\\b(?:access to|ability to|able to browse|provided text|text you provided|as an ai|texte fourni|accès à)\\b", options: [.regularExpression, .caseInsensitive]) != nil
    }
    public static func missedIt(_ answer: String) -> Bool {
        answer.range(
            of: "aucune (?:information|mention)|the text (?:shown|provided|displayed|on the screen) (?:is|only|appears|lists)|(?:does|do|is|are) ?n[o’']t (?:say|show|mention|contain|include|have any|give|visible|specify|specified|provide|shown|indicate)|(?:no|n[o’']t have (?:any|access)) (?:information|to)|there is no mention|cannot be determined|ne (?:contient|mentionne|précise|dit|donne|fournit|permet) pas|n[’'](?:indique|est) pas (?:indiqué|précisé|mentionné|visible|affiché)|n[’']indique pas|pas d[’']information",
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }

    private static let asked = NSLock()

    /// macOS shows its own window, once per launch; only the person can say yes.
    static func askPermission() {
        guard Bundle.main.bundleIdentifier != nil, !SharedBuild.isTrial, asked.try() else { return }
        DispatchQueue.main.async { requestScreenCapture() }
    }

    /// macOS applies it at the next launch, and keeps an entry of an earlier signature that no longer counts.
    public static var needsPermission: String { Tongue.say("Je n’ai pas le droit de regarder les images de ton écran. Autorise Nacre dans Réglages Système › Confidentialité et sécurité › Enregistrement de l’écran, puis relance-moi. S’il y est déjà activé, retire-le avec − et ajoute-le de nouveau.", "I’m not allowed to look at the pictures on your screen. Allow Nacre in System Settings › Privacy & Security › Screen & System Audio Recording, then relaunch me. If it is already on, remove it with − and add it again.") }

    static var couldNotLook: String { Tongue.say("Je n’ai pas réussi à regarder la fenêtre. Redemande-moi.", "I couldn’t look at the window. Ask me again.") }

    static var prompt: String { Tongue.current == .french ? frenchPrompt : englishPrompt }

    private static let englishPrompt = """
        You are looking at the window on the person's screen. Answer their question in English, in one or two short sentences, without Markdown. \
        Use only what you see. If the answer is not visible, say so.
        """

    private static let frenchPrompt = """
        Tu regardes la fenêtre affichée sur l'écran de la personne et tu réponds à sa question en français, en une ou deux phrases courtes, sans Markdown. \
        Sers-toi seulement de ce que tu vois. Si la réponse n'est pas visible, dis-le. Tutoie la personne.
        """

    /// The words LFM3-VL learnt to point with.
    static func pointing(at thing: String) -> String {
        "Point to \(thing) in this window. Answer in JSON as a list with one point: [{\"point_2d\": [x, y], \"label\": \"<short label>\"}], "
            + "with x and y as integers normalized to 0-1000."
    }

    /// The first point of such an answer, 0...1 from the left and the top.
    static func point(in answer: String) -> CGPoint? {
        guard let start = answer.range(of: "\"point_2d\"")?.upperBound, let open = answer[start...].firstIndex(of: "["), let close = answer[open...].firstIndex(of: "]")
        else { return nil }
        let numbers = answer[answer.index(after: open)..<close].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard numbers.count == 2, numbers.allSatisfy({ (0...1000).contains($0) }) else { return nil }
        return CGPoint(x: numbers[0] / 1000, y: numbers[1] / 1000)
    }

    /// Where on the screen a spot of the window's picture is. What has no size
    /// gets the one of a button.
    static func place(_ spot: CGRect, in window: CGRect) -> CGRect {
        let place = CGRect(
            x: window.minX + spot.minX * window.width, y: window.minY + spot.minY * window.height,
            width: spot.width * window.width, height: spot.height * window.height
        )
        return place.width >= 8 && place.height >= 8 ? place : CGRect(x: place.midX - 22, y: place.midY - 22, width: 44, height: 44)
    }

    /// "chat" with the article it was said with: alone it is an English word.
    static func named(_ thing: String, in said: String) -> String {
        if Tongue.current == .english { return English.has(thing, "^(?:the|a|an|my|this|that|these|those) ") ? thing : "the " + thing }
        guard let place = said.range(of: thing, options: [.caseInsensitive, .diacriticInsensitive]),
            let article = said[..<place.lowerBound].range(of: "(?:\\b(?:le|la|les|un|une|des|mon|ma|mes|ce|cet|cette|ces|du) |\\bl['’])$", options: [.regularExpression, .caseInsensitive])
        else { return thing }
        let word = said[article].lowercased()
        return (word == "du " ? "le " : word) + thing
    }

    /// A thing the window shows, by sight: its place on the screen, or nil.
    public static func find(_ thing: String, in window: Seen, model: any ChoosingModel) throws -> CGRect? {
        try model.spot(thing, in: window.picture).map { place($0, in: window.frame) }
    }

    /// A window as it was looked at.
    public struct Seen: Sendable {
        public var picture: Data
        public var frame: CGRect
        public init(picture: Data, frame: CGRect) { (self.picture, self.frame) = (picture, frame) }
    }

    /// The front window of the app the question was asked in, alone: neither
    /// what lies beside or over it, nor a tooltip, which is a window too.
    public static func picture(ofWindowOf pid: pid_t, maxSide: Double = 1280) throws -> Seen {
        final class Taken: @unchecked Sendable { var data: (picture: Data, frame: CGRect)? }
        let taken = Taken(), done = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            taken.data = await windowSeen(pid: pid, maxWidth: maxSide)
            done.signal()
        }
        guard done.wait(timeout: .now() + 5) == .success else { throw SkyfallError("the window took too long to capture") }
        guard let (data, frame) = taken.data, let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw SkyfallError("no window to look at") }
        return Seen(picture: max(image.width, image.height) <= Int(maxSide) ? data : try jpeg(image, maxSide: maxSide), frame: frame)
    }

    static func jpeg(_ image: CGImage, maxSide: Double) throws -> Data {
        let scale = min(1, maxSide / Double(max(image.width, image.height)))
        let width = Int(Double(image.width) * scale), height = Int(Double(image.height) * scale)
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw SkyfallError("could not read the screen capture") }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        guard let small = context.makeImage(), let file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw SkyfallError("could not read the screen capture")
        }
        CGImageDestinationAddImage(file, small, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(file) else { throw SkyfallError("could not read the screen capture") }
        return data as Data
    }
}
