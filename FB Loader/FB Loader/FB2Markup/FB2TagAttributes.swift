// Копия ReaderEngine 1945ca1: Sources/FB2/FB2TagAttributes.swift.
import Foundation

// Своё правило атрибутов тега, как в движке; у FB Loader своё (FB2DescriptionParser) — расхождение осознанное, решение 1а спеки.
/// Атрибуты открывающего тега в проходе по байтам текста, до разбора XML.
nonisolated enum FB2TagAttributes {

    /// Пары «имя — значение». Кавычки любые, пробелы вокруг равенства допускаются; непохожее
    /// на атрибут пропускается.
    static func parse(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        var cursor = text.startIndex

        while cursor < text.endIndex {
            guard isNameStart(text[cursor]) else {
                cursor = text.index(after: cursor)
                continue
            }
            var nameEnd = cursor
            while nameEnd < text.endIndex, isNameBody(text[nameEnd]) {
                nameEnd = text.index(after: nameEnd)
            }
            let name = String(text[cursor..<nameEnd])

            var equals = skipSpaces(in: text, from: nameEnd)
            guard equals < text.endIndex, text[equals] == "=" else {
                cursor = nameEnd
                continue
            }
            equals = skipSpaces(in: text, from: text.index(after: equals))
            guard equals < text.endIndex else { break }
            let quote = text[equals]
            guard quote == "\"" || quote == "'" else {
                cursor = equals
                continue
            }
            let valueStart = text.index(after: equals)
            guard let valueEnd = text[valueStart...].firstIndex(of: quote) else { break }
            result[name] = String(text[valueStart..<valueEnd])
            cursor = text.index(after: valueEnd)
        }
        return result
    }

    private static func skipSpaces(in text: String, from index: String.Index) -> String.Index {
        var cursor = index
        while cursor < text.endIndex, text[cursor].isWhitespace {
            cursor = text.index(after: cursor)
        }
        return cursor
    }

    private static func isNameStart(_ character: Character) -> Bool {
        character.isLetter || character == "_" || character == ":"
    }

    private static func isNameBody(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
            || character == "_" || character == ":" || character == "-" || character == "."
    }
}
