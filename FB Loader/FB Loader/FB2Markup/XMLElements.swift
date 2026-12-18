// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/XMLElements.swift; имя тега сравнивает FB2DescriptionParser.nameMatches
// вместо XMLName.local.
import Foundation
import SwiftSoup

// Приставки тегов в файле бывают любые, поэтому элементы ищутся по имени без приставки.
nonisolated public enum XMLElements {

    public static func children(_ element: Element, _ name: String) -> [Element] {
        element.children().array().filter { isNamed($0, name) }
    }

    public static func child(_ element: Element, _ name: String) -> Element? {
        children(element, name).first
    }

    /// Первый элемент с этим именем на любой глубине, считая сам `element`.
    public static func first(_ name: String, in element: Element) -> Element? {
        all(name, in: element).first
    }

    /// Все элементы с этим именем на любой глубине, считая сам `element`, в порядке документа.
    public static func all(_ name: String, in element: Element) -> [Element] {
        ((try? element.getAllElements().array()) ?? []).filter { isNamed($0, name) }
    }

    public static func attribute(_ name: String, of element: Element) -> String? {
        XMLName.value(of: name, in: (element.getAttributes()?.asList() ?? []).map { (key: $0.getKey(), value: $0.getValue()) })
    }

    private static func isNamed(_ element: Element, _ name: String) -> Bool {
        FB2DescriptionParser.nameMatches(Data(element.tagName().utf8), name)
    }
}
