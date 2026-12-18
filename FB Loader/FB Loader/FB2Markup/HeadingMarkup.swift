// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/HeadingMarkup.swift.
import SwiftSoup

/// Заголовки и пустые блоки между ними — одно правило для FB2 и EPUB.
nonisolated public enum HeadingMarkup {
    private static let headings: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]
    private static let headingGroups: Set<String> = ["header", "hgroup"]

    /// Элемент заголовка общей разметки: в него разборы FB2 и EPUB кладут один заголовок целиком.
    public static func isHeading(tag: String) -> Bool {
        headings.contains(tag.lowercased())
    }

    /// Номер уровня в теге заголовка h1–h6; nil — тег не заголовка.
    public static func level(tag: String) -> Int? {
        isHeading(tag: tag) ? Int(tag.dropFirst()) : nil
    }

    /// Заголовок блоком: h1–h6, а header и hgroup — целиком, если в них есть заголовок.
    public static func isHeading(tag: String, childTags: @autoclosure () -> [String]) -> Bool {
        if isHeading(tag: tag) { return true }
        guard headingGroups.contains(tag.lowercased()) else { return false }
        return childTags().contains { isHeading(tag: $0) }
    }

    /// Подзаголовок: подзаголовок FB2 или `epub:type subtitle`.
    public static func isSubtitle(_ element: Element) -> Bool {
        isSubtitle(hasClass: element.hasClass, epubType: (try? element.attr("epub:type")) ?? "")
    }

    public static func isSubtitle(hasClass: (String) -> Bool, epubType: String) -> Bool {
        hasClass("subtitle") || EpubType.has("subtitle", in: epubType)
    }

    public static func isHeading(_ element: Element) -> Bool {
        isHeading(tag: element.tagName(), childTags: element.children().array().map { $0.tagName() })
    }

    /// Элемент — заголовок или стоит внутри заголовка, на любой глубине.
    public static func isInHeading(_ element: Element) -> Bool {
        Ancestry.nearest(from: element) { isHeading($0) } != nil
    }

    public static let hiddenAttribute = "hidden"

    /// Скрываются, а не удаляются: дерево книги остаётся как в файле. Блок с меткой не скрывается:
    /// у скрытого ссылка книги теряет цель.
    public static func hideBlanksBetweenHeadings(in root: Element) throws {
        try hideBlanksBetweenHeadings(in: root, ElementHeadingBlocks())
    }

    public static func hideBlanksBetweenHeadings<Blocks: HeadingBlocks>(in root: Blocks.Node, _ blocks: Blocks) throws {
        var blanksUnderHeading: [Blocks.Node]?
        try walk(root, blocks) { step in
            switch step {
            case .heading:
                for blank in blanksUnderHeading ?? [] where !blocks.holdsAnchor(blank) {
                    try blocks.hide(blank)
                }
                blanksUnderHeading = []
            case .blank(let element):
                blanksUnderHeading?.append(element)
            case .text, .visibleWithoutText:
                blanksUnderHeading = nil
            case .block:
                break
            }
            return true
        }
    }

    /// Картинки, которые стоят раньше текста главы или раздела: от начала разметки, заголовка или подзаголовка до
    /// первого текста или линейки. Эпиграф и аннотация (`SectionStack`) — ещё не текст раздела.
    public static func picturesOpeningSections(in body: Element) -> Set<ObjectIdentifier> {
        var opensSection = true
        var result: Set<ObjectIdentifier> = []
        walk(body, ElementHeadingBlocks()) { step in
            switch step {
            case .heading:
                opensSection = true
            case .blank:
                break
            case .text:
                opensSection = false
            case .visibleWithoutText(let element), .block(let element):
                if SectionStack.block(of: element) == .betweenHeadings {
                    if opensSection { result.formUnion(VisibleMarkup.pictures(in: element).map(ObjectIdentifier.init)) }
                    return false
                }
                if case .visibleWithoutText = step { opensSection = false }
            }
            return true
        }
        return result
    }

    private enum Step<Node> {
        /// Заголовок или подзаголовок.
        case heading
        case text
        case blank(Node)
        case visibleWithoutText(Node)
        case block(Node)
    }

    /// Разметка в порядке чтения; внутрь `.block` обход идёт, если `visit` вернул true.
    private static func walk<Blocks: HeadingBlocks>(
        _ parent: Blocks.Node, _ blocks: Blocks, visit: (Step<Blocks.Node>) throws -> Bool
    ) rethrows {
        for child in blocks.children(of: parent) {
            switch child {
            case .text(let isBlank):
                if !isBlank { _ = try visit(.text) }
            case .node(let element):
                if blocks.isHeading(element) || blocks.isSubtitle(element) {
                    _ = try visit(.heading)
                } else if blocks.isBlank(element) {
                    _ = try visit(.blank(element))
                } else if blocks.isVisibleWithoutText(element) {
                    _ = try visit(.visibleWithoutText(element))
                } else if try visit(.block(element)) {
                    try walk(element, blocks, visit: visit)
                }
            }
        }
    }
}

nonisolated public enum HeadingChild<Node> {
    case node(Node)
    case text(isBlank: Bool)
}

nonisolated public protocol HeadingBlocks {
    associatedtype Node
    func children(of node: Node) -> [HeadingChild<Node>]
    func isHeading(_ node: Node) -> Bool
    func isSubtitle(_ node: Node) -> Bool
    func isBlank(_ node: Node) -> Bool
    func isVisibleWithoutText(_ node: Node) -> Bool
    func holdsAnchor(_ node: Node) -> Bool
    func hide(_ node: Node) throws
}

nonisolated struct ElementHeadingBlocks: HeadingBlocks {

    func children(of node: Element) -> [HeadingChild<Element>] {
        node.getChildNodes().map { child in
            if let element = child as? Element { return .node(element) }
            return .text(isBlank: VisibleMarkup.isBlank(child))
        }
    }

    func isHeading(_ node: Element) -> Bool { HeadingMarkup.isHeading(node) }
    func isSubtitle(_ node: Element) -> Bool { HeadingMarkup.isSubtitle(node) }
    func isBlank(_ node: Element) -> Bool { VisibleMarkup.isBlank(node) }
    func isVisibleWithoutText(_ node: Element) -> Bool { VisibleMarkup.isVisibleWithoutText(node) }
    func holdsAnchor(_ node: Element) -> Bool { EmptyLines.holdsAnchor(node) }
    func hide(_ node: Element) throws { try node.attr(HeadingMarkup.hiddenAttribute, "") }
}
