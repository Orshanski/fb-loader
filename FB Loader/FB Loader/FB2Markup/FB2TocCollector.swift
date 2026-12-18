// Копия ReaderEngine 1945ca1: Sources/FB2/FB2TocCollector.swift.
import Foundation

nonisolated struct FB2TocTitle {
    let label: String
    /// Сквозной номер-якорь заголовка — единственная связь оглавления с текстом: после нарезки
    /// заголовок может уехать в другую секцию, а якорь остаётся при нём.
    let anchor: Int
    let subitems: [FB2TocTitle]
}

nonisolated struct FB2TocTopLevel {
    let label: String
    let titles: [FB2TocTitle]
    /// Якорь собственного заголовка; nil — своего заголовка у элемента нет.
    let anchor: Int?
}

nonisolated enum FB2TocCollector {
    /// Признак якоря оглавления: ставим его мы, и по нему оглавление находит свою секцию.
    /// С опознавателями из файла путать нельзя — те ведут себя противоположно.
    static let anchorAttribute = "data-foliate-id"

    static func collect(
        body: FB2OutlineNode, auxiliaryIDs: Set<String>
    ) -> (toc: [FB2TocTopLevel], anchors: [Int: Int]) {
        var counter = 0
        var anchors: [Int: Int] = [:]
        let wrapper = FB2PageStarts.wrapper(of: body)

        func label(_ node: FB2OutlineNode?) -> String {
            guard let node else { return "" }
            if labelIsTitle(node) { return node.cleanTitle(auxiliaryIDs: auxiliaryIDs) }
            return VisibleMarkup.collapsingSpaces(node.text ?? "")
        }

        func entry(_ title: FB2OutlineNode, subitems: () -> [FB2TocTitle]) -> FB2TocTitle {
            let anchor = counter
            counter += 1
            anchors[title.start] = anchor
            return FB2TocTitle(label: label(title), anchor: anchor, subitems: subitems())
        }

        func poems(in node: FB2OutlineNode) -> [FB2TocTitle] {
            if PoemMarkup.isPoem(hasClass: node.hasClass, epubType: "") {
                return node.nodes.first(where: \.isTitle).map { [entry($0) { [] }] } ?? []
            }
            if node.isSection || EpigraphMarkup.isEpigraph(hasClass: node.hasClass, epubType: "")
                || QuoteMarkup.isCite(hasClass: node.hasClass) || QuoteMarkup.isAnnotation(hasClass: node.hasClass) {
                return []
            }
            return node.nodes.flatMap(poems(in:))
        }

        func collectTitles(in parent: FB2OutlineNode) -> [FB2TocTitle] {
            var result: [FB2TocTitle] = []
            for node in parent.nodes where !node.isBlank {
                guard node.isSection else {
                    result += poems(in: node)
                    continue
                }
                if let title = FB2PageStarts.title(of: node) {
                    result.append(entry(title) { collectTitles(in: node) })
                } else {
                    result += collectTitles(in: node)
                }
            }
            return result
        }

        var result: [FB2TocTopLevel] = []
        for item in body.nodes {
            if item === wrapper || (item.isSection && FB2PageStarts.title(of: item) == nil) {
                result += collectTitles(in: item).map {
                    FB2TocTopLevel(label: $0.label, titles: $0.subitems, anchor: $0.anchor)
                }
                continue
            }
            var anchor: Int?
            if let title = FB2PageStarts.title(of: item) {
                anchor = counter
                anchors[title.start] = counter
                counter += 1
            }
            result.append(FB2TocTopLevel(
                label: label(item.labelSource ?? (item.isTitle ? item : nil)),
                titles: collectTitles(in: item),
                anchor: anchor
            ))
        }
        return (result, anchors)
    }

    static func isLabelSource(_ node: FB2OutlineNode) -> Bool {
        labelIsTitle(node) || node.tag == "p"
    }

    static func labelIsTitle(_ node: FB2OutlineNode) -> Bool {
        node.isTitle || HeadingMarkup.isSubtitle(hasClass: node.hasClass, epubType: "")
    }
}
