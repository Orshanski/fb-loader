// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Rules.swift; убраны правила аннотации (annotation) — аннотацию даёт
// FB2DescriptionParser — и проверка понятых атрибутов (understands, understandsBody) для списка непонятой разметки.
import Foundation

nonisolated enum FB2Rule: Sendable {
    case image
    case anchor
    case stanza
    case element(FB2ElementRule)
}

/// Во что превращается тег: имя, правила для детей, переносимые атрибуты.
/// Имя исходного тега попадает в класс всегда — на нём держится вся вёрстка.
nonisolated struct FB2ElementRule: Sendable {
    let tag: String
    var children: FB2ChildRules = .dropped
    var attributes: [String] = []
    /// Смысл, который у FB2 держится на месте тега, — атрибутом общей разметки (`epub:type`, `role`).
    var meaning: [String: String] = [:]
}

nonisolated enum FB2ChildRules: Sendable {
    /// Правил нет: из детей остаётся только текст.
    case dropped
    case same
    case table(FB2RuleTable)
}

/// Таблица соответствия «тег FB2 — правило». Замыкание, а не словарь: правила секции ссылаются
/// сами на себя, а уровень вложенности задаёт кегль заголовка.
nonisolated struct FB2RuleTable: Sendable {
    static let empty = FB2RuleTable { _ in nil }

    private let lookup: @Sendable (String) -> FB2Rule?

    init(_ lookup: @escaping @Sendable (String) -> FB2Rule?) {
        self.lookup = lookup
    }

    func rule(for tag: String) -> FB2Rule? { lookup(tag) }
}

nonisolated enum FB2Rules {

    /// Оформление внутри строки.
    static let style = FB2RuleTable { tag in
        switch tag {
        case "strong": return .element(.init(tag: "strong", children: .same))
        case "emphasis": return .element(.init(tag: "em", children: .same))
        case "style": return .element(.init(tag: "span", children: .same))
        case "a": return .anchor
        case "strikethrough": return .element(.init(tag: "s", children: .same))
        case "sub": return .element(.init(tag: "sub", children: .same))
        case "sup": return .element(.init(tag: "sup", children: .same))
        case "code": return .element(.init(tag: "code", children: .same))
        case "image": return .image
        default: return nil
        }
    }

    static let table = FB2RuleTable { tag in
        guard tag == "tr" else { return nil }
        return .element(.init(tag: "tr", children: .table(cells), attributes: ["align"]))
    }

    private static let cells = FB2RuleTable { tag in
        let carried = ["colspan", "rowspan", "align", "valign"]
        switch tag {
        case "th": return .element(.init(tag: "th", children: .table(style), attributes: carried))
        case "td": return .element(.init(tag: "td", children: .table(style), attributes: carried))
        default: return nil
        }
    }

    /// Правила стихов в разделе уровня `sectionLevel`: их название — заголовок уровнем ниже.
    private static func poem(sectionLevel: Int) -> FB2RuleTable {
        FB2RuleTable { tag in
            switch tag {
            case "title": return title(level: sectionLevel + 1)
            case "epigraph":
                return .element(.init(tag: "blockquote", children: .table(section(level: 1))))
            case "subtitle": return .element(subtitle)
            case "text-author": return .element(textAuthor)
            case "date": return .element(.init(tag: "p", children: .table(style)))
            case "stanza": return .stanza
            default: return nil
            }
        }
    }

    private static let deepestLevel = 4

    /// Уровень вложенности задаёт кегль заголовка; глубже четвёртого заголовок не мельчает.
    private static func title(level: Int, meaning: [String: String] = [:]) -> FB2Rule {
        .element(.init(tag: "h\(min(level, deepestLevel))", children: .table(titleLines), meaning: meaning))
    }

    static let subtitle = FB2ElementRule(tag: "p", children: .table(style))
    private static let textAuthor = FB2ElementRule(tag: "p", children: .table(style))

    static func section(level: Int) -> FB2RuleTable {
        FB2RuleTable { tag in
            switch tag {
            case "title": return title(level: level)
            case "epigraph": return .element(.init(tag: "blockquote", children: .same))
            case "image": return .image
            case "annotation": return .element(.init(tag: "aside", children: .same))
            case "p": return .element(.init(tag: "p", children: .table(style)))
            case "poem": return .element(.init(tag: "blockquote", children: .table(poem(sectionLevel: level))))
            case "subtitle": return .element(subtitle)
            case "cite": return .element(.init(tag: "blockquote", children: .same))
            case "empty-line": return .element(.init(tag: "br"))
            case "table": return .element(.init(tag: "table", children: .table(table), meaning: ["role": "table"]))
            case "text-author": return .element(textAuthor)
            case "section":
                return .element(.init(tag: "section", children: .table(section(level: level + 1))))
            default: return nil
            }
        }
    }

    /// Строки заголовка: заголовок целиком — один элемент заголовка, его абзацы — внутри.
    private static let titleLines = FB2RuleTable { tag in
        switch tag {
        case "p": return .element(.init(tag: "p", children: .table(style)))
        case "empty-line": return .element(.init(tag: "br"))
        default: return nil
        }
    }

    /// Правила прямых детей тела книги. Заголовок и эпиграф тела — титул и эпиграф книги; у тела примечаний
    /// это заголовок и эпиграф примечаний.
    static let body = bodyChildren(isBook: true)
    static let notesBody = bodyChildren(isBook: false)

    private static func bodyChildren(isBook: Bool) -> FB2RuleTable {
        FB2RuleTable { tag in
            switch tag {
            case "image": return .image
            case "title": return title(level: 1, meaning: isBook ? ["epub:type": "fulltitle"] : [:])
            case "epigraph":
                return .element(.init(
                    tag: "section", children: .table(section(level: 1)), meaning: isBook ? ["epub:type": "frontmatter"] : [:]
                ))
            case "section":
                return .element(.init(tag: "section", children: .table(section(level: 1))))
            default: return nil
            }
        }
    }

    /// Само тело книги.
    static let bodyRoot = FB2RuleTable { tag in
        guard tag == "body" else { return nil }
        return .element(.init(tag: "body", children: .table(body)))
    }

    static let notesBodyRoot = FB2RuleTable { tag in
        guard tag == "body" else { return nil }
        return .element(.init(tag: "body", children: .table(notesBody)))
    }

    /// Класс, а не тег: заголовок и эпиграф тела перевод тоже делает тегом section.
    static func isSection(tag: String, hasClass: (String) -> Bool) -> Bool {
        tag == "section" && hasClass("section")
    }

    static let anchorShape = FB2ElementShape(tag: "a", classes: ["a"], children: .rules(style))
    static let imageTag = "img"

    static let stanzaTitle = FB2RuleTable { tag in
        switch tag {
        case "p": return .element(.init(tag: "span", children: .table(style)))
        case "empty-line": return .element(.init(tag: "br"))
        default: return nil
        }
    }
}

nonisolated enum FB2Children: Sendable {
    case rules(FB2RuleTable)
    case stanza
    case verse
}

nonisolated enum FB2Step: Sendable {
    case dropped
    case image
    case anchor
    case element(FB2ElementShape)
    case inline(tag: String?)

    static func of(_ tag: String, in children: FB2Children) -> FB2Step {
        switch children {
        case .rules(let table):
            switch table.rule(for: tag) {
            case nil: return .dropped
            case .image?: return .image
            case .anchor?: return .anchor
            case .stanza?: return .element(FB2ElementShape(tag: "p", classes: ["stanza"], children: .stanza))
            case .element(let rule)?: return .element(FB2ElementShape(rule, of: tag, in: table))
            }
        case .stanza:
            switch tag {
            case "title":
                return .element(FB2ElementShape(tag: "header", classes: ["title", "stanza-title"], children: .rules(FB2Rules.stanzaTitle)))
            case "subtitle":
                return .element(FB2ElementShape(FB2Rules.subtitle, of: tag, in: .empty))
            case "v":
                return .element(FB2ElementShape(tag: "span", classes: ["v"], children: .verse))
            default:
                return .dropped
            }
        case .verse:
            switch tag {
            case "a": return .anchor
            case "emphasis": return .inline(tag: "em")
            case "strong": return .inline(tag: "strong")
            default: return .inline(tag: nil)
            }
        }
    }
}

nonisolated struct FB2ElementShape: Sendable {
    let tag: String
    let classes: [String]
    var attributes: [String] = []
    var meaning: [String: String] = [:]
    let children: FB2Children
}

nonisolated extension FB2ElementShape {
    /// `table` — таблица, в которой стоит правило тега `fb2Tag`.
    init(_ rule: FB2ElementRule, of fb2Tag: String, in table: FB2RuleTable) {
        let children: FB2RuleTable = switch rule.children {
        case .dropped: .empty
        case .same: table
        case .table(let next): next
        }
        self.init(
            tag: rule.tag, classes: [fb2Tag], attributes: rule.attributes, meaning: rule.meaning, children: .rules(children)
        )
    }
}

nonisolated extension FB2Children {
    var keepsText: Bool {
        if case .stanza = self { return false }
        return true
    }

    var keepsComments: Bool {
        if case .rules = self { return true }
        return false
    }
}
