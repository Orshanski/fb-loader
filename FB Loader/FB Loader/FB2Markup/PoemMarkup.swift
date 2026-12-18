// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/PoemMarkup.swift.
import SwiftSoup

/// Стихи по разметке книги: стихотворение, строфа, её название, стих.
nonisolated public enum PoemMarkup {
    public static func isPoem(_ element: Element) -> Bool {
        isPoem(hasClass: element.hasClass, epubType: (try? element.attr("epub:type")) ?? "")
    }

    public static func isPoem(hasClass: (String) -> Bool, epubType: String) -> Bool {
        hasClass("poem") || epubTypes.contains { EpubType.has($0, in: epubType) }
    }

    // Класс `verse` у книг значит строку, а не стихи, поэтому эти слова ищутся только в `epub:type`.
    private static let epubTypes = ["poem", "verse", "song", "hymn"]

    /// Строфа: строфа FB2, `verse-paragraph` EPUB, стихотворение одним абзацем или абзац, стоящий прямо в
    /// стихотворении либо в его разделе.
    public static func isStanza(_ element: Element) -> Bool {
        if QuoteMarkup.isTextAuthor(element) || QuoteMarkup.isDate(element) { return false }
        if element.hasClass("stanza") || EpubType.has("verse-paragraph", in: element) { return true }
        guard element.tagName().lowercased() == "p", !HeadingMarkup.isSubtitle(element) else { return false }
        return isPoem(element) || Ancestry.nearest(from: element.parent()) { isPoem($0) || $0.tagName().lowercased() != "section" }.map(isPoem) ?? false
    }

    /// Название строфы: перевод FB2 даёт ему класс stanza-title.
    public static func isStanzaTitle(_ element: Element) -> Bool {
        element.hasClass("stanza-title")
    }

    /// Стих: дочерний элемент строфы, у которой нет текста мимо таких элементов. Элемент с переносом внутри —
    /// не стих, а несколько.
    public static func isVerseLine(_ element: Element) -> Bool {
        func isLine(_ element: Element) -> Bool { lineTags.contains(element.tagName().lowercased()) }
        guard isLine(element), let stanza = element.parent(), isStanza(stanza),
              !isStanza(element), !standsBesideVerses(element)
        else { return false }
        let besideLines = VisibleMarkup.lineRuns(of: stanza) { isLine($0) && $0.parent() === stanza }
        return !besideLines.joined().contains(where: VisibleMarkup.hasText) && !holdsBreak(element)
    }

    /// Текст элемента — стихи строфы, размечены они по одному или разделены переносами.
    public static func holdsVerses(_ element: Element) -> Bool {
        guard let part = Ancestry.nearest(from: element, where: { isStanza($0) || standsBesideVerses($0) }) else { return false }
        return isStanza(part) && !isStanzaTitle(part)
    }

    /// Часть строфы, которая не стихи.
    private static func standsBesideVerses(_ element: Element) -> Bool {
        isStanzaTitle(element) || HeadingMarkup.isHeading(element) || HeadingMarkup.isSubtitle(element)
            || QuoteMarkup.isTextAuthor(element) || QuoteMarkup.isDate(element)
    }

    private static let lineTags: Set<String> = ["span", "p", "div"]

    private static func holdsBreak(_ element: Element) -> Bool {
        element.children().array().contains { EmptyLines.isBreak(tag: $0.tagName()) || holdsBreak($0) }
    }

    /// Элемент — стихи или лежит внутри них.
    public static func isInsidePoem(_ element: Element) -> Bool {
        Ancestry.nearest(from: element) { isPoem($0) || isStanza($0) } != nil
    }
}
