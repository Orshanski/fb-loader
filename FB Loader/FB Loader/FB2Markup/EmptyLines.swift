// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/EmptyLines.swift.
import SwiftSoup

/// Пустые строки книги среди детей одного родителя — одно правило для разметки до стилей и для дерева со стилями.
nonisolated public enum EmptyLines {
    public enum Item {
        case emptyLine(isBreak: Bool)
        /// Пустой элемент с якорем: места не занимает и вереницу не рвёт, даже если это `p`.
        case anchor
        /// Содержимое: в строке (текст, строчный элемент) или блоком.
        case content(inLine: Bool)
        /// Не занимает места и вереницу не рвёт: пробелы между тегами, пустой элемент не `p`.
        case ignored
        /// Принудительный разрыв страницы: вереницу рвёт, раздел не открывает.
        case pageBreak
    }

    public enum Outcome: Equatable {
        /// Между блоками — пауза, в строке — конец строки.
        case stays
        /// Второй перенос подряд внутри строки: вместе с первым даёт одну пустую строку.
        case secondBreak
        /// Несколько переносов между строкой и следующим блоком: одна пустая строка своим абзацем.
        case pauseBeforeBlock
        case dropped
        case notEmptyLine
    }

    /// `endsBlock` — за последним ребёнком кончается блок, и пустые строки в конце уходят.
    public static func outcomes(_ items: [Item], endsBlock: Bool) -> [Outcome] {
        var result = [Outcome](repeating: .notEmptyLine, count: items.count)
        let significant = items.indices.filter {
            switch items[$0] {
            case .ignored, .anchor: false
            default: true
            }
        }
        var position = 0
        while position < significant.count {
            guard case .emptyLine = items[significant[position]] else {
                position += 1
                continue
            }
            var end = position
            while end + 1 < significant.count, case .emptyLine = items[significant[end + 1]] { end += 1 }
            let run = Array(significant[position...end])
            let before = position > 0 ? items[significant[position - 1]] : nil
            let after = end + 1 < significant.count ? items[significant[end + 1]] : nil
            for (order, index) in run.enumerated() { result[index] = order == 0 ? .stays : .dropped }
            if after == nil && endsBlock {
                for index in run { result[index] = .dropped }
            } else if isInLine(before), isBlock(after), isBreak(items[run[0]]) {
                // Строку и так кончает следующий блок: одиночный перенос перед ним дал бы лишнюю пустую строку.
                result[run[0]] = run.count == 1 ? .dropped : .pauseBeforeBlock
            } else if run.count > 1, isBreak(items[run[0]]), isBreak(items[run[1]]), isInLine(before), isInLine(after) {
                result[run[1]] = .secondBreak
            }
            position = end + 1
        }
        return result
    }

    /// То же для детей в разметке до стилей.
    public static func outcomes(among nodes: [Node], endsBlock: Bool) -> [Outcome] {
        outcomes(nodes.map(item(of:)), endsBlock: endsBlock)
    }

    private static func isBreak(_ item: Item) -> Bool {
        if case .emptyLine(true) = item { return true }
        return false
    }

    private static func isInLine(_ item: Item?) -> Bool {
        if case .content(true)? = item { return true }
        return false
    }

    private static func isBlock(_ item: Item?) -> Bool {
        switch item {
        case .content(false)?, .pageBreak?: true
        default: false
        }
    }

    /// Пустые элементы среди детей в разметке до стилей, которых в потоке строк нет; второй перенос подряд внутри
    /// строки — часть той же пустой строки. Пустые элементы других тегов, кроме `br`, `p` и `div` (якоря, метки
    /// страниц), в потоке остаются: по ним окно умной вёрстки находит свои границы, и сохранённые ответы держатся за
    /// эти окна.
    public static func skipped(among nodes: [Node]) -> Set<ObjectIdentifier> {
        let items = nodes.map(item(of:))
        var result: Set<ObjectIdentifier> = []
        for (index, outcome) in outcomes(items, endsBlock: true).enumerated() {
            guard let element = nodes[index] as? Element else { continue }
            switch (items[index], outcome) {
            case (_, .dropped), (_, .secondBreak):
                result.insert(ObjectIdentifier(element))
            case (.anchor, _), (.ignored, _):
                if canBeEmptyLine(element) { result.insert(ObjectIdentifier(element)) }
            default:
                break
            }
        }
        return result
    }

    private static func canBeEmptyLine(_ element: Element) -> Bool {
        let tag = element.tagName().lowercased()
        return isBreak(tag: tag) || paragraphTags.contains(tag)
    }

    private static func item(of node: Node) -> Item {
        if let text = node as? TextNode {
            return VisibleMarkup.hasText(text) ? .content(inLine: true) : .ignored
        }
        guard let element = node as? Element else { return .content(inLine: false) }
        let tag = element.tagName().lowercased()
        guard VisibleMarkup.isBlank(element) else { return .content(inLine: !VisibleMarkup.hasOwnLines(tag: tag)) }
        return blankItem(
            holdsAnchor: holdsAnchor(element), isHidden: VisibleMarkup.isHiddenByAttribute(element),
            isPause: isBreak(tag: tag) || tag == pauseTag, isBreak: isBreak(tag: tag)
        )
    }

    /// Пустая строка — только перенос или пауза без якоря, которые не скрыты.
    /// До стилей скрытость и паузу узнают по разметке, в дереве со стилями — по стилю.
    public static func blankItem(holdsAnchor: Bool, isHidden: Bool, isPause: Bool, isBreak: Bool) -> Item {
        if holdsAnchor { return .anchor }
        if isHidden { return .ignored }
        return isPause ? .emptyLine(isBreak: isBreak) : .ignored
    }

    /// Пустая строка по разметке, без стилей.
    public static func isEmptyLine(_ element: Element) -> Bool {
        if case .emptyLine = item(of: element) { return true }
        return false
    }

    public static func holdsAnchor(_ element: Element) -> Bool {
        !isBreak(tag: element.tagName()) && TocAnchor.isHeld(by: element)
    }

    public static func isBreak(tag: String) -> Bool {
        tag.lowercased() == "br"
    }

    /// Из пустых блоков пустой строкой бывает только абзац `p`; пустой `div` и другие пустые блоки в счёт не идут.
    public static let pauseTag = "p"

    public static let paragraphTags: Set<String> = ["p", "div"]
}
