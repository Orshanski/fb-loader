// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/Ancestry.swift.
import SwiftSoup

nonisolated public enum Ancestry {
    /// Ближайший элемент вверх по разметке, начиная с самого `element`, для которого верно `test`.
    public static func nearest(from element: Element?, where test: (Element) -> Bool) -> Element? {
        var cursor = element
        while let current = cursor {
            if test(current) { return current }
            cursor = current.parent()
        }
        return nil
    }
}
