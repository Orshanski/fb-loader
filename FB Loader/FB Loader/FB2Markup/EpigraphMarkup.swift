// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/EpigraphMarkup.swift.
import SwiftSoup

/// Эпиграф по разметке книги: эпиграф FB2 и блок EPUB с `epub:type` со словом epigraph.
nonisolated public enum EpigraphMarkup {
    public static func isEpigraph(_ element: Element) -> Bool {
        isEpigraph(hasClass: element.hasClass, epubType: (try? element.attr("epub:type")) ?? "")
    }

    /// По классам и `epub:type` — для деревьев, где элементов SwiftSoup нет (разбор FB2).
    public static func isEpigraph(hasClass: (String) -> Bool, epubType: String) -> Bool {
        hasClass("epigraph") || EpubType.has("epigraph", in: epubType)
    }
}
