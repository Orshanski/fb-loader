import Foundation
import SwiftSoup

/// Служебные документы пакета: `container.xml`, `content.opf`, `nav.xhtml` (EPUB 3.3, «Package document»,
/// «Navigation document»).
nonisolated enum EPUBPackage {
    struct TextDocument {
        let path: String
        let isLinear: Bool
    }

    struct NavEntry {
        let label: String
        let depth: Int
        let href: String
    }

    static func container() throws -> Data {
        let rootfile = try EPUBXML.element("rootfile", [
            "full-path": EPUBLayout.entry(EPUBLayout.packageDocument), "media-type": "application/oebps-package+xml",
        ])
        return try EPUBXML.document(try EPUBXML.element(
            "container", ["version": "1.0", "xmlns": "urn:oasis:names:tc:opendocument:xmlns:container"],
            children: [try EPUBXML.element("rootfiles", children: [rootfile])]
        ))
    }

    static func packageDocument(
        info: EPUBBookInfo, cover: EPUBImages.Item?, coverDocument: String?, texts: [TextDocument], images: [EPUBImages.Item]
    ) throws -> Data {
        let package = try EPUBXML.element(
            "package",
            ["xmlns": "http://www.idpf.org/2007/opf", "version": "3.0", "unique-identifier": "bookid", "xml:lang": info.language],
            children: [
                try metadata(info, cover: cover),
                try manifest(coverDocument: coverDocument, texts: texts, images: images, cover: cover),
                try spine(coverDocument: coverDocument, texts: texts),
            ]
        )
        return try EPUBXML.document(package)
    }

    private static func metadata(_ info: EPUBBookInfo, cover: EPUBImages.Item?) throws -> Element {
        var items = [
            try EPUBXML.element("dc:identifier", ["id": "bookid"], text: info.identifier),
            try EPUBXML.element("dc:title", text: info.title),
        ]
        for author in info.authors {
            items.append(try EPUBXML.element("dc:creator", text: author))
        }
        for (offset, translator) in info.translators.enumerated() {
            let id = "translator\(offset + 1)"
            items.append(try EPUBXML.element("dc:contributor", ["id": id], text: translator))
            items.append(try EPUBXML.element(
                "meta", ["refines": "#" + id, "property": "role", "scheme": "marc:relators"], text: "trl"
            ))
        }
        items.append(try EPUBXML.element("dc:language", text: info.language))
        for genre in info.genres {
            items.append(try EPUBXML.element("dc:subject", text: genre))
        }
        if let annotation = info.annotation { items.append(try EPUBXML.element("dc:description", text: annotation)) }
        if let publisher = info.publisher { items.append(try EPUBXML.element("dc:publisher", text: publisher)) }
        // dc:date — дата по ISO 8601 (EPUB 3.3, «The date element»); год издания в другом виде не пишется.
        if let year = info.publishYear, year.wholeMatch(of: /\d{4}(-\d{2}(-\d{2})?)?/) != nil {
            items.append(try EPUBXML.element("dc:date", text: year))
        }
        if let isbn = info.isbn { items.append(try EPUBXML.element("dc:identifier", text: "urn:isbn:" + isbn)) }
        if let written = info.dateWritten {
            items.append(try EPUBXML.element("meta", ["property": "dcterms:created"], text: written))
        }
        if let series = info.series {
            items.append(try EPUBXML.element("meta", ["property": "belongs-to-collection", "id": "series"], text: series.name))
            items.append(try EPUBXML.element("meta", ["refines": "#series", "property": "collection-type"], text: "series"))
            if let number = series.number {
                items.append(try EPUBXML.element("meta", ["refines": "#series", "property": "group-position"], text: String(number)))
            }
        }
        let modified = ISO8601DateFormatter().string(from: Date())
        items.append(try EPUBXML.element("meta", ["property": "dcterms:modified"], text: modified))
        if let cover { items.append(try EPUBXML.element("meta", ["name": "cover", "content": cover.manifestID])) }
        return try EPUBXML.element("metadata", ["xmlns:dc": "http://purl.org/dc/elements/1.1/"], children: items)
    }

    private static func manifest(
        coverDocument: String?, texts: [TextDocument], images: [EPUBImages.Item], cover: EPUBImages.Item?
    ) throws -> Element {
        let xhtml = "application/xhtml+xml"
        var items = [
            try EPUBXML.element("item", ["id": "nav", "href": EPUBLayout.navDocument, "media-type": xhtml, "properties": "nav"]),
            try EPUBXML.element("item", ["id": "style", "href": EPUBLayout.stylesheet, "media-type": "text/css"]),
        ]
        if let coverDocument {
            items.append(try EPUBXML.element("item", ["id": "cover", "href": coverDocument, "media-type": xhtml]))
        }
        for (offset, text) in texts.enumerated() {
            items.append(try EPUBXML.element("item", ["id": "text\(offset + 1)", "href": text.path, "media-type": xhtml]))
        }
        for image in images {
            let item = try EPUBXML.element("item", [
                "id": image.manifestID, "href": image.path, "media-type": image.picture.mediaType,
            ])
            if image.manifestID == cover?.manifestID { try item.attr("properties", "cover-image") }
            items.append(item)
        }
        return try EPUBXML.element("manifest", children: items)
    }

    private static func spine(coverDocument: String?, texts: [TextDocument]) throws -> Element {
        var items: [Element] = []
        if coverDocument != nil { items.append(try EPUBXML.element("itemref", ["idref": "cover"])) }
        for (offset, text) in texts.enumerated() {
            let item = try EPUBXML.element("itemref", ["idref": "text\(offset + 1)"])
            if !text.isLinear { try item.attr("linear", "no") }
            items.append(item)
        }
        return try EPUBXML.element("spine", children: items)
    }

    /// Оглавление со всей вложенностью; `entries` — плоские, глубина-сначала.
    /// Пункт с пустой подписью EPUB не допускает (epubcheck RSC-005): его нет, вложенные встают на его место
    /// (решение 4 спеки). Пустота мерится как в FB2Book.buildToc: подпись из одних невидимых знаков epubcheck пропускает. У FB2Book.buildToc ответ на тот же вопрос другой — пустой верхний пункт уходит вместе с
    /// вложенными: от верхнего уровня там зависит деление на файлы, а здесь — только правило формата.
    static func navDocument(entries: [NavEntry], title: String, language: String) throws -> Data {
        let root = try EPUBXML.element("ol")
        var lists: [Element] = [root]
        var lastItem: Element?
        var dropped: [Int] = []
        for entry in entries {
            while let last = dropped.last, last >= entry.depth { dropped.removeLast() }
            if entry.label.isEmpty {
                dropped.append(entry.depth)
                continue
            }
            let depth = min(entry.depth - dropped.count, lists.count)
            if depth == lists.count, let lastItem {
                let nested = try EPUBXML.element("ol")
                try lastItem.appendChild(nested)
                lists.append(nested)
            }
            lists.removeLast(lists.count - max(1, min(lists.count, depth + 1)))
            let item = try EPUBXML.element("li", children: [try EPUBXML.element("a", ["href": entry.href], text: entry.label)])
            try lists[lists.count - 1].appendChild(item)
            lastItem = item
        }
        let nav = try EPUBXML.element("nav", ["epub:type": "toc", "id": "toc"], children: [root])
        return try EPUBXML.xhtml(body: try EPUBXML.element("body", children: [nav]), title: title, language: language, stylesheet: nil)
    }
}
