// Копия ReaderEngine 1945ca1: Sources/FB2/FB2SectionSplitter.swift; у FB2Segment убраны счёт для страниц читалки
// (textLength, charCount) и адреса картинок (pictureAddresses).
import Foundation
import SwiftSoup

nonisolated struct FB2Segment {
    let start: FB2OutlineNode?
    let ancestors: [FB2OutlineNode]
    var range: Range<Int>
    var items: [FB2OutlineNode.Child] = []
    var ids: [String] = []
    var innerStarts: [Int] = []
    var isFrontmatter = false
}

nonisolated enum FB2SectionSplitter {
    private static let proseBudget = 1_500

    private static let decorativeTags: Set<String> = ["header", "aside", "blockquote"]

    // MARK: - Что считается текстом

    private static func isDecorative(_ node: FB2OutlineNode) -> Bool {
        let has = node.hasClass
        if PoemMarkup.isPoem(hasClass: has, epubType: "") { return false }
        if node.isTitle || decorativeTags.contains(node.tag) { return true }
        return HeadingMarkup.isSubtitle(hasClass: has, epubType: "") || EpigraphMarkup.isEpigraph(hasClass: has, epubType: "")
            || QuoteMarkup.isCite(hasClass: has) || QuoteMarkup.isAnnotation(hasClass: has)
            || QuoteMarkup.isTextAuthor(hasClass: has) || QuoteMarkup.isDate(hasClass: has)
    }

    private static func hasProse(_ roots: [FB2OutlineNode]) -> Bool {
        var chars = 0
        for root in roots where !isDecorative(root) {
            var paragraphs: [FB2OutlineNode] = root.tag == "p" ? [root] : []
            var stack = Array(root.nodes.reversed())
            while let next = stack.popLast() {
                if next.tag == "p" { paragraphs.append(next) }
                stack.append(contentsOf: next.nodes.reversed())
            }
            for paragraph in paragraphs {
                var cursor: FB2OutlineNode? = paragraph
                var decorative = false
                while let current = cursor, current !== root {
                    if isDecorative(current) {
                        decorative = true
                        break
                    }
                    cursor = current.parent
                }
                guard !decorative else { continue }
                chars += paragraph.utf16
                if chars >= proseBudget { return true }
            }
        }
        return false
    }

    // MARK: - Нарезка

    private static func slice(body: FB2OutlineNode, pageStarts: Set<ObjectIdentifier>) -> [FB2Segment] {
        var segments: [FB2Segment] = []
        var open: [FB2OutlineNode] = [body]
        var hasContent = false

        func startSegment(at element: FB2OutlineNode?) {
            let begin = element?.start ?? body.start
            if !segments.isEmpty { segments[segments.count - 1].range = segments[segments.count - 1].range.lowerBound..<begin }
            segments.append(FB2Segment(
                start: element, ancestors: open, range: begin..<body.end,
                ids: element.map { $0.id.isEmpty ? [] : [$0.id] } ?? []
            ))
            hasContent = false
        }

        func walk(_ section: FB2OutlineNode) {
            for child in section.children {
                guard case .node(let element) = child, element.isSection else {
                    segments[segments.count - 1].items.append(child)
                    switch child {
                    case .node(let node):
                        if !node.isBlank { hasContent = true }
                        segments[segments.count - 1].ids += ids(of: node)
                    case .text(let isBlank, _):
                        if !isBlank { hasContent = true }
                    }
                    continue
                }
                if pageStarts.contains(ObjectIdentifier(element)), hasContent {
                    startSegment(at: element)
                } else if !element.id.isEmpty {
                    segments[segments.count - 1].ids.append(element.id)
                }
                open.append(element)
                walk(element)
                open.removeLast()
            }
        }

        startSegment(at: nil)
        walk(body)
        return segments
    }

    static func ids(of node: FB2OutlineNode) -> [String] {
        var result: [String] = []
        var stack = [node]
        while let next = stack.popLast() {
            if !next.id.isEmpty { result.append(next.id) }
            stack.append(contentsOf: next.nodes.reversed())
        }
        return result
    }

    // MARK: - Вступительная секция

    /// Когда перед началом текста книги один элемент (титул — только имя автора), а книга — одна обёртка с разделами,
    /// во вступление уходит и начало обёртки до её первого раздела, если и там текста меньше порога: имя автора и
    /// название книги стоят вместе. Заголовок части вступление не забирает: часть едет стопкой с первым разделом.
    private static func frontmatterEnd(of body: FB2OutlineNode) -> FB2OutlineNode? {
        let elements = body.nodes.filter { !$0.isBlank }
        guard let textStart = elements.firstIndex(where: { FB2PageStarts.leadsStack($0) || hasProse([$0]) }),
              textStart > 0
        else { return nil }
        let part = elements[textStart]
        if textStart == 1, part === FB2PageStarts.wrapper(of: body), let first = FB2PageStarts.sections(of: part).first {
            let opening = Array(part.nodes.prefix { $0 !== first })
            if !hasProse(opening) { return first }
        }
        return part
    }

    static func segments(body: FB2OutlineNode) -> [FB2Segment] {
        let end = frontmatterEnd(of: body)
        let chunks = slice(body: body, pageStarts: FB2PageStarts.mark(body: body, pageStart: end))
        guard let end, let endIndex = chunks.firstIndex(where: { $0.start === end }), endIndex > 0 else {
            return chunks
        }
        let preamble = chunks.prefix(endIndex)
        var frontmatter = FB2Segment(
            start: nil, ancestors: [body], range: preamble.first!.range.lowerBound..<preamble.last!.range.upperBound,
            items: preamble.flatMap(\.items), ids: preamble.flatMap(\.ids)
        )
        frontmatter.innerStarts = preamble.dropFirst().map(\.range.lowerBound)
        frontmatter.isFrontmatter = true
        return [frontmatter] + chunks.dropFirst(endIndex)
    }

    // MARK: - Разметка куска

    /// `starts` — разделы, с которых внутри куска начинаются другие куски (у вступления): каждый начинает свою копию
    /// цепочки предков.
    static func cut(body: Element, starts: Set<ObjectIdentifier>) throws -> [Element] {
        var roots: [Element] = []
        var open: [Element] = [body]
        var containers: [Element] = []

        func copy(_ element: Element, keepingID: Bool) throws -> Element {
            let result = Element(try Tag.valueOf(element.tagName()), [])
            for attribute in element.getAttributes()?.asList() ?? [] where keepingID || attribute.getKey() != "id" {
                try result.attr(attribute.getKey(), attribute.getValue())
            }
            return result
        }

        func startRoot(at element: Element?) throws {
            var chain: [Element] = []
            for ancestor in open {
                let container = try copy(ancestor, keepingID: false)
                try chain.last?.appendChild(container)
                chain.append(container)
            }
            if let element {
                let start = try copy(element, keepingID: true)
                try chain.last?.appendChild(start)
                chain.append(start)
            }
            roots.append(chain[0])
            containers = chain
        }

        func walk(_ section: Element) throws {
            let children = section.getChildNodes()
            for child in children.reversed() { try child.remove() }
            for child in children {
                guard let element = child as? Element, FB2Rules.isSection(tag: element.tagName(), hasClass: element.hasClass) else {
                    try containers.last?.appendChild(child)
                    continue
                }
                if starts.contains(ObjectIdentifier(element)) {
                    try startRoot(at: element)
                } else {
                    let container = try copy(element, keepingID: true)
                    try containers.last?.appendChild(container)
                    containers.append(container)
                }
                open.append(element)
                try walk(element)
                open.removeLast()
                containers.removeLast()
            }
        }

        try startRoot(at: nil)
        try walk(body)
        return roots
    }

    static func frontmatterRoot(from roots: [Element]) throws -> Element {
        let frontmatter = Element(try Tag.valueOf("section"), [])
        for root in roots {
            for node in root.getChildNodes() { try frontmatter.appendChild(node) }
        }
        let body = Element(try Tag.valueOf("body"), [])
        try body.appendChild(frontmatter)
        return body
    }
}
