import Foundation
import SwiftSoup

/// Перевод разметки движка в тела документов пакета. Что элемент значил в FB2, движок кладёт в класс и метки
/// `reader-…` (ReaderRoles) — по ним и идёт перевод; стиль пакета держится только на метках.
nonisolated final class EPUBText {
    private let book: FB2Book
    private let images: EPUBImages
    private let headingShift: Int
    /// Документ, в который попадает секция движка.
    private let documentOfSection: [Int: String]

    /// Якорь оглавления движка → адрес в пакете.
    private(set) var tocTargets: [String: String] = [:]
    /// Опознаватели, на которые ведут ссылки-сноски, и тексты этих ссылок.
    private var noteTargets: [String: Set<String>] = [:]

    init(book: FB2Book, images: EPUBImages, headingShift: Int, documentOfSection: [Int: String]) {
        self.book = book
        self.images = images
        self.headingShift = headingShift
        self.documentOfSection = documentOfSection
    }

    /// Тело документа `path` из секций по порядку: каждая, кроме первой, начинает страницу. Служебные секции
    /// (сноски) переводятся после всех линейных: им нужны цели ссылок из текста.
    func body(ofSections indices: [Int], path: String) throws -> Element {
        let body = try EPUBXML.element("body")
        for (offset, index) in indices.enumerated() {
            try Task.checkCancellation()
            let isLinear = book.sections[index].isLinear
            let markup = try book.markup(ofSection: index)
            ReaderRoles.mark(in: markup, headingShift: headingShift)
            let kinds = pictureKinds(in: markup)
            try visit(markup, path: path, isLinear: isLinear, kinds: kinds)
            let holder = try EPUBXML.element(isLinear ? "div" : "section")
            if !isLinear { try holder.attr("epub:type", try markup.attr("epub:type")) }
            if isLinear, offset > 0 { try holder.addClass(EPUBStyle.pageStartClass) }
            for child in markup.getChildNodes() {
                try holder.appendChild(child)
            }
            if isLinear { try keepTogether(in: holder) }
            try body.appendChild(holder)
        }
        return body
    }

    // MARK: - Картинки

    /// Вид картинки в строке с текстом считается на разметке движка, до перевода.
    private func pictureKinds(in body: Element) -> [ObjectIdentifier: ReaderRole] {
        let opening = HeadingMarkup.picturesOpeningSections(in: body)
        var kinds: [ObjectIdentifier: ReaderRole] = [:]
        for image in (try? body.getAllElements().array()) ?? []
        where VisibleMarkup.isImage(tag: image.tagName().lowercased()) && VisibleMarkup.standsInText(picture: image) {
            let id = ObjectIdentifier(image)
            kinds[id] = ReaderRoles.pictureKind(of: image) { opening.contains(id) }
        }
        return kinds
    }

    private func image(_ element: Element, kind: ReaderRole?) throws {
        guard let item = images.item(forImageAddress: try element.attr("src"), in: book) else {
            try element.remove()
            return
        }
        try element.attr("src", EPUBLayout.fromText(item.path))
        if !element.hasAttr("alt") { try element.attr("alt", "") }
        switch kind {
        case .leadPicture?:
            try element.addClass(ReaderRole.leadPicture.className)
        case .icon?:
            guard let height = item.picture.pixelHeight else { break }
            try element.addClass(ReaderRole.icon.className)
            try element.attr("style", "\(EPUBStyle.naturalHeightVariable): \(height)px")
        default:
            break
        }
    }

    // MARK: - Перевод

    private func visit(_ element: Element, path: String, isLinear: Bool, kinds: [ObjectIdentifier: ReaderRole]) throws {
        for child in element.getChildNodes() {
            if child is Comment {
                try child.remove()
            } else if let inner = child as? Element {
                try visit(inner, path: path, isLinear: isLinear, kinds: kinds)
            }
        }
        try translate(element, path: path, isLinear: isLinear, kind: kinds[ObjectIdentifier(element)])
    }

    private func translate(_ element: Element, path: String, isLinear: Bool, kind: ReaderRole?) throws {
        let classes = Set(try element.classNames())
        switch element.tagName() {
        case FB2Rules.imageTag:
            try image(element, kind: kind)
            return
        case "a":
            guard try link(element) else { return }
        case "h1", "h2", "h3", "h4":
            try joinLines(of: element, lineTag: "p")
        case "p" where classes.contains("stanza"):
            _ = try element.tagName("div")
        case "header" where classes.contains("stanza-title"):
            try joinLines(of: element, lineTag: "span")
            _ = try element.tagName("p")
        case "span" where classes.contains("v"):
            _ = try element.tagName("p")
        case "td", "th", "tr":
            try alignmentToStyle(element)
        case "table":
            try element.removeAttr("role")
        case "section" where !isLinear && noteTargets[element.id()] != nil:
            _ = try element.tagName("aside")
            try element.attr("epub:type", "footnote")
            try dropNumberTitle(of: element)
        default:
            break
        }
        try element.removeAttr("xmlns:epub")
        if element.hasAttr(HeadingMarkup.hiddenAttribute) { try element.attr(HeadingMarkup.hiddenAttribute, "hidden") }
        try anchorForToc(element, path: path)
        try keepStyledClasses(element)
    }

    /// false — у ссылки нет цели в книге: она снята, остался текст.
    private func link(_ element: Element) throws -> Bool {
        let href = try element.attr("href")
        guard !href.isEmpty, !Self.isExternal(href) else { return true }
        guard let target = book.target(forHref: href), let document = documentOfSection[target.section] else {
            _ = try element.unwrap()
            return false
        }
        try element.attr("href", EPUBLayout.fromText(document) + (target.anchor.map { "#" + $0 } ?? ""))
        if FootnoteReference.isReference(element), let anchor = target.anchor {
            noteTargets[anchor, default: []].insert(try element.text())
        }
        return true
    }

    private static func isExternal(_ href: String) -> Bool {
        href.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:", options: .regularExpression) != nil
    }

    /// Номер над текстом примечания читалка показывает сама. Номер — заголовок, равный тексту ссылки на примечание
    /// или ему в скобках: движок снимает скобки только со ссылки (FootnoteReference.number).
    private func dropNumberTitle(of note: Element) throws {
        guard let title = note.children().first(), HeadingMarkup.level(tag: title.tagName()) != nil else { return }
        let text = try title.text()
        let numbers = (noteTargets[note.id()] ?? []).flatMap { [$0, "[\($0)]", "(\($0))"] }
        if numbers.contains(text) { try title.remove() }
    }

    /// Строки заголовка у движка — абзацы внутри заголовка; в XHTML так нельзя, строки идут через перевод строки.
    private func joinLines(of element: Element, lineTag: String) throws {
        let lines = element.children().array().filter { $0.tagName() == lineTag }
        for (offset, line) in lines.enumerated() {
            if offset > 0 { try line.before(try EPUBXML.element("br")) }
            _ = try line.tagName("span")
        }
    }

    private func alignmentToStyle(_ element: Element) throws {
        var style: [String] = []
        let align = try element.attr("align")
        if !align.isEmpty { style.append("text-align: \(align)") }
        let valign = try element.attr("valign")
        if !valign.isEmpty { style.append("vertical-align: \(valign)") }
        try element.removeAttr("align")
        try element.removeAttr("valign")
        if !style.isEmpty { try element.attr("style", style.joined(separator: "; ")) }
    }

    private func anchorForToc(_ element: Element, path: String) throws {
        let attribute = FB2Book.tocAnchorAttribute
        guard element.hasAttr(attribute) else { return }
        let anchor = try element.attr(attribute)
        try element.removeAttr(attribute)
        if element.id().isEmpty { try element.attr("id", "toc-" + anchor) }
        tocTargets[anchor] = path + "#" + element.id()
    }

    /// Классы движка, кроме меток `reader-…`, — имена тегов FB2: стилю пакета они не нужны.
    private func keepStyledClasses(_ element: Element) throws {
        for name in try element.classNames() where !name.hasPrefix(ReaderRole.classPrefix) {
            try element.removeClass(name)
        }
        if try element.classNames().isEmpty { try element.removeAttr("class") }
    }

    // MARK: - Разрывы страниц

    /// Обёртки «не рвать внутри» там, где правило движка держит блоки вместе: заголовок со следующим блоком
    /// (PageBreakJoints.keepWithNext) и по два стиха у краёв строфы (keepVerses, `orphans`/`widows` строфы — 2).
    private func keepTogether(in root: Element) throws {
        for stanza in try root.getElementsByClass(ReaderRole.stanza.className).array() {
            let verses = stanza.children().array().filter { $0.hasClass(ReaderRole.verse.className) }
            if verses.count < 4 {
                try stanza.addClass(EPUBStyle.keepTogetherClass)
            } else {
                try wrap(Array(verses.prefix(2)))
                try wrap(Array(verses.suffix(2)))
            }
        }
        for parent in try root.getAllElements().array() {
            let children = parent.children().array()
            var index = 0
            while index < children.count {
                guard Self.keepsWithNext(children[index]) else {
                    index += 1
                    continue
                }
                var end = index
                while end + 1 < children.count, Self.keepsWithNext(children[end + 1]) { end += 1 }
                if end + 1 < children.count, try !Self.holdsSections(children[end + 1]) { end += 1 }
                if end > index { try wrap(Array(children[index...end])) }
                index = end + 1
            }
        }
    }

    private static func keepsWithNext(_ element: Element) -> Bool {
        [ReaderRole.heading, .subtitle, .stanzaTitle].contains { element.hasClass($0.className) }
    }

    /// Раздел целиком в обёртку не идёт: его заголовок держится со своим текстом сам.
    private static func holdsSections(_ element: Element) throws -> Bool {
        try element.tagName() == "section" || !element.getElementsByTag("section").isEmpty()
    }

    private func wrap(_ elements: [Element]) throws {
        guard let first = elements.first else { return }
        let wrapper = try EPUBXML.element("div")
        try wrapper.addClass(EPUBStyle.keepTogetherClass)
        try first.before(wrapper)
        for element in elements {
            try wrapper.appendChild(element)
        }
    }
}
