// Копия ReaderEngine 1945ca1: Sources/FB2/FB2ImageAddress.swift.
import Foundation

/// Адрес картинки внутри книги. Тело картинки в разметку не встраивается: вложения одной книги тянут на десятки
/// мегабайт, а base64 вдвое тяжелее самих байтов. В разметке стоит ссылка, байты EPUB берёт по ней (EPUBImages).
nonisolated public enum FB2ImageAddress {
    private static let scheme = "fb2:"

    public static func address(attachmentID: String) -> String {
        scheme + attachmentID
    }

    /// Опознаватель вложения из адреса; nil — адрес не наш.
    public static func attachmentID(of address: String) -> String? {
        guard address.hasPrefix(scheme) else { return nil }
        return String(address.dropFirst(scheme.count))
    }

    static func address(href: String?, hasAttachment: (String) -> Bool) -> String {
        guard let href, !href.isEmpty else { return "data:," }
        let id = FB2Links.targetID(href: href)
        // Вложения нет — остаётся адрес из книги; такую картинку EPUB убирает.
        guard hasAttachment(id) else { return href }
        return address(attachmentID: id)
    }
}
