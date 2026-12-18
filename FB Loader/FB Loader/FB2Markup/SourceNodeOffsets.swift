// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/SourceNodeOffsets.swift; убраны места узлов в дереве HTML (html) —
// их зовёт только разбор EPUB.
import SwiftSoup

/// SwiftSoup места узлов наружу не отдаёт, поэтому текст проходится ещё раз своим проходом (SourceText).
nonisolated public enum SourceNodeOffsets {

    /// Дерево разбора XML: текстовые отрезки (текст и CDATA подряд — один узел) идут один к одному с текстовыми
    /// узлами дерева в прямом порядке, открывающие теги — с элементами.
    public static func xml(tree: Node, text: SourceText) -> [ObjectIdentifier: Int] {
        let (runs, opens) = runsAndTags(of: text)
        var map: [ObjectIdentifier: Int] = [:]
        var run = 0
        var open = 0
        visit(tree) { node in
            if node is TextNode, run < runs.count {
                map[ObjectIdentifier(node)] = runs[run].start
                run += 1
            } else if node is Element, open < opens.count {
                map[ObjectIdentifier(node)] = opens[open].start
                open += 1
            }
        }
        return map
    }

    private static func runsAndTags(of text: SourceText) -> (runs: [(start: Int, end: Int)], opens: [(start: Int, name: String)]) {
        var runs: [(start: Int, end: Int)] = []
        var opens: [(start: Int, name: String)] = []
        var afterText = false
        text.scan { event in
            switch event {
            case .text(let start, let end), .cdata(let start, let end):
                if afterText {
                    runs[runs.count - 1].end = end
                } else if end > start {
                    runs.append((start, end))
                }
                afterText = afterText || end > start
            case .open(let start, let nameStart, let nameEnd, _, _):
                opens.append((start, text.string(nameStart, nameEnd).lowercased()))
                afterText = false
            case .close, .other:
                afterText = false
            case .swallowed:
                break
            }
        }
        return (runs, opens)
    }

    private static func visit(_ root: Node, _ body: (Node) -> Void) {
        var stack: [Node] = root.getChildNodes().reversed()
        while let node = stack.popLast() {
            body(node)
            stack.append(contentsOf: node.getChildNodes().reversed())
        }
    }
}
