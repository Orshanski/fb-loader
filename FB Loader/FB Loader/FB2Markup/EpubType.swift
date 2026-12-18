// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/EpubType.swift; добавлено пространство имён (namespace) — его
// здесь берут и разбор, и пакет EPUB.
import SwiftSoup

/// Слова `epub:type` — смысл блока в общей разметке. Разбор FB2 пишет туда же то, что у FB2 держится на месте тега.
nonisolated public enum EpubType {
    public static let namespace = "http://www.idpf.org/2007/ops"

    /// Есть ли у элемента это слово — само или с приставкой словаря (`z3998:poem`).
    public static func has(_ word: String, in element: Element) -> Bool {
        has(word, in: (try? element.attr("epub:type")) ?? "")
    }

    public static func has(_ word: String, in value: String) -> Bool {
        words(in: value).contains(word)
    }

    /// Слова `epub:type` без приставки словаря.
    public static func words(of element: Element) -> [String] {
        words(in: (try? element.attr("epub:type")) ?? "")
    }

    private static func words(in value: String) -> [String] {
        value.split(whereSeparator: \.isWhitespace).map { String($0.split(separator: ":").last ?? $0) }
    }
}

/// Слова `role` (ARIA и DPUB-ARIA), без учёта регистра.
nonisolated public enum MarkupRole {
    public static func has(_ word: String, in element: Element) -> Bool {
        ((try? element.attr("role")) ?? "").lowercased().split(whereSeparator: \.isWhitespace).contains { $0 == word }
    }
}
