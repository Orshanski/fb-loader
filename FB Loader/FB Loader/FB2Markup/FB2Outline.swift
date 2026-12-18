// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Outline.swift; убраны счёт знаков для страниц читалки (counted),
// адрес картинки узла (pictureAddress) и список непонятой разметки (notUnderstood).
import Foundation

nonisolated final class FB2OutlineNode {
    enum Child {
        case node(FB2OutlineNode)
        case text(isBlank: Bool, utf16: Int)
    }

    let tag: String
    var classes: [String]
    let start: Int
    var openEnd = 0
    var end = 0
    var id: String
    weak var parent: FB2OutlineNode?
    var children: [Child] = []
    var utf16 = 0
    var hasText = false
    var containsPicture = false
    /// Метка у самого узла.
    var hasOwnMark = false
    /// Метка у узла или внутри него.
    var holdsMark = false
    var hidden = false
    var isNoteAnchor = false
    var text: String?
    var titlePieces: [(text: String, href: String?, type: String?)] = []
    var labelSource: FB2OutlineNode?

    init(tag: String, classes: [String], start: Int, id: String) {
        self.tag = tag
        self.classes = classes
        self.start = start
        self.id = id
    }

    var nodes: [FB2OutlineNode] {
        children.compactMap { if case .node(let node) = $0 { node } else { nil } }
    }

    func hasClass(_ name: String) -> Bool { classes.contains(name) }
    var isPicture: Bool { tag == FB2Rules.imageTag }
    var isBlank: Bool { !hasText && !containsPicture }
    var isSection: Bool { FB2Rules.isSection(tag: tag, hasClass: hasClass) }
    var isTitle: Bool { hasClass("title") }
}

nonisolated struct FB2Outline {
    let bodies: [FB2OutlineNode]
    let auxiliaryIDs: Set<String>

    private enum Kind {
        case root
        case ignored
        case children(FB2Children)
        case inlineText
    }

    private struct Frame {
        let sourceTag: String
        let node: FB2OutlineNode?
        let kind: Kind
        var link: (href: String?, type: String?)?
    }

    static func make(text: SourceText) -> FB2Outline {
        var builder = Builder(text: text)
        text.scan { builder.consume($0) }
        return FB2Outline(bodies: builder.bodies, auxiliaryIDs: builder.auxiliaryIDs)
    }

    private struct Builder {
        let text: SourceText
        var bodies: [FB2OutlineNode] = []
        var auxiliaryIDs: Set<String> = []
        private var frames: [Frame] = []
        private var noteAnchors: [FB2OutlineNode] = []
        private var inAuxiliaryBody = false
        private var labelOwner: FB2OutlineNode?

        init(text: SourceText) {
            self.text = text
        }

        mutating func consume(_ event: SourceText.Event) {
            switch event {
            case .text(let start, let end), .cdata(let start, let end):
                addText(start, end)
            case .open(let start, let nameStart, let nameEnd, let end, let selfClosing):
                let name = text.string(nameStart, nameEnd)
                open(name, start: start, attributes: (nameEnd, end - 1), end: end)
                if selfClosing { close(name, end: end) }
            case .close(_, let nameStart, let nameEnd, let end):
                close(text.string(nameStart, nameEnd), end: end)
            case .other, .swallowed:
                break
            }
        }

        private var currentNode: FB2OutlineNode? {
            frames.last { $0.node != nil }?.node
        }

        private var currentTitle: FB2OutlineNode? {
            frames.last { $0.node.map(FB2TocCollector.labelIsTitle) == true }?.node
        }

        // MARK: Теги

        private mutating func open(_ name: String, start: Int, attributes range: (Int, Int), end: Int) {
            let attributes = FB2TagAttributes.parse(text.string(range.0, max(range.0, range.1)))
            let href = FB2Links.href(in: attributes)
            var frame: Frame
            switch frames.last?.kind {
            case nil, .root?:
                if case .element(let shape) = FB2Step.of(name, in: .rules(FB2Rules.bodyRoot)) {
                    inAuxiliaryBody = attributes["name"] == "notes" || attributes["name"] == "comments"
                    let body = makeNode(shape.tag, shape.classes, start: start, end: end, attributes: attributes)
                    bodies.append(body)
                    frame = Frame(sourceTag: name, node: body, kind: .children(shape.children))
                } else {
                    frame = Frame(sourceTag: name, node: nil, kind: frames.isEmpty ? .root : .ignored)
                }
            case .ignored?:
                frame = Frame(sourceTag: name, node: nil, kind: .ignored)
            case .inlineText?:
                frame = Frame(sourceTag: name, node: nil, kind: .inlineText)
            case .children(let children)?:
                switch FB2Step.of(name, in: children) {
                case .dropped:
                    frame = Frame(sourceTag: name, node: nil, kind: .ignored)
                case .image:
                    let image = makeNode(FB2Rules.imageTag, [], start: start, end: end, attributes: attributes)
                    image.containsPicture = true
                    frame = Frame(sourceTag: name, node: image, kind: .ignored)
                case .anchor:
                    let shape = FB2Rules.anchorShape
                    let anchor = makeNode(shape.tag, shape.classes, start: start, end: end, attributes: attributes)
                    if FB2Links.isNote(type: attributes["type"]) {
                        anchor.isNoteAnchor = true
                        anchor.text = ""
                        noteAnchors.append(anchor)
                    }
                    frame = Frame(sourceTag: name, node: anchor, kind: .children(shape.children))
                case .element(let shape):
                    let node = makeNode(shape.tag, shape.classes, start: start, end: end, attributes: attributes)
                    frame = Frame(sourceTag: name, node: node, kind: .children(shape.children))
                case .inline(let tag):
                    let node = tag.map { makeNode($0, [], start: start, end: end, attributes: [:]) }
                    frame = Frame(sourceTag: name, node: node, kind: .inlineText)
                }
            }
            if name == "a" { frame.link = (href, attributes["type"]) }
            if let node = frame.node { notice(node) }
            frames.append(frame)
        }

        private mutating func makeNode(
            _ tag: String, _ classes: [String], start: Int, end: Int, attributes: [String: String]
        ) -> FB2OutlineNode {
            let id = attributes["id"] ?? ""
            let node = FB2OutlineNode(tag: tag, classes: classes, start: start, id: id)
            node.openEnd = end
            node.hasOwnMark = !TocAnchor.marks(tag: tag, attribute: { attributes[$0] }, anchorAttribute: nil).isEmpty
            node.holdsMark = node.hasOwnMark
            if !id.isEmpty, inAuxiliaryBody { auxiliaryIDs.insert(id) }
            if let parent = currentNode {
                node.parent = parent
                parent.children.append(.node(node))
            }
            return node
        }

        private mutating func notice(_ node: FB2OutlineNode) {
            guard let body = bodies.first, bodies.count == 1 else { return }
            if node.parent === body {
                labelOwner = node
                return
            }
            guard let owner = labelOwner, FB2TocCollector.isLabelSource(node) else { return }
            labelOwner = nil
            owner.labelSource = node
            if !FB2TocCollector.labelIsTitle(node) { node.text = "" }
        }

        private mutating func close(_ name: String, end: Int) {
            guard let index = frames.lastIndex(where: { $0.sourceTag == name }) else { return }
            while frames.count > index {
                let frame = frames.removeLast()
                guard let node = frame.node else { continue }
                if node === noteAnchors.last { noteAnchors.removeLast() }
                finish(node, end: end)
            }
        }

        private mutating func finish(_ node: FB2OutlineNode, end: Int) {
            node.end = end
            if node.isNoteAnchor {
                // Перевод заменяет содержимое сноски её текстом без скобок (FB2Converter.anchor).
                let stripped = FootnoteReference.number(node.text ?? "").text
                let nonBlank = !VisibleMarkup.isBlank(text: stripped)
                node.children = [.text(isBlank: !nonBlank, utf16: stripped.utf16.count)]
                node.utf16 = stripped.utf16.count
                node.hasText = nonBlank
                node.containsPicture = false
                node.holdsMark = node.hasOwnMark
                if let owner = noteAnchors.last { owner.text? += stripped } else { capturingParagraph(of: node)?.text? += stripped }
            }
            guard let parent = node.parent else { return }
            parent.utf16 += node.utf16
            parent.hasText = parent.hasText || node.hasText
            parent.containsPicture = parent.containsPicture || node.containsPicture
            parent.holdsMark = parent.holdsMark || node.holdsMark
        }

        private func capturingParagraph(of node: FB2OutlineNode) -> FB2OutlineNode? {
            var cursor = node.parent
            while let current = cursor {
                if current.text != nil { return current }
                cursor = current.parent
            }
            return nil
        }

        // MARK: Текст

        private mutating func addText(_ start: Int, _ end: Int) {
            guard let kind = frames.last?.kind else { return }
            let title = currentTitle
            let kept: Bool
            switch kind {
            case .root: return
            case .ignored: kept = false
            case .inlineText: kept = true
            case .children(let children): kept = children.keepsText
            }
            guard kept || title != nil, let node = currentNode else { return }
            let anchor = noteAnchors.last
            let paragraph = kept && anchor == nil ? capturing(node) : nil
            let capture = title != nil || anchor != nil || paragraph != nil
            var utf16 = 0
            var nonBlank = false
            var captured = ""
            measure(start, end, capture: capture, utf16: &utf16, nonBlank: &nonBlank, captured: &captured)
            if let title {
                let link = frames.last { $0.link != nil }?.link
                title.titlePieces.append((captured, link?.href ?? nil, link?.type ?? nil))
            }
            guard kept else { return }
            if let anchor {
                anchor.text? += captured
                return
            }
            paragraph?.text? += captured
            node.children.append(.text(isBlank: !nonBlank, utf16: utf16))
            node.utf16 += utf16
            node.hasText = node.hasText || nonBlank
        }

        private func capturing(_ node: FB2OutlineNode) -> FB2OutlineNode? {
            node.text != nil ? node : capturingParagraph(of: node)
        }

        private func measure(
            _ start: Int, _ end: Int, capture: Bool,
            utf16: inout Int, nonBlank: inout Bool, captured: inout String
        ) {
            func add(_ scalar: Unicode.Scalar) {
                if !VisibleMarkup.isInvisible(scalar) { nonBlank = true }
                utf16 += scalar.utf16.count
                if capture { captured.unicodeScalars.append(scalar) }
            }
            let bytes = text.bytes
            var index = start
            while index < end {
                if bytes[index] == 0x26, let (scalars, width) = text.entity(at: index) {
                    scalars.forEach(add)
                    index += width
                    continue
                }
                let (scalar, width) = text.decode(at: index)
                add(scalar)
                index += width
            }
        }
    }
}

nonisolated extension FB2OutlineNode {
    func cleanTitle(auxiliaryIDs: Set<String>) -> String {
        var text = ""
        for piece in titlePieces
        where !FB2Links.isNoteLink(type: piece.type, href: piece.href, auxiliaryIDs: auxiliaryIDs) {
            text += piece.text
        }
        return VisibleMarkup.collapsingSpaces(text)
    }
}
