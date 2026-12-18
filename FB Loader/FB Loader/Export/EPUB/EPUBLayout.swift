import Foundation

/// Где что лежит в пакете EPUB. Пути — от папки пакета, кроме имён записей архива.
nonisolated enum EPUBLayout {
    static let mimetypeEntry = "mimetype"
    static let containerEntry = "META-INF/container.xml"
    static let packageDocument = "content.opf"
    static let navDocument = "nav.xhtml"
    static let stylesheet = "style.css"
    static let coverDocument = textFolder + "cover.xhtml"
    static let notesDocument = textFolder + "notes.xhtml"

    private static let packageFolder = "OEBPS/"
    private static let textFolder = "text/"

    static func textDocument(number: Int) -> String {
        textFolder + String(format: "part%04d.xhtml", number)
    }

    static func imagePath(number: Int, fileExtension: String) -> String {
        "images/image\(number).\(fileExtension)"
    }

    /// Имя записи архива для пути от папки пакета.
    static func entry(_ path: String) -> String {
        packageFolder + path
    }

    /// Адрес `path` из документа текста.
    static func fromText(_ path: String) -> String {
        path.hasPrefix(textFolder) ? String(path.dropFirst(textFolder.count)) : "../" + path
    }
}
