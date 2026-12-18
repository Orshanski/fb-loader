// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Chunks.swift; убраны места чтения (textPlaces, origins), секция отдаёт
// тело разметки без обёртки PartTree, список вложений заменён вопросом «есть ли вложение» (hasAttachment).
import Foundation
import SwiftSoup

nonisolated struct FB2Chunks {
    /// Что сборке куска нужно от плана книги: места в тексте файла, без узлов плана.
    private struct Chunk {
        let range: Range<Int>
        let ancestors: [(start: Int, openEnd: Int)]
        let innerStarts: [Int]
        let isFrontmatter: Bool
    }

    let text: SourceText
    private let chunks: [Chunk]
    let linearCount: Int
    let tocAnchors: [Int: Int]
    let hasAttachment: (String) -> Bool
    let auxiliaryIDs: Set<String>
    private let hiddenStarts: Set<Int>

    init(
        text: SourceText, segments: [FB2Segment], linearCount: Int, bodies: [FB2OutlineNode],
        tocAnchors: [Int: Int], hasAttachment: @escaping (String) -> Bool, auxiliaryIDs: Set<String>
    ) {
        self.text = text
        chunks = segments.map { segment in
            Chunk(
                range: segment.range, ancestors: segment.ancestors.map { ($0.start, $0.openEnd) },
                innerStarts: segment.innerStarts, isFrontmatter: segment.isFrontmatter
            )
        }
        self.linearCount = linearCount
        self.tocAnchors = tocAnchors
        self.hasAttachment = hasAttachment
        self.auxiliaryIDs = auxiliaryIDs
        var hidden: Set<Int> = []
        var stack = bodies
        while let node = stack.popLast() {
            if node.hidden { hidden.insert(node.start) }
            stack.append(contentsOf: node.nodes)
        }
        hiddenStarts = hidden
    }

    func build(segment index: Int) throws -> Element {
        let chunk = chunks[index]
        let isLinear = index < linearCount
        let heads = isLinear ? chunk.ancestors.filter { $0.start != chunk.range.lowerBound } : []
        var bytes: [UInt8] = []
        var headStarts: [(local: Int, source: Int)] = []
        for ancestor in heads {
            headStarts.append((bytes.count, ancestor.start))
            bytes += text.bytes[ancestor.start..<ancestor.openEnd]
        }
        let headLength = bytes.count
        bytes += text.bytes[chunk.range]
        let local = SourceText(bytes: bytes)
        let tree = try SwiftSoup.parse(local.string(0, bytes.count), "", Parser.xmlParser())
        var offsets = SourceNodeOffsets.xml(tree: tree, text: local)
        for (node, position) in offsets {
            if position >= headLength {
                offsets[node] = position - headLength + chunk.range.lowerBound
            } else if let head = headStarts.last(where: { $0.local <= position }) {
                offsets[node] = position - head.local + head.source
            }
        }
        let converter = FB2Converter(hasAttachment: hasAttachment, auxiliaryIDs: auxiliaryIDs, sourceOffsets: offsets)
        guard let sourceBody = XMLElements.first("body", in: tree),
              let body = try converter.convert(sourceBody, rules: isLinear ? FB2Rules.bodyRoot : FB2Rules.notesBodyRoot) as? Element
        else { throw FB2Error.noBodies }

        var byStart: [Int: Element] = [:]
        for element in try body.getAllElements().array() {
            if let start = converter.elementStarts[ObjectIdentifier(element)] { byStart[start] = element }
        }
        for (start, element) in byStart where hiddenStarts.contains(start) {
            try element.attr(HeadingMarkup.hiddenAttribute, "")
        }
        for (start, element) in byStart {
            if let anchor = tocAnchors[start] { try element.attr(FB2TocCollector.anchorAttribute, String(anchor)) }
        }

        let root: Element
        if !isLinear {
            try body.attr("epub:type", "footnotes")
            root = body
        } else {
            // id предков принадлежат секции, где предок начался.
            for ancestor in heads { try byStart[ancestor.start]?.removeAttr("id") }
            let starts = Set(chunk.innerStarts.compactMap { byStart[$0].map(ObjectIdentifier.init) })
            let roots = try FB2SectionSplitter.cut(body: body, starts: starts)
            if chunk.isFrontmatter {
                root = try FB2SectionSplitter.frontmatterRoot(from: roots)
            } else {
                root = roots[0]
            }
        }
        try FB2HTMLShape.normalize(root)
        try Self.mergeAdjacentText(in: root)
        return root
    }

    /// Соседние текстовые узлы — один узел, как после разбора строки.
    private static func mergeAdjacentText(in root: Element) throws {
        for element in try root.getAllElements().array() {
            var previous: TextNode?
            for child in element.getChildNodes() {
                guard let text = child as? TextNode else {
                    previous = nil
                    continue
                }
                if let previous {
                    previous.text(previous.getWholeText() + text.getWholeText())
                    try text.remove()
                } else {
                    previous = text
                }
            }
        }
    }
}
