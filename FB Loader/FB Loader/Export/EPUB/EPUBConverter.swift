import Foundation

/// FB2 → EPUB 3: текст и его оформление — копия разбора движка (`FB2Markup/`), сведения — каталог и описание FB2.
nonisolated struct EPUBConverter: ExportConverter {
    let library: Library

    @concurrent func convert(_ fb2: Data, book: Book) async throws -> Data {
        let description = try FB2DescriptionParser.parse(data: fb2)
        let info = EPUBBookInfo(book: book, library: library, description: description, fb2: fb2)
        let parsed = try FB2Book.make(from: fb2)
        try Task.checkCancellation()
        let toc = BookTocEntry.meaningful(parsed.toc, frontmatterSection: parsed.frontmatterSection)

        let images = EPUBImages()
        let cover = description.coverImageData.flatMap(images.add)
        let plan = Self.documents(of: parsed, toc: toc.entries)
        let text = EPUBText(
            book: parsed, images: images, headingShift: HeadingShift.of(parsed, top: toc.top),
            documentOfSection: plan.documentOfSection
        )
        let stylesheet = EPUBLayout.fromText(EPUBLayout.stylesheet)
        var texts: [(EPUBPackage.TextDocument, Data)] = []
        for document in plan.documents {
            let body = try text.body(ofSections: document.sections, path: document.path)
            let xhtml = try EPUBXML.xhtml(body: body, title: info.title, language: info.language, stylesheet: stylesheet)
            texts.append((EPUBPackage.TextDocument(path: document.path, isLinear: document.isLinear), xhtml))
        }

        var coverDocument: (path: String, data: Data)?
        if let cover {
            let image = try EPUBXML.element("img", ["src": EPUBLayout.fromText(cover.path), "alt": info.title])
            let body = try EPUBXML.element("body", children: [try EPUBXML.element("div", children: [image])])
            coverDocument = (
                EPUBLayout.coverDocument,
                try EPUBXML.xhtml(body: body, title: info.title, language: info.language, stylesheet: stylesheet)
            )
        }

        var nav = toc.entries.map { entry in
            EPUBPackage.NavEntry(
                label: entry.label, depth: entry.depth,
                href: entry.anchor.flatMap { text.tocTargets[$0] } ?? plan.documentOfSection[entry.section] ?? plan.documents[0].path
            )
        }
        if nav.isEmpty { nav = [EPUBPackage.NavEntry(label: info.title, depth: 0, href: plan.documents[0].path)] }

        try Task.checkCancellation()
        var zip = ZipWriter()
        try zip.add(EPUBLayout.mimetypeEntry, Data("application/epub+zip".utf8), compress: false)
        try zip.add(EPUBLayout.containerEntry, try EPUBPackage.container(), compress: true)
        try zip.add(EPUBLayout.entry(EPUBLayout.packageDocument), try EPUBPackage.packageDocument(
            info: info, cover: cover, coverDocument: coverDocument?.path, texts: texts.map(\.0), images: images.items
        ), compress: true)
        try zip.add(EPUBLayout.entry(EPUBLayout.navDocument), try EPUBPackage.navDocument(
            entries: nav, title: info.title, language: info.language
        ), compress: true)
        try zip.add(EPUBLayout.entry(EPUBLayout.stylesheet), Data(EPUBStyle.css.utf8), compress: true)
        if let coverDocument { try zip.add(EPUBLayout.entry(coverDocument.path), coverDocument.data, compress: true) }
        for (document, data) in texts {
            try zip.add(EPUBLayout.entry(document.path), data, compress: true)
        }
        for image in images.items {
            try zip.add(EPUBLayout.entry(image.path), image.picture.data, compress: true)
        }
        return try zip.finished()
    }

    private struct Document {
        let path: String
        let sections: [Int]
        let isLinear: Bool
    }

    /// Документ на верхний пункт оглавления (решение 8 спеки): внутри — секции движка подряд; сноски — один документ
    /// вне чтения.
    private static func documents(of book: FB2Book, toc: [BookTocEntry]) -> (documents: [Document], documentOfSection: [Int: String]) {
        let linear = book.sections.filter(\.isLinear).map(\.index)
        let starts = Set(toc.filter { $0.depth == 0 }.map(\.section)).union(linear.prefix(1))
        var documents: [Document] = []
        for index in linear {
            if starts.contains(index) {
                documents.append(Document(path: EPUBLayout.textDocument(number: documents.count + 1), sections: [], isLinear: true))
            }
            let last = documents.count - 1
            documents[last] = Document(path: documents[last].path, sections: documents[last].sections + [index], isLinear: true)
        }
        let auxiliary = book.sections.filter { !$0.isLinear }.map(\.index)
        if !auxiliary.isEmpty {
            documents.append(Document(path: EPUBLayout.notesDocument, sections: auxiliary, isLinear: false))
        }
        var documentOfSection: [Int: String] = [:]
        for document in documents {
            for section in document.sections { documentOfSection[section] = document.path }
        }
        return (documents, documentOfSection)
    }
}
