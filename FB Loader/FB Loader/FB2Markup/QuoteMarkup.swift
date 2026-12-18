// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/QuoteMarkup.swift.
import SwiftSoup

/// Цитатный блок по разметке книги: цитата, аннотация, стихи, эпиграф. Такой блок сам ведёт вёрстку своих картинок.
nonisolated public enum QuoteMarkup {
    public enum Block: Sendable {
        case epigraph
        case poem
        /// Часть стихотворения, а не цитатный блок.
        case stanza
        case annotation
        case cite

        public var isQuote: Bool { self != .stanza }
    }

    /// Вид блока; помеченный и эпиграфом, и стихами — эпиграф. Цитата — цитата FB2 или blockquote без другого вида.
    /// Стихи ли текст внутри блока, отвечает `PoemMarkup`: стихи эпиграфа остаются стихами.
    public static func block(of element: Element) -> Block? {
        if EpigraphMarkup.isEpigraph(element) { return .epigraph }
        if PoemMarkup.isPoem(element) { return .poem }
        if PoemMarkup.isStanza(element) { return .stanza }
        if isAnnotation(hasClass: element.hasClass) { return .annotation }
        return isCite(hasClass: element.hasClass) || element.tagName().lowercased() == "blockquote" ? .cite : nil
    }

    /// Аннотация: класс аннотации FB2, его же ставят конверсии FB2 в EPUB.
    public static func isAnnotation(hasClass: (String) -> Bool) -> Bool {
        hasClass("annotation")
    }

    /// Цитата FB2 и её класс в конверсиях.
    public static func isCite(hasClass: (String) -> Bool) -> Bool {
        hasClass("cite")
    }

    /// Подпись автора под эпиграфом, цитатой или стихами: подпись FB2 или вложенная цитата без блоков в последних
    /// строках цитатного блока после его текста — так конверсии FB2 в EPUB (Calibre) пишут подпись, строку за строкой.
    public static func isTextAuthor(_ element: Element) -> Bool {
        if isTextAuthor(hasClass: element.hasClass) { return true }
        guard isSignatureLine(element), let parent = element.parent(), isInsideQuote(element) else { return false }
        let siblings = parent.children().array().filter { VisibleMarkup.hasText($0) }
        let tailStart = siblings.lastIndex { !isSignatureLine($0) }.map { $0 + 1 } ?? siblings.count
        return tailStart > 0 && siblings[tailStart...].contains { $0 === element }
    }

    /// Вложенная цитата с текстом и без блоков внутри.
    private static func isSignatureLine(_ element: Element) -> Bool {
        element.tagName().lowercased() == "blockquote" && VisibleMarkup.hasText(element)
            && !element.children().array().contains(where: { VisibleMarkup.hasOwnLines(tag: $0.tagName()) })
    }

    public static func isTextAuthor(hasClass: (String) -> Bool) -> Bool {
        hasClass("text-author")
    }

    public static func isDate(_ element: Element) -> Bool {
        isDate(hasClass: element.hasClass)
    }

    public static func isDate(hasClass: (String) -> Bool) -> Bool {
        hasClass("date")
    }

    /// Элемент лежит внутри цитатного блока.
    public static func isInsideQuote(_ element: Element) -> Bool {
        Ancestry.nearest(from: element.parent()) { block(of: $0)?.isQuote == true } != nil
    }
}
