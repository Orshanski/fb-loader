// Копия ReaderEngine 1945ca1: Sources/FB2/FB2PageStarts.swift.
import Foundation

/// Где начинается новая страница и какие заголовки стоят стопкой.
nonisolated enum FB2PageStarts {
    private static let levelsAllOnNewPage = 3

    static func sections(of node: FB2OutlineNode) -> [FB2OutlineNode] {
        node.nodes.filter { $0.isSection && !$0.isBlank }
    }

    static func title(of node: FB2OutlineNode) -> FB2OutlineNode? {
        node.nodes.first { $0.isTitle }
    }

    /// Обёртка — единственный раздел первого уровня книги: в счёт уровней и в оглавление не идёт,
    /// части — её дети.
    static func wrapper(of body: FB2OutlineNode) -> FB2OutlineNode? {
        let top = sections(of: body)
        return top.count == 1 && !sections(of: top[0]).isEmpty ? top[0] : nil
    }

    /// Раздел без своего текста, с которым следующий раздел встаёт стопкой.
    static func leadsStack(_ section: FB2OutlineNode) -> Bool {
        guard let parent = section.parent else { return false }
        let list = sections(of: parent)
        guard let index = list.firstIndex(where: { $0 === section }), index + 1 < list.count else { return false }
        return stacks(in: parent, except: nil).contains(ObjectIdentifier(list[index + 1]))
    }

    /// `pageStart` — раздел, который начинает страницу и вне стопки: перед ним кончается вступительная секция.
    static func mark(body: FB2OutlineNode, pageStart: FB2OutlineNode?) -> Set<ObjectIdentifier> {
        var starts: Set<ObjectIdentifier> = []
        if let pageStart { starts.insert(ObjectIdentifier(pageStart)) }

        func stackedSections(in parent: FB2OutlineNode) -> Set<ObjectIdentifier> {
            stacks(in: parent, except: pageStart)
        }

        func walk(_ section: FB2OutlineNode, level: Int, lastPageLevel: Int, stacked: Bool) {
            if !stacked, level <= lastPageLevel { starts.insert(ObjectIdentifier(section)) }
            let stackedChildren = stackedSections(in: section)
            for child in sections(of: section) {
                walk(
                    child, level: level + 1, lastPageLevel: lastPageLevel,
                    stacked: stackedChildren.contains(ObjectIdentifier(child))
                )
            }
        }

        let partsParent = wrapper(of: body) ?? body
        let stackedParts = stackedSections(in: partsParent)
        for part in sections(of: partsParent) {
            let depth = height(of: part)
            let lastPageLevel = depth > levelsAllOnNewPage ? depth - 1 : depth
            walk(part, level: 1, lastPageLevel: lastPageLevel, stacked: stackedParts.contains(ObjectIdentifier(part)))
        }
        return starts
    }

    private static func height(of section: FB2OutlineNode) -> Int {
        1 + (sections(of: section).map(height(of:)).max() ?? 0)
    }

    /// Разделы, которые страницу не начинают. Стопкой с заголовком перед ними едут первый раздел —
    /// с заголовком родителя — и раздел за разделом без своего текста. Раздел из одного заголовка
    /// в конце родителя идёт сплошным текстом: стопку ему не с чем составить, а один заголовок
    /// на странице не стоит.
    private static func stacks(in parent: FB2OutlineNode, except pageStart: FB2OutlineNode?) -> Set<ObjectIdentifier> {
        var stacked: Set<ObjectIdentifier> = []
        // Что стоит над очередным разделом: начало родителя или раздел из одного заголовка (он — заголовок
        // стопки) и блоки после него.
        var above: [SectionStack.Block] = []
        var canStack = parent.isSection
        var trailingTitle: FB2OutlineNode?
        for element in parent.nodes where !element.isBlank {
            trailingTitle = nil
            if element.isSection {
                if canStack, SectionStack.isTitleOnly(above), element !== pageStart {
                    stacked.insert(ObjectIdentifier(element))
                }
                let titleOnly = isTitleOnly(element)
                above = titleOnly ? [.heading] : []
                canStack = titleOnly
                if titleOnly, !element.containsPicture { trailingTitle = element }
            } else {
                above.append(block(element))
            }
        }
        if let trailingTitle, trailingTitle !== pageStart { stacked.insert(ObjectIdentifier(trailingTitle)) }
        return stacked
    }

    private static func block(_ node: FB2OutlineNode) -> SectionStack.Block {
        SectionStack.block(
            isBlank: node.isBlank, isHeading: isHeading(node),
            isEpigraph: EpigraphMarkup.isEpigraph(hasClass: node.hasClass, epubType: ""),
            isAnnotation: QuoteMarkup.isAnnotation(hasClass: node.hasClass),
            isPictureOnly: VisibleMarkup.isPictureOnly(containsPicture: node.containsPicture, hasText: node.hasText)
        )
    }

    static func isHeading(_ node: FB2OutlineNode) -> Bool {
        HeadingMarkup.isHeading(tag: node.tag, childTags: node.nodes.map(\.tag))
    }

    private static func isTitleOnly(_ section: FB2OutlineNode) -> Bool {
        SectionStack.isTitleOnly(section.nodes.map(block))
    }
}
