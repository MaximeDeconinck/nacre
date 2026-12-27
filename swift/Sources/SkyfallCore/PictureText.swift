import ApplicationServices
import CoreGraphics
import Foundation
import ImageIO
import Vision

// ---------------------------------------------------------------------------
// PictureText: the words and tables of a picture, exactly
//
// A photo of a price list, a scan, a chart in a video call: nothing there can
// be selected. macOS reads it, tables included, in a tenth of a second and
// letter by letter, where a vision model would paraphrase. It skips a figure
// that stands alone in its cell now and then; those cells are looked at by
// the vision model, and one that stays unread is said to be.
// ---------------------------------------------------------------------------

public struct PictureText: Sendable, Equatable {
    public var text: String
    public var tables: [Table]

    public struct Table: Sendable, Equatable {
        public var rows: [[String]]
        /// Cells with something in them that nobody could read.
        public var unread = 0
        public init(rows: [[String]], unread: Int = 0) { (self.rows, self.unread) = (rows, unread) }

        /// As Numbers and Excel take it from the clipboard.
        public var tabbed: String { rows.map { $0.map { $0.replacingOccurrences(of: "[\\t\\n]+", with: " ", options: .regularExpression) }.joined(separator: "\t") }.joined(separator: "\n") }
        /// As a file they open, whatever their decimal mark is.
        public var commas: String {
            rows.map { $0.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"").replacingOccurrences(of: "\n", with: " ") + "\"" }.joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
        }
    }

    // MARK: Reading

    /// `look` answers for one cell that macOS left empty.
    public static func read(_ picture: Data, look: ((Data) -> String?)? = nil) async throws -> PictureText {
        guard let source = CGImageSourceCreateWithData(picture as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw SkyfallError("not a picture") }
        var request = RecognizeDocumentsRequest()
        request.textRecognitionOptions.recognitionLanguages = (Tongue.current == .english ? ["en-US", "fr-FR"] : ["fr-FR", "en-US"]).map { Locale.Language(identifier: $0) }
        guard let document = try await request.perform(on: image).first?.document else { return PictureText(text: "", tables: []) }
        let tables = document.tables.compactMap { table -> Table? in
            var rows: [[String]] = [], unread = 0
            let cells = table.rows
            /// Where a cell is, from the others of its row and its column.
            func span(_ line: [DocumentObservation.Container.Table.Cell], _ side: (CGRect) -> (CGFloat, CGFloat)) -> (CGFloat, CGFloat)? {
                let sides = line.filter { !$0.content.text.transcript.isEmpty }.map { side($0.content.text.boundingRegion.boundingBox.cgRect) }
                return sides.isEmpty ? nil : (sides.map(\.0).min()!, sides.map(\.1).max()!)
            }
            for (index, row) in cells.enumerated() {
                rows.append(row.enumerated().map { place, cell in
                    let said = tidied(cell.content.text.transcript)
                    guard said.isEmpty, row.contains(where: { !$0.content.text.transcript.isEmpty }), table.columns.indices.contains(place),
                        let high = span(cells[index], { ($0.minY, $0.maxY) }), let wide = span(table.columns[place], { ($0.minX, $0.maxX) }) else { return said }
                    // Vision counts from the bottom.
                    let box = CGRect(x: wide.0, y: 1 - high.1, width: wide.1 - wide.0, height: high.1 - high.0)
                    let part = CGRect(x: box.minX * CGFloat(image.width), y: box.minY * CGFloat(image.height), width: box.width * CGFloat(image.width), height: box.height * CGFloat(image.height))
                    guard let crop = image.cropping(to: part.insetBy(dx: -10, dy: -6)), hasInk(crop) else { return said }
                    if let look, let png = enlarged(crop), let seen = look(png).map(tidied), !seen.isEmpty, seen.count <= 24 { return seen }
                    unread += 1
                    return said
                })
            }
            // The title above it is no row of it.
            while rows.count > 1, (rows.first?.filter { !$0.isEmpty }.count ?? 0) <= 1 { rows.removeFirst() }
            return rows.count >= 2 && (rows.map(\.count).max() ?? 0) >= 2 ? Table(rows: rows, unread: unread) : nil
        }
        return PictureText(text: tidied(document.text.transcript.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")), tables: tables)
    }

    /// Its words alone, top to bottom, for what has no time to wait.
    public static func lines(of picture: Data) -> String {
        recognizeLines(picture).sorted { abs($0.frame.midY - $1.frame.midY) < 0.008 ? $0.frame.minX < $1.frame.minX : $0.frame.midY < $1.frame.midY }.map { tidied($0.text) }.joined(separator: "\n")
    }

    /// "54,90€" as it is written in French.
    static func tidied(_ text: String) -> String {
        if Tongue.current == .english { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "(?<=\\d)(?=[€%])", with: "\u{A0}", options: .regularExpression)
    }

    /// Something is drawn there, going by how far its lights and darks are.
    static func hasInk(_ image: CGImage) -> Bool {
        let width = 48, height = 24
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        // The rules of the table run along the edges.
        let inner = (4..<height - 4).flatMap { y in (4..<width - 4).map { pixels[y * width + $0] } }.sorted()
        guard drawn, let last = inner.last else { return false }
        return Int(last) - Int(inner[inner.count / 200]) > 60
    }

    static func enlarged(_ image: CGImage) -> Data? {
        let scale = max(1, 160 / CGFloat(image.height)), edge = 60.0
        let size = CGSize(width: CGFloat(image.width) * scale + 2 * edge, height: CGFloat(image.height) * scale + 2 * edge)
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(origin: .zero, size: size))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: edge, y: edge, width: size.width - 2 * edge, height: size.height - 2 * edge))
        let data = NSMutableData()
        guard let whole = context.makeImage(), let file = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, whole, nil)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }

    public static var cellQuestion: String { Tongue.say("Quel nombre ou quel mot est écrit sur cette image ? Réponds seulement avec ce qui est écrit.", "What number or word is written in this picture? Answer only with what is written.") }

    // MARK: Asking for it

    public enum Wish: Equatable, Sendable {
        case text
        /// To the clipboard, or into this app.
        case table(into: String?)

        /// `pictured`: a picture is in front, so "le texte" is the one on it.
        public static func read(_ request: String, pictured: Bool) -> Wish? {
            if Tongue.current == .english { return English.pictureWish(request, pictured: pictured) }
            let said = French.plain(withoutPoliteEnding(withoutPoliteOpening(request))).joined(separator: " ")
            func has(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
            let take = "(?:copie|copier|recopie|recopier|recupere|recuperer|extrais|extraire|prends|prendre)(?: moi)?"
            let picture = "(?:cette |la |l |ce |le |cet |mon |ma )?(?:image|photo|capture(?: d ecran)?|affiche|scan|ecran|ticket(?: de caisse)?|panneau|diapo|diapositive|video)"
            let table = "(?:ce |le |cette |les )?(?:tableau|grille|donnees du tableau)(?: (?:de|sur|dans) \(picture))?"
            if has("\(take) (?:tout )?(?:le |ce |du )?texte (?:de |sur |dans |a )\(picture)") || has("\(take) (?:tout )?ce qui est ecrit (?:sur|dans) \(picture)") { return .text }
            if pictured, has("\(take) (?:tout )?(?:le |ce |du )?texte|\(take) (?:tout )?ce qui est ecrit(?: ici| la| dessus)?") { return .text }
            if has("\(take) \(table)") { return .table(into: nil) }
            let place = "(?: (?:dans|en|vers|sur|avec) (?:un |une |le )?(?:nouveau |nouvelle )?(?:fichier |feuille |document )?(numbers|excel|tableur|csv)(?: .*)?)"
            if has("(?:\(take)|mets|mettre|exporte|exporter|transforme|transformer|convertis|convertir|ouvre|ouvrir|envoie|envoyer|passe|passer)(?: moi)? \(table)\(place)") {
                return .table(into: said.contains("excel") ? "Excel" : "Numbers")
            }
            return nil
        }
    }

    /// Where the picture itself is in the window, without bars and lists.
    public static func content(ofWindowOf pid: pid_t) -> CGRect? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.4)
        guard let window = axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:)) ?? axCopyAttribute(app, "AXMainWindow").0.flatMap(axElement(of:)) else { return nil }
        var waiting = [window], best: (rank: Int, area: CGFloat, frame: CGRect)?, seen = 0
        while !waiting.isEmpty, seen < 400 {
            let element = waiting.removeFirst()
            seen += 1
            let attributes = axCopyAttributes(element, ["AXRole", "AXPosition", "AXSize", "AXChildren"])
            let role = cfToString(attributes["AXRole"]) ?? ""
            // A page counts before what scrolls around it.
            if let rank = ["AXWebArea": 2, "AXImage": 1, "AXScrollArea": 1][role], let frame = axFrame(attributes["AXPosition"], attributes["AXSize"]), frame.width > 200, frame.height > 120 {
                if best.map({ rank > $0.rank || rank == $0.rank && frame.width * frame.height > $0.area }) ?? true { best = (rank, frame.width * frame.height, frame) }
                if role == "AXWebArea" { continue }
            }
            waiting += (attributes["AXChildren"] as? [AXUIElement]) ?? []
        }
        return best?.frame
    }

    /// The front window as sharp as it is shown, cut to its content.
    public static func picture(ofWindowOf pid: pid_t) throws -> Data {
        let seen = try Eyes.picture(ofWindowOf: pid, maxSide: 3_200)
        guard let content = content(ofWindowOf: pid)?.intersection(seen.frame), !content.isNull, content.width > 100, content.height > 60, seen.frame.width > 0,
            let source = CGImageSourceCreateWithData(seen.picture as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return seen.picture }
        let scale = CGFloat(image.width) / seen.frame.width
        guard let cut = image.cropping(to: CGRect(x: (content.minX - seen.frame.minX) * scale, y: (content.minY - seen.frame.minY) * scale, width: content.width * scale, height: content.height * scale)) else { return seen.picture }
        return try Eyes.jpeg(cut, maxSide: 3_200)
    }
}

func axFrame(_ position: CFTypeRef?, _ size: CFTypeRef?) -> CGRect? {
    guard let position, let size, CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
    var origin = CGPoint.zero, extent = CGSize.zero
    guard AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
    return CGRect(origin: origin, size: extent)
}
