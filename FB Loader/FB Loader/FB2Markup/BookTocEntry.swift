// Копия ReaderEngine 1945ca1: Sources/BookParts/BookTocEntry.swift; убраны пункт обложки (cover, isCover, надпись из
// EngineStrings) и файл внутри склеенной секции (part) — у FB2 их нет.

/// Запись плоского оглавления — глубина-сначала, как её ждёт подпись главы.
nonisolated struct BookTocEntry {
    let label: String
    let section: Int
    /// Якорь внутри секции; `nil` — вся секция под этой записью.
    let anchor: String?
    let depth: Int
}

/// Плоское оглавление: вложенные пункты идут следом за своим родителем и глубже него.
nonisolated enum FlatToc {
    /// Пункты под пунктом `index` — идущие следом, пока глубже него.
    static func descendants<Item>(of index: Int, in items: [Item], depth: (Item) -> Int) -> Range<Int> {
        var end = index + 1
        while end < items.count, depth(items[end]) > depth(items[index]) { end += 1 }
        return (index + 1)..<end
    }
}

nonisolated extension BookTocEntry {
    /// Оглавление без пунктов, которые книгу не делят: пункт вступительной секции `frontmatterSection` без пунктов под
    /// ним и единственный корень, под которым лежит всё остальное, — такие корни снимаются подряд. `top` — первый
    /// пункт нового верхнего уровня, если корни снимались.
    static func meaningful(
        _ entries: [BookTocEntry], frontmatterSection: Int?
    ) -> (entries: [BookTocEntry], top: BookTocEntry?) {
        var list = entries
        func hasChildren(_ index: Int) -> Bool { !FlatToc.descendants(of: index, in: list, depth: \.depth).isEmpty }
        if let frontmatterSection {
            for index in list.indices.reversed()
            where list[index].section == frontmatterSection && !hasChildren(index) {
                list.remove(at: index)
            }
        }
        var lifted = false
        while list.filter({ $0.depth == 0 }).count == 1,
              let root = list.firstIndex(where: { $0.depth == 0 }), hasChildren(root) {
            list.remove(at: root)
            list = list.map {
                BookTocEntry(label: $0.label, section: $0.section, anchor: $0.anchor, depth: $0.depth - 1)
            }
            lifted = true
        }
        return (list, lifted ? list.first : nil)
    }
}
