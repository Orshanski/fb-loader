// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/TocAnchor.swift.
import SwiftSoup

/// Метка элемента, на которую ведут ссылки и оглавление, и её цель.
nonisolated public enum TocAnchor {
    /// `isName` — устаревший `name` у `a`: действует, только если `id` с таким текстом в главе нет.
    public struct Mark: Sendable {
        let text: String
        let isName: Bool
    }

    /// Метки элемента: его id, а без id — атрибут, которым формат метит якоря (`anchorAttribute`), и `name` у `a`.
    public static func marks(of element: Element, anchorAttribute: String?) -> [Mark] {
        marks(tag: element.tagName(), attribute: { try? element.attr($0) }, anchorAttribute: anchorAttribute)
    }

    /// `attribute` — значение атрибута элемента по имени; nil или пусто — атрибута нет.
    public static func marks(tag: String, attribute: (String) -> String?, anchorAttribute: String?) -> [Mark] {
        let ownID = attribute("id") ?? ""
        let id = ownID.isEmpty ? anchorAttribute.flatMap(attribute) ?? "" : ownID
        let name = tag.lowercased() == "a" ? attribute("name") ?? "" : ""
        return [Mark(text: id, isName: false), Mark(text: name, isName: true)].filter { !$0.text.isEmpty }
    }

    /// Куда ведёт каждая метка: первое место с таким id, а без него — первое с таким `name`
    /// (html.spec.whatwg.org/multipage/browsing-the-web.html, «find a potential indicated element»).
    public static func targets<Place>(_ found: [(mark: Mark, place: Place)]) -> [String: Place] {
        func first(isName: Bool) -> [String: Place] {
            Dictionary(found.filter { $0.mark.isName == isName }.map { ($0.mark.text, $0.place) }) { first, _ in first }
        }
        return first(isName: false).merging(first(isName: true)) { id, _ in id }
    }

    public static func target(_ anchor: String, in root: Element, anchorAttribute: String?) -> Element? {
        targets(all(in: root, anchorAttribute: anchorAttribute).filter { $0.mark.text == anchor })[anchor]
    }

    /// Есть ли метка у элемента или внутри него: такой элемент не убирается, иначе ссылка книги потеряет цель.
    public static func isHeld(by element: Element) -> Bool {
        !all(in: element, anchorAttribute: nil).isEmpty
    }

    /// Метки внутри `root`, кроме его собственных, в порядке разметки.
    public static func texts(inside root: Element) -> [String] {
        marksInside(root).map(\.mark.text)
    }

    /// Даёт меткам внутри `root`, которые уже заняты, новые имена с концом `suffix`; ответ — прежнее имя и новое.
    public static func rename(inside root: Element, taken: Set<String>, suffix: String) -> [String: String] {
        var renamed: [String: String] = [:]
        for (mark, element) in marksInside(root) where taken.contains(mark.text) {
            let fresh = mark.text + suffix
            renamed[mark.text] = fresh
            _ = try? element.attr(mark.isName ? "name" : "id", fresh)
        }
        return renamed
    }

    private static func marksInside(_ root: Element) -> [(mark: Mark, place: Element)] {
        all(in: root, anchorAttribute: nil).filter { $0.place !== root }
    }

    private static func all(in root: Element, anchorAttribute: String?) -> [(mark: Mark, place: Element)] {
        ((try? root.getAllElements().array()) ?? []).flatMap { element in
            marks(of: element, anchorAttribute: anchorAttribute).map { (mark: $0, place: element) }
        }
    }
}
