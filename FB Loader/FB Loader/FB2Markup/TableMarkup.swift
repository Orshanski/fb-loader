// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/TableMarkup.swift.
import SwiftSoup

/// Часть таблицы — значение CSS `display`, которое её делает (CSS 2.1, 17.2).
nonisolated public enum TablePart: String, Sendable {
    case table
    case caption = "table-caption"
    case headerGroup = "table-header-group"
    case bodyGroup = "table-row-group"
    case footerGroup = "table-footer-group"
    case row = "table-row"
    case cell = "table-cell"
}

/// Таблица и ячейка в разметке — одно правило для FB2 и EPUB.
nonisolated public enum TableMarkup {
    public static let tableTag = "table"
    private static let headerCellTag = "th"

    /// Части таблицы по тегам HTML: html.spec.whatwg.org/multipage/rendering.html, раздел про таблицы.
    public static let parts: [String: TablePart] = [
        tableTag: .table, "caption": .caption, "thead": .headerGroup, "tbody": .bodyGroup, "tfoot": .footerGroup,
        "tr": .row, "td": .cell, headerCellTag: .cell,
    ]

    public static func part(tag: String) -> TablePart? {
        parts[tag.lowercased()]
    }

    public static func isTable(tag: String) -> Bool {
        part(tag: tag) == .table
    }

    public static func isCell(tag: String) -> Bool {
        part(tag: tag) == .cell
    }

    public static func isHeaderCell(tag: String) -> Bool {
        tag.lowercased() == headerCellTag
    }

    /// Ближайшая таблица, в которой стоит элемент; сам элемент не считается.
    public static func table(around element: Element) -> Element? {
        Ancestry.nearest(from: element.parent()) { isTable(tag: $0.tagName()) }
    }
}
