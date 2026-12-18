// Копия ReaderEngine 1945ca1: Sources/FB2/FB2HTMLShape.swift.
import Foundation
import SwiftSoup

/// Вложенность таблицы, которую строит разбор разметки как HTML: строки — внутри tbody, текст вне ячеек — перед
/// таблицей. Вёрстка таблиц ждёт её такой.
nonisolated enum FB2HTMLShape {
    static func normalize(_ root: Element) throws {
        for table in try root.getElementsByTag(TableMarkup.tableTag).array() {
            try addBody(to: table)
        }
    }

    private static func addBody(to table: Element) throws {
        guard let parent = table.parent() else { return }
        var position = table.siblingIndex
        for holder in [table] + table.children().array().filter({ $0.tagName() == "tr" }) {
            for case let text as TextNode in holder.getChildNodes() where VisibleMarkup.hasText(text) {
                try text.remove()
                _ = try parent.insertChildren(position, [text])
                position += 1
            }
        }
        let children = table.getChildNodes()
        guard let first = children.firstIndex(where: { ($0 as? Element)?.tagName() == "tr" }) else { return }
        let body = Element(try Tag.valueOf("tbody"), [])
        for child in children[first...] {
            try child.remove()
            try body.appendChild(child)
        }
        try table.appendChild(body)
    }
}
