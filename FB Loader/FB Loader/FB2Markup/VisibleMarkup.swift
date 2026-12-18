// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/VisibleMarkup.swift.
import Foundation
import SwiftSoup

/// Узел, о котором решается, что видно: разметка до стилей или дерево со стилями.
nonisolated public protocol VisibleNode {
    /// Текст узла; nil — узел не текстовый.
    var shownText: String? { get }
    /// Видно и без текста: картинка, линейка; у дерева со стилями — ещё блок, который и пустым занимает место.
    var showsWithoutText: Bool { get }
    /// Не показывается: комментарий, скрытое атрибутом или стилем.
    var isNotShown: Bool { get }
    var shownChildren: [Self] { get }
}

nonisolated public struct MarkupNode: VisibleNode {
    public let node: Node
    /// Узлы, которые не показываются, хотя в разметке есть.
    private let skipped: Set<ObjectIdentifier>

    public init(_ node: Node, skipping skipped: Set<ObjectIdentifier> = []) {
        self.node = node
        self.skipped = skipped
    }

    public var shownText: String? { (node as? TextNode)?.getWholeText() }

    public var showsWithoutText: Bool { (node as? Element).map(VisibleMarkup.isVisibleWithoutText) ?? false }

    public var isNotShown: Bool {
        node is Comment || (node as? Element).map(VisibleMarkup.isHiddenByAttribute) == true
            || skipped.contains(ObjectIdentifier(node))
    }

    public var shownChildren: [MarkupNode] { node.getChildNodes().map { MarkupNode($0, skipping: skipped) } }
}

/// Что из разметки видно на странице — одно определение для разбора FB2, EPUB и вёрстки.
nonisolated public enum VisibleMarkup {
    /// Картинки, которые вёрстка рисует сами.
    private static let imageTags: Set<String> = ["img", "image"]
    /// Картинки книги: svg — тоже картинка, рисуется она вложенной картинкой.
    private static let pictureTags = imageTags.union(["svg"])
    /// Теги картинок: img, image и svg.
    public static var pictureTagNames: Set<String> { pictureTags }
    private static let visibleWithoutText = pictureTags.union(["hr"])

    /// Атрибуты адреса картинки по порядку: первый непустой — адрес.
    public static let imageAddressAttributes = ["src"] + drawingImageAddressAttributes
    /// То же у картинки внутри рисунка SVG: src там не адрес.
    public static let drawingImageAddressAttributes = ["xlink:href", "href"]

    /// Строка без видимых знаков.
    public static func isBlank(text: String) -> Bool {
        !text.unicodeScalars.contains { !isInvisible($0) }
    }

    /// Есть ли видимый текст.
    public static func hasText(_ node: Node) -> Bool {
        hasText(MarkupNode(node))
    }

    public static func hasText<N: VisibleNode>(_ node: N) -> Bool {
        if node.isNotShown { return false }
        if let text = node.shownText { return !isBlank(text: text) }
        return node.shownChildren.contains { hasText($0) }
    }

    /// Знак, которого не видно: пробел любого рода, в том числе неразрывный, и знак нулевой ширины.
    @inlinable
    public static func isInvisible(_ scalar: Unicode.Scalar) -> Bool {
        isWhitespace(scalar) || isZeroWidth(scalar)
    }

    /// Связка: невидима и не даёт разорвать строку.
    public static let wordJoiner: Unicode.Scalar = "\u{2060}"

    @inlinable
    public static func isZeroWidth(_ scalar: Unicode.Scalar) -> Bool {
        (0x200B...0x200D).contains(scalar.value) || scalar.value == 0xFEFF || scalar == wordJoiner
    }

    /// Внутри строки у знака нет глифа: знак нулевой ширины или мягкий перенос.
    @inlinable
    public static func hasNoGlyph(_ scalar: Unicode.Scalar) -> Bool {
        isZeroWidth(scalar) || scalar == BookText.softHyphen
    }

    /// Блочные элементы HTML по умолчанию — html.spec.whatwg.org/multipage/rendering.html, раздел
    /// Rendering.
    public static let blockTags: Set<String> = [
        "address", "article", "aside", "blockquote", "center", "dd", "details", "dir", "div", "dl", "dt",
        "fieldset", "figcaption", "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6",
        "header", "hgroup", "hr", "legend", "li", "listing", "main", "menu", "nav", "ol", "p",
        "plaintext", "pre", "search", "section", "summary", "table", "ul", "xmp",
    ]

    public static let boldTags: Set<String> = ["b", "strong"]
    public static let italicTags: Set<String> = ["cite", "em", "i"]

    /// Элемент стоит своими строками по тегу, до стилей: блок или ячейка таблицы.
    public static func hasOwnLines(tag: String) -> Bool {
        blockTags.contains(tag.lowercased()) || TableMarkup.isCell(tag: tag)
    }

    /// Абзац узла — ближайший элемент над ним, который стоит своими строками, или body.
    public static func paragraph(of node: Node) -> Element? {
        Ancestry.nearest(from: node.parent() as? Element) { hasOwnLines(tag: $0.tagName()) || $0.tagName().lowercased() == "body" }
    }

    /// Строки блока: его текст и картинки в порядке чтения, сквозь строчные обёртки; вложенный блок и элемент
    /// `isOwnLine` разрывают строки — по обе стороны отдельные куски.
    public static func lineRuns(of block: Element, isOwnLine: (Element) -> Bool = { _ in false }) -> [[Node]] {
        var runs: [[Node]] = [[]]
        func collect(_ node: Node) {
            guard let element = node as? Element else {
                if node is TextNode { runs[runs.count - 1].append(node) }
                return
            }
            if isPicture(element) {
                runs[runs.count - 1].append(element)
            } else if hasOwnLines(tag: element.tagName()) || isOwnLine(element) {
                runs.append([])
            } else {
                element.getChildNodes().forEach(collect)
            }
        }
        block.getChildNodes().forEach(collect)
        return runs
    }

    /// Текст в строках абзаца картинки: до неё и после неё, до вложенного блока.
    public static func textAround(picture: Element) -> (before: Bool, after: Bool) {
        guard let block = paragraph(of: picture),
              let run = lineRuns(of: block).first(where: { $0.contains { $0 === picture } }),
              let index = run.firstIndex(where: { $0 === picture })
        else { return (false, false) }
        return (run[..<index].contains(where: hasText), run[(index + 1)...].contains(where: hasText))
    }

    /// Картинка стоит в строке с текстом своего абзаца.
    public static func standsInText(picture: Element) -> Bool {
        let text = textAround(picture: picture)
        return text.before || text.after
    }

    /// Свойства знака пробела.
    @frozen
    public struct Space: Sendable {
        public var isNoBreak = false
        /// Выключка тянет и сжимает его.
        public var stretches = false
        /// Подряд идущие дают один, у края строки их нет (css-text-3 § 4.1).
        public var collapses = false
        public var isTab = false

        @inlinable
        init() {}
    }

    /// nil — знак не пробел.
    @inlinable
    public static func space(_ scalar: Unicode.Scalar) -> Space? {
        guard isWhitespace(scalar) else { return nil }
        var space = Space()
        switch scalar.value {
        case 0x20:
            space.stretches = true
            space.collapses = true
        case 0x09:
            space.isTab = true
            space.collapses = true
        case 0x0A, 0x0C, 0x0D:
            space.collapses = true
        case 0xA0:
            space.isNoBreak = true
            space.stretches = true
        case 0x2007, 0x202F:
            space.isNoBreak = true
        default:
            break
        }
        return space
    }

    /// Вереницы схлопываемых пробелов — один пробел, края обрезаются; неразрывные остаются.
    public static func collapsingSpaces(_ text: String) -> String {
        var result = ""
        result.unicodeScalars.reserveCapacity(text.unicodeScalars.count)
        var spaces = SpaceCollapsing()
        for scalar in text.unicodeScalars {
            if let shown = spaces.shown(scalar) { result.unicodeScalars.append(shown) }
        }
        if spaces.endLine() { result.unicodeScalars.removeLast() }
        return result
    }

    @inlinable
    public static func isWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        // Латиница и кириллица — без обращения к свойствам Unicode: на тексте книги это почти все знаки, а свойства
        // читаются медленно.
        let value = scalar.value
        if value < 0x80 { return value == 0x20 || (0x09...0x0D).contains(value) }
        if (0x400...0x47F).contains(value) { return false }
        return scalar.properties.isWhitespace
    }

    public static func isPicture(tag: String) -> Bool {
        pictureTags.contains(tag.lowercased())
    }

    public static func isPicture(_ element: Element) -> Bool {
        isPicture(tag: element.tagName())
    }

    /// Картинка, которую вёрстка рисует сама: img или image.
    public static func isImage(tag: String) -> Bool {
        imageTags.contains(tag.lowercased())
    }

    /// Картинка-обёртка, которую вёрстка рисует вложенной картинкой: svg.
    public static func isImageWrapper(tag: String) -> Bool {
        isPicture(tag: tag) && !isImage(tag: tag)
    }

    /// Часть ли элемент картинки-обёртки: она сама или что-то внутри неё.
    public static func isInImageWrapper(_ element: Element) -> Bool {
        Ancestry.nearest(from: element) { isImageWrapper(tag: $0.tagName()) } != nil
    }

    /// Картинка, которой целиком рисуется обёртка (svg); nil — обёртка рисует что-то ещё или картинки в ней нет.
    public static func embeddedImage(in wrapper: Element) -> Element? {
        let inner = ((try? wrapper.getAllElements().array()) ?? []).filter { $0 !== wrapper }
        let images = inner.filter { isImage(tag: $0.tagName()) }
        guard images.count == 1,
              inner.allSatisfy({ isImage(tag: $0.tagName()) || partsAroundImage.contains($0.tagName().lowercased()) })
        else { return nil }
        return images[0]
    }

    private static let partsAroundImage: Set<String> = ["g", "title", "desc", "metadata"]

    /// Адрес картинки по её атрибутам; nil — адреса нет.
    public static func imageAddress(in attributes: [String: String]) -> String? {
        imageAddress { attributes[$0] }
    }

    private static func imageAddress(_ value: (_ attribute: String) -> String?) -> String? {
        for attribute in imageAddressAttributes {
            if let address = value(attribute), !address.isEmpty { return address }
        }
        return nil
    }

    public static func containsPicture(_ element: Element) -> Bool {
        if isPicture(element) { return true }
        return element.children().array().contains(where: containsPicture)
    }

    /// Атрибут `hidden` — то же, что `display: none`, кроме `until-found`.
    public static func isHiddenByAttribute(_ element: Element) -> Bool {
        element.hasAttr(HeadingMarkup.hiddenAttribute)
            && ((try? element.attr(HeadingMarkup.hiddenAttribute)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            != "until-found"
    }

    /// Блок занят картинкой: картинка есть, текста нет.
    public static func isPictureOnly(_ element: Element) -> Bool {
        isPictureOnly(containsPicture: containsPicture(element), hasText: hasText(element))
    }

    public static func isPictureOnly(containsPicture: Bool, hasText: Bool) -> Bool {
        containsPicture && !hasText
    }

    /// Единственная картинка элемента сквозь любые обёртки: в нём одна картинка и нет видимого текста.
    public static func soleImage(in element: Element) -> Element? {
        guard isPictureOnly(element) else { return nil }
        let found = pictures(in: element)
        return found.count == 1 ? found[0] : nil
    }

    /// Адрес картинки, как он стоит в книге: у обёртки — адрес вложенной картинки; без адреса — пустая строка.
    public static func pictureAddress(_ element: Element) -> String {
        let image = isImage(tag: element.tagName()) ? element : embeddedImage(in: element)
        guard let image else { return "" }
        return imageAddress { try? image.attr($0) } ?? ""
    }

    /// Картинки книги внутри элемента в порядке чтения, сам элемент — тоже; картинка внутри обёртки — часть обёртки.
    public static func pictures(in root: Element) -> [Element] {
        var result: [Element] = []
        var stack: [Element] = [root]
        while let element = stack.popLast() {
            if isPicture(element) {
                result.append(element)
            } else {
                stack.append(contentsOf: element.children().array().reversed())
            }
        }
        return result
    }

    public static func isVisibleWithoutText(_ element: Element) -> Bool {
        isVisibleWithoutText(tag: element.tagName())
    }

    public static func isVisibleWithoutText(tag: String) -> Bool {
        visibleWithoutText.contains(tag.lowercased())
    }

    /// Ничего не видно: ни текста, ни картинок, ни линеек.
    public static func isBlank(_ node: Node) -> Bool {
        isBlank(MarkupNode(node))
    }

    public static func isBlank<N: VisibleNode>(_ node: N) -> Bool {
        if node.isNotShown { return true }
        if let text = node.shownText { return isBlank(text: text) }
        if node.showsWithoutText { return false }
        return node.shownChildren.allSatisfy { isBlank($0) }
    }
}
