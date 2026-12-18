// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Text.swift.
import Foundation
import SwiftSoup

nonisolated enum FB2Text {

    /// Весь текст узла с потомками. Пробелы не трогаются, комментарии не считаются.
    static func textContent(of node: Node) -> String {
        if let text = node as? TextNode { return text.getWholeText() }
        var result = ""
        var stack: [Node] = Array(node.getChildNodes().reversed())
        while let current = stack.popLast() {
            if let text = current as? TextNode {
                result += text.getWholeText()
            } else if current is Comment {
                continue
            } else {
                stack.append(contentsOf: current.getChildNodes().reversed())
            }
        }
        return result
    }
}
