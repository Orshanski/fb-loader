// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Source.swift; убраны FB2Attachment, кодировка (FB2Encoding), вырезка
// вложений и перекодировка по кускам (SourceTextWriter.append(String)) — кодировку и вложения даёт FB2DescriptionParser.
import Foundation

/// Текст файла в UTF-8 и вложения по опознавателю. Вложения остаются в тексте: они стоят после тел книги, и разбор
/// проходит мимо них.
nonisolated final class FB2Source {
    let text: SourceText
    private let file: Data
    private var attachments: [String: Data?] = [:]

    init(from data: Data) {
        let utf8 = Self.utf8(of: data)
        var writer = SourceTextWriter(capacity: utf8.count)
        utf8.withUnsafeBytes { writer.append($0) }
        let bytes = writer.finished()
        text = SourceText(bytes: bytes)
        file = Data(bytes)
    }

    /// nil — вложения с таким опознавателем нет или оно пустое.
    func attachment(id: String) -> Data? {
        if let known = attachments[id] { return known }
        let found = FB2DescriptionParser.coverBinary(id: id, encoding: .utf8, in: file, after: file.startIndex)
        attachments[id] = found
        return found
    }

    /// Объявлению кодировки верит FB Loader; порядок байтов UTF-16 читает Foundation по метке.
    private static func utf8(of data: Data) -> Data {
        if FB2DescriptionParser.isUTF16(data) {
            return String(data: data, encoding: .utf16).map { Data($0.utf8) } ?? data
        }
        let body = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data
        let encoding = FB2DescriptionParser.declaredEncoding(data)
        guard encoding != .utf8, let text = String(data: body, encoding: encoding) else { return Data(body) }
        return Data(text.utf8)
    }
}

/// Сборка подготовленного текста одним проходом: возврат каретки и пара «возврат каретки, перевод строки»
/// становятся переводом строки, как того требует разбор XML. Знаки однобайтовые и внутри многобайтовых встретиться
/// не могут, поэтому правится прямо по байтам.
private nonisolated struct SourceTextWriter {
    private var bytes: [UInt8] = []
    private var afterCarriageReturn = false

    init(capacity: Int) {
        bytes.reserveCapacity(capacity)
    }

    mutating func append(_ source: UnsafeRawBufferPointer) {
        append(source.bindMemory(to: UInt8.self))
    }

    mutating func append(_ source: UnsafeBufferPointer<UInt8>) {
        var index = 0
        let count = source.count
        while index < count {
            if afterCarriageReturn {
                afterCarriageReturn = false
                if source[index] == 0x0A {
                    index += 1
                    continue
                }
            }
            var end = index
            while end < count, source[end] != 0x0D { end += 1 }
            bytes.append(contentsOf: UnsafeBufferPointer(rebasing: source[index..<end]))
            guard end < count else { return }
            bytes.append(0x0A)
            afterCarriageReturn = true
            index = end + 1
        }
    }

    /// Текст в правильном UTF-8: испорченные последовательности заменяются знаком замены — так же, как их заменяет
    /// чтение строки (String(decoding:)).
    func finished() -> [UInt8] {
        if UTF8Validation.isValid(bytes) { return bytes }
        return Array(String(decoding: bytes, as: UTF8.self).utf8)
    }
}

private nonisolated enum UTF8Validation {
    static func isValid(_ bytes: [UInt8]) -> Bool {
        var index = 0
        let count = bytes.count
        while index < count {
            let first = bytes[index]
            if first < 0x80 {
                index += 1
                continue
            }
            let width: Int
            var lower: UInt8 = 0x80
            var upper: UInt8 = 0xBF
            switch first {
            case 0xC2...0xDF: width = 2
            case 0xE0: width = 3; lower = 0xA0
            case 0xE1...0xEC, 0xEE...0xEF: width = 3
            case 0xED: width = 3; upper = 0x9F
            case 0xF0: width = 4; lower = 0x90
            case 0xF1...0xF3: width = 4
            case 0xF4: width = 4; upper = 0x8F
            default: return false
            }
            guard index + width <= count, (lower...upper).contains(bytes[index + 1]) else { return false }
            for offset in 2..<max(2, width) where !(0x80...0xBF).contains(bytes[index + offset]) { return false }
            index += width
        }
        return true
    }
}
