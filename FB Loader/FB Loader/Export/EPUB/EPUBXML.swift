import Foundation
import SwiftSoup

/// Сборка и запись документов пакета через SwiftSoup: экранирование — его.
nonisolated enum EPUBXML {
    static let xhtmlNamespace = "http://www.w3.org/1999/xhtml"
    static let opsNamespace = "http://www.idpf.org/2007/ops"

    static func element(
        _ name: String, _ attributes: KeyValuePairs<String, String> = [:], text: String? = nil, children: [Element] = []
    ) throws -> Element {
        let element = Element(try Tag.valueOf(name), "")
        for (key, value) in attributes {
            try element.attr(key, value)
        }
        if let text { try element.text(text) }
        for child in children {
            try element.appendChild(child)
        }
        return element
    }

    /// Документ XML в UTF-8; `isHTML` — с объявлением вида документа HTML.
    static func document(_ root: Element, isHTML: Bool = false) throws -> Data {
        let document = Document("")
        _ = document.outputSettings().prettyPrint(pretty: false).syntax(syntax: .xml).escapeMode(Entities.EscapeMode.xhtml)
        try document.appendChild(root)
        let head = "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n" + (isHTML ? "<!DOCTYPE html>\n" : "")
        return Data((head + (try root.outerHtml())).utf8)
    }

    /// Документ XHTML: заголовок окна, язык и стиль пакета; `body` встаёт как есть.
    static func xhtml(body: Element, title: String, language: String, stylesheet: String?) throws -> Data {
        var head = [
            try element("meta", ["charset": "utf-8"]),
            try element("title", text: title),
        ]
        if let stylesheet {
            head.append(try element("link", ["rel": "stylesheet", "type": "text/css", "href": stylesheet]))
        }
        let html = try element(
            "html",
            ["xmlns": xhtmlNamespace, "xmlns:epub": opsNamespace, "xml:lang": language, "lang": language],
            children: [try element("head", children: head), body]
        )
        return try document(html, isHTML: true)
    }
}
