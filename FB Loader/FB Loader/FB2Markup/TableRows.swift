// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/TableRows.swift.

/// Ряды и ячейки таблицы — одна раскладка для разметки книги и для дерева со стилями: ряды и их группы, сквозь
/// обёртки, без вложенных таблиц и подписи. Подряд идущие ряды без группы — одна общая группа. Ячейки и прочее
/// содержимое без своего ряда — безымянный ряд, содержимое ряда, которое не ячейка, — безымянная ячейка
/// (CSS 2.1, 17.2.1). html.spec.whatwg.org/multipage/tables.html — «Forming a table».
nonisolated public enum TableRows {
    public struct Row<Node> {
        /// nil — безымянный ряд.
        public let row: Node?
        public let cells: [Cell<Node>]
        public let group: Node?
        public let groupPart: TablePart?
        public let groupID: Int
        /// Ряд в шапке и в подвале таблицы.
        public var inHeader: Bool { groupPart == .headerGroup }
        public var inFooter: Bool { groupPart == .footerGroup }
    }

    public enum Cell<Node> {
        case cell(Node)
        /// Безымянная ячейка: подряд идущие узлы ряда, которые не ячейки.
        case anonymous([Node])
    }

    /// Ряды таблицы, чьи дети — `nodes`. `part` — какая это часть таблицы (nil — не часть), `children` — дети узла,
    /// `hasContent` — есть ли в узле что показать (пробелы между частями таблицы — нет).
    public static func rows<Node>(
        in nodes: [Node], part: (Node) -> TablePart?, children: (Node) -> [Node], hasContent: (Node) -> Bool
    ) -> [Row<Node>] {
        var rows: [Row<Node>] = []
        var lastGroupID = -1
        var looseRowsOpen = false
        var anonymous: [Node] = []
        func cells(of content: [Node]) -> [Cell<Node>] {
            var cells: [Cell<Node>] = []
            var loose: [Node] = []
            func closeLoose() {
                if loose.contains(where: hasContent) { cells.append(.anonymous(loose)) }
                loose = []
            }
            for node in content {
                guard part(node) == .cell else { loose.append(node); continue }
                closeLoose()
                cells.append(.cell(node))
            }
            closeLoose()
            return cells
        }
        func add(row: Node?, content: [Node], group: (node: Node, part: TablePart, id: Int)?) {
            if let group {
                rows.append(Row(row: row, cells: cells(of: content), group: group.node, groupPart: group.part, groupID: group.id))
            } else {
                if !looseRowsOpen { lastGroupID += 1; looseRowsOpen = true }
                rows.append(Row(row: row, cells: cells(of: content), group: nil, groupPart: nil, groupID: lastGroupID))
            }
        }
        func holdsRows(_ node: Node) -> Bool {
            children(node).contains { child in
                switch part(child) {
                case .row?, .cell?, .headerGroup?, .bodyGroup?, .footerGroup?: true
                case .table?, .caption?: false
                case nil: holdsRows(child)
                }
            }
        }
        func walk(_ nodes: [Node], group: (node: Node, part: TablePart, id: Int)?) {
            func closeAnonymous() {
                guard !anonymous.isEmpty else { return }
                add(row: nil, content: anonymous, group: group)
                anonymous = []
            }
            for node in nodes {
                switch part(node) {
                case .row?:
                    closeAnonymous()
                    add(row: node, content: children(node), group: group)
                case .cell?:
                    anonymous.append(node)
                case .table?, .caption?:
                    closeAnonymous()
                case let rowGroup?:
                    closeAnonymous()
                    lastGroupID += 1
                    looseRowsOpen = false
                    walk(children(node), group: (node, rowGroup, lastGroupID))
                case nil:
                    if !anonymous.isEmpty {
                        anonymous.append(node)
                    } else if holdsRows(node) {
                        walk(children(node), group: group)
                    } else if hasContent(node) {
                        anonymous.append(node)
                    }
                }
            }
            closeAnonymous()
        }
        walk(nodes, group: nil)
        return rows
    }

    /// Ряд шапки: в шапке или из одних заголовочных ячеек (`th`). `tag` — тег узла.
    public static func isHead<Node>(_ row: Row<Node>, tag: (Node) -> String) -> Bool {
        row.inHeader || (!row.cells.isEmpty && row.cells.allSatisfy { cell in
            if case .cell(let node) = cell { return TableMarkup.isHeaderCell(tag: tag(node)) }
            return false
        })
    }
}
