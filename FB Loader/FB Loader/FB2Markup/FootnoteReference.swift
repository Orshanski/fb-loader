// Копия ReaderEngine 1945ca1: Sources/FootnoteMarkup/FootnoteReference.swift.
import Foundation
import SwiftSoup

/// Признак ссылки на сноску в разметке книги: один для вёрстки и для подготовки секций EPUB.
nonisolated public enum FootnoteReference {

    /// Сноска ли эта ссылка: сначала по пометке книги о роде ссылки, а если её нет — по виду
    /// маркера, надстрочному номерку.
    public static func isReference(_ element: Element) -> Bool {
        ["noteref", "biblioref", "glossref"].contains { isMarked(element, as: $0) } || isSuperscript(element)
    }

    /// Книга пометила ссылку как ссылку на сноску (не на литературу и не на термин).
    public static func isMarkedNote(_ element: Element) -> Bool {
        isMarked(element, as: "noteref")
    }

    /// Пометка рода ссылки: слово в `epub:type` или `doc-…` в `role`.
    private static func isMarked(_ element: Element, as kind: String) -> Bool {
        EpubType.has(kind, in: element) || MarkupRole.has("doc-" + kind, in: element)
    }

    /// Надстрочный маркер: сама ссылка, любой её предок или единственный вложенный кусок.
    public static func isSuperscript(_ element: Element) -> Bool {
        if isInSup(element) { return true }
        let inner = element.children().array()
        return inner.count == 1 && isSup(inner[0])
    }

    /// Надстрочный ли элемент по разметке: он сам `sup` или стоит внутри него.
    public static func isInSup(_ element: Element) -> Bool {
        Ancestry.nearest(from: element, where: isSup) != nil
    }

    private static func isSup(_ element: Element) -> Bool { element.tagName() == "sup" }

    /// Номер сноски без обрамляющих скобок: «[5]» и «(5)» → «5»; скобка только с одного края или внутри номера
    /// остаётся. `skipped` — снятая в начале скобка, 0 или 1.
    public static func number(_ text: String) -> (text: String, skipped: Int) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for (open, close) in [("[", "]"), ("(", ")")] {
            guard trimmed.count > 2, trimmed.hasPrefix(open), trimmed.hasSuffix(close) else { continue }
            let inner = trimmed.dropFirst().dropLast()
            guard !inner.contains(open), !inner.contains(close) else { continue }
            return (inner.trimmingCharacters(in: .whitespacesAndNewlines), 1)
        }
        return (trimmed, 0)
    }
}
