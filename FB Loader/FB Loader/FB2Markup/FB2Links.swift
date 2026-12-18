// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Links.swift; убран isHref — его звала только проверка понятых атрибутов.
import Foundation
import SwiftSoup

// Свои правила адреса ссылки и опознавателя из него, как в движке; у FB Loader свои (FB2DescriptionParser) —
// расхождение осознанное, решение 1а спеки.
nonisolated enum FB2Links {
    /// Ссылка FB2 лежит в пространстве имён xlink, а приставку файлы пишут по-разному — берём
    /// любой атрибут, чьё местное имя `href`.
    static func href<Attributes: Sequence>(in attributes: Attributes) -> String? where Attributes.Element == (key: String, value: String) {
        XMLName.value(of: "href", in: attributes)
    }

    static func href(in element: Element) -> String? {
        XMLElements.attribute("href", of: element)
    }

    static func isNote(type: String?) -> Bool {
        type == "note"
    }

    static func targetID(href: String) -> String {
        let parts = href.split(separator: "#", omittingEmptySubsequences: false)
        return String(parts.count >= 2 ? parts[1] : parts[0])
    }

    static func isNoteLink(type: String?, href: String?, auxiliaryIDs: Set<String>) -> Bool {
        isNote(type: type) || href.flatMap { auxiliaryID(href: $0, among: auxiliaryIDs) } != nil
    }

    /// Опознаватель в служебном теле, на который ведёт ссылка; nil — она ведёт не туда.
    static func auxiliaryID(href: String, among auxiliaryIDs: Set<String>) -> String? {
        let id = targetID(href: href)
        return auxiliaryIDs.contains(id) ? id : nil
    }

    /// Ссылка в служебное тело пишется в разметку как «#id»: адрес со схемой, например «http://…#id», открылся бы в
    /// браузере или не считался бы ссылкой.
    static func address(href: String, auxiliaryIDs: Set<String>) -> String {
        auxiliaryID(href: href, among: auxiliaryIDs).map { "#" + $0 } ?? href
    }
}
