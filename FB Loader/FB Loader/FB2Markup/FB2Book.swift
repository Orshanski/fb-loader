// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Book.swift; убраны сведения о книге (FB2Metadata, FB2MetadataReader),
// секция-обложка и её пункт оглавления, места чтения (textPlaces, sourceText), список непонятой разметки и счёт для
// страниц читалки у секции. Секции нумеруются с нуля. Опознаватель из адреса — FB2DescriptionParser.targetID.
import Foundation
import SwiftSoup

nonisolated struct FB2Section {
    let index: Int
    let isLinear: Bool
    /// Опознаватели из файла, ведущие в эту секцию.
    let ids: [String]
}

nonisolated final class FB2Book {
    let sections: [FB2Section]
    let toc: [BookTocEntry]
    /// Вступительная секция (титул, эпиграф книги); nil — её нет.
    let frontmatterSection: Int?

    /// Атрибут, которым разбор метит заголовки для оглавления: читалке он нужен как якорь.
    static let tocAnchorAttribute = FB2TocCollector.anchorAttribute

    private let source: FB2Source
    private let chunks: FB2Chunks

    /// `data` — файл FB2 как есть, в своей кодировке.
    static func make(from data: Data) throws -> FB2Book {
        let source = FB2Source(from: data)
        let outline = FB2Outline.make(text: source.text)
        guard let mainBody = outline.bodies.first else { throw FB2Error.noBodies }
        return try FB2Book(source: source, outline: outline, mainBody: mainBody)
    }

    private init(source: FB2Source, outline: FB2Outline, mainBody: FB2OutlineNode) throws {
        for body in outline.bodies {
            try HeadingMarkup.hideBlanksBetweenHeadings(in: body, FB2OutlineBlocks())
        }
        let (originalToc, anchors) = FB2TocCollector.collect(body: mainBody, auxiliaryIDs: outline.auxiliaryIDs)
        let segments = FB2SectionSplitter.segments(body: mainBody)
        let auxiliary = outline.bodies.dropFirst().map { body in
            FB2Segment(
                start: nil, ancestors: [], range: body.start..<body.end, items: [.node(body)],
                ids: FB2SectionSplitter.ids(of: body)
            )
        }

        frontmatterSection = segments.first?.isFrontmatter == true ? 0 : nil
        sections = (segments + auxiliary).enumerated().map { index, segment in
            FB2Section(index: index, isLinear: index < segments.count, ids: segment.ids)
        }

        var anchorToSection: [Int: Int] = [:]
        for (titleStart, anchor) in anchors {
            guard let index = segments.firstIndex(where: { $0.range.contains(titleStart) }) else { continue }
            anchorToSection[anchor] = index
        }
        toc = Self.flatten(Self.buildToc(originalToc: originalToc, anchorToSection: anchorToSection))

        self.source = source
        chunks = FB2Chunks(
            text: source.text, segments: segments + auxiliary, linearCount: segments.count, bodies: outline.bodies,
            tocAnchors: anchors, hasAttachment: { source.attachment(id: $0) != nil }, auxiliaryIDs: outline.auxiliaryIDs
        )
    }

    /// Тело разметки секции.
    func markup(ofSection index: Int) throws -> Element {
        try chunks.build(segment: index)
    }

    /// Секция и опознаватель, на который ведёт ссылка; он есть и в служебном теле, и в тексте — ведёт в служебное.
    func target(forHref href: String) -> (section: Int, anchor: String?)? {
        let id = FB2DescriptionParser.targetID(href: href)
        let holding = sections.filter { $0.ids.contains(id) }
        let auxiliary = FB2Links.auxiliaryID(href: href, among: chunks.auxiliaryIDs).flatMap { _ in holding.first { !$0.isLinear } }
        return (auxiliary ?? holding.first).map { ($0.index, id) }
    }

    /// Байты вложения, на которое ведёт адрес картинки из разметки; nil — адрес не на вложение или его нет.
    func attachment(forImageAddress address: String) -> Data? {
        FB2ImageAddress.attachmentID(of: address).flatMap(source.attachment(id:))
    }

    // MARK: - Оглавление

    private struct TocNode {
        let label: String
        let section: Int
        let anchor: Int?
        var subitems: [TocNode]
    }

    private static func buildToc(
        originalToc: [FB2TocTopLevel],
        anchorToSection: [Int: Int]
    ) -> [TocNode] {
        func nodes(_ titles: [FB2TocTitle]) -> [TocNode] {
            titles.map { title in
                TocNode(
                    label: title.label,
                    section: anchorToSection[title.anchor] ?? 0,
                    anchor: title.anchor,
                    subitems: nodes(title.subitems)
                )
            }
        }

        return originalToc.compactMap { item in
            guard !item.label.isEmpty else { return nil }
            let section = item.anchor.map { anchorToSection[$0] ?? 0 } ?? 0
            return TocNode(label: item.label, section: section, anchor: item.anchor, subitems: nodes(item.titles))
        }
    }

    /// Плоское оглавление глубина-сначала: действующая глава — последняя запись, начавшаяся не позже
    /// страницы, и при таком порядке это автоматически самый младший заголовок.
    private static func flatten(_ nodes: [TocNode], depth: Int = 0) -> [BookTocEntry] {
        var result: [BookTocEntry] = []
        for node in nodes {
            result.append(
                BookTocEntry(
                    label: node.label,
                    section: node.section,
                    anchor: node.anchor.map(String.init),
                    depth: depth
                )
            )
            result.append(contentsOf: flatten(node.subitems, depth: depth + 1))
        }
        return result
    }
}

nonisolated enum FB2Error: Error {
    case noBodies
}

nonisolated struct FB2OutlineBlocks: HeadingBlocks {
    func children(of node: FB2OutlineNode) -> [HeadingChild<FB2OutlineNode>] {
        node.children.map { child in
            switch child {
            case .node(let node): .node(node)
            case .text(let isBlank, _): .text(isBlank: isBlank)
            }
        }
    }

    func isHeading(_ node: FB2OutlineNode) -> Bool { FB2PageStarts.isHeading(node) }
    func isSubtitle(_ node: FB2OutlineNode) -> Bool { HeadingMarkup.isSubtitle(hasClass: node.hasClass, epubType: "") }
    func isBlank(_ node: FB2OutlineNode) -> Bool { node.isBlank }
    func isVisibleWithoutText(_ node: FB2OutlineNode) -> Bool { node.isPicture }
    func holdsAnchor(_ node: FB2OutlineNode) -> Bool { node.holdsMark }
    func hide(_ node: FB2OutlineNode) { node.hidden = true }
}
