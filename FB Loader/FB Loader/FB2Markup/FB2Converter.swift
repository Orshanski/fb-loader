// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Converter.swift; убраны места чтения (origins, remembering, firstText),
// список вложений заменён вопросом «есть ли вложение» (hasAttachment).
import Foundation
import SwiftSoup

nonisolated final class FB2Converter {
    private let hasAttachment: (String) -> Bool

    /// Опознаватели из служебных тел — примечаний и комментариев. Ссылка на такой опознаватель
    /// опознаётся движком как сноска-всплывашка, даже без пометки примечания.
    private let auxiliaryIDs: Set<String>

    private let sourceOffsets: [ObjectIdentifier: Int]
    private(set) var elementStarts: [ObjectIdentifier: Int] = [:]

    init(hasAttachment: @escaping (String) -> Bool, auxiliaryIDs: Set<String>, sourceOffsets: [ObjectIdentifier: Int]) {
        self.hasAttachment = hasAttachment
        self.auxiliaryIDs = auxiliaryIDs
        self.sourceOffsets = sourceOffsets
    }

    func convert(_ node: Node, in children: FB2Children) throws -> Node? {
        if let text = node as? TextNode {
            guard children.keepsText else { return nil }
            return TextNode(text.getWholeText().utf8Array, nil)
        }
        if let comment = node as? Comment {
            guard children.keepsComments else { return nil }
            return Comment(comment.getData().utf8Array, [])
        }
        guard let element = node as? Element else { return nil }
        switch FB2Step.of(element.tagName(), in: children) {
        case .dropped: return nil
        case .image: return try image(element)
        case .anchor: return try anchor(element)
        case .element(let shape): return try build(element, shape: shape)
        case .inline(let tag): return try inline(tag, from: element)
        }
    }

    func convert(_ node: Node, rules: FB2RuleTable) throws -> Node? {
        try convert(node, in: .rules(rules))
    }

    // MARK: - Общий случай

    private func build(_ source: Element, shape: FB2ElementShape) throws -> Element {
        let element = Element(try Tag.valueOf(shape.tag), [])
        try copyID(from: source, to: element)
        if source.hasAttr("xml:lang") { try element.attr("xml:lang", try source.attr("xml:lang")) }
        for name in shape.classes {
            try element.addClass(name)
        }
        for (name, value) in shape.meaning {
            try element.attr(name, value)
        }
        for name in shape.attributes {
            let value = try source.attr(name)
            if !value.isEmpty { try element.attr(name, value) }
        }
        for child in source.getChildNodes() {
            if let converted = try convert(child, in: shape.children) {
                try element.appendChild(converted)
            }
        }
        if let start = sourceOffsets[ObjectIdentifier(source)] { elementStarts[ObjectIdentifier(element)] = start }
        return element
    }

    private func copyID(from source: Element, to element: Element) throws {
        let id = source.id()
        if !id.isEmpty { try element.attr("id", id) }
    }

    // MARK: - Картинки

    private func image(_ source: Element) throws -> Element {
        let element = Element(try Tag.valueOf(FB2Rules.imageTag), [])
        try element.attr("src", address(ofImage: source))
        try copyID(from: source, to: element)
        return element
    }

    func address(ofImage source: Element) -> String {
        FB2ImageAddress.address(href: FB2Links.href(in: source), hasAttachment: hasAttachment)
    }

    // MARK: - Ссылки

    private func anchor(_ source: Element) throws -> Node {
        let element = try build(source, shape: FB2Rules.anchorShape)
        let href = FB2Links.href(in: source)
        if let href { try element.attr("href", FB2Links.address(href: href, auxiliaryIDs: auxiliaryIDs)) }
        let type = try? source.attr("type")

        // Правило идёт по пометке в файле, а не по тому, куда ссылка ведёт.
        if FB2Links.isNote(type: type) {
            try markAsNoteReference(element)
            let number = FootnoteReference.number(FB2Text.textContent(of: element))
            _ = element.empty()
            try element.appendChild(TextNode(number.text.utf8Array, nil))
            let superscript = Element(try Tag.valueOf("sup"), [])
            try superscript.appendChild(element)
            return superscript
        }
        // Ссылка без пометки, но ведущая в служебное тело: всплывашкой она будет, а в строке
        // остаётся как есть — со скобками и без подъёма.
        if FB2Links.isNoteLink(type: type, href: href, auxiliaryIDs: auxiliaryIDs) {
            try markAsNoteReference(element)
        }
        return element
    }

    /// Признак сноски. Пишем то имя, которое в нём и имелось в виду: его ждут и таблица стилей
    /// читалки, и разбор выборок в движке. Пространство имён префикса объявляется тут же: без него
    /// селектор `[epub|type]` атрибут не узнаёт.
    private func markAsNoteReference(_ element: Element) throws {
        try element.attr("xmlns:epub", "http://www.idpf.org/2007/ops")
        try element.attr("epub:type", "noteref")
    }

    // MARK: - Текст одним узлом

    private func inline(_ tag: String?, from source: Element) throws -> Node {
        let text = TextNode(FB2Text.textContent(of: source).utf8Array, nil)
        let language = source.hasAttr("xml:lang") ? try source.attr("xml:lang") : nil
        guard let tag = tag ?? language.map({ _ in "span" }) else { return text }
        let element = Element(try Tag.valueOf(tag), [])
        if let language { try element.attr("xml:lang", language) }
        try element.appendChild(text)
        return element
    }
}
