// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Source.swift; у FB2Attachment убраны id и contentType — тип картинки
// EPUB берёт по её байтам (EPUBPicture); абзац о формате места чтения убран: мест чтения в копии нет.
import Foundation

nonisolated struct FB2Attachment: Sendable {
    private let file: Data
    private let body: Range<Int>

    init(file: Data, body: Range<Int>) {
        self.file = file
        self.body = body
    }

    var data: Data {
        // Содержимое переносится по строкам, поэтому переводы строк раскодировщику приходится прощать.
        Data(base64Encoded: file.subdata(in: body), options: .ignoreUnknownCharacters) ?? Data()
    }
}

/// Вложения вырезаются до разбора XML: в книге они занимают почти весь файл, и разбирать их как текст незачем.
/// В разметку они тоже не попадают — картинка адресуется ссылкой, а байты берутся по требованию.
nonisolated struct FB2Source: Sendable {
    let text: SourceText
    let attachments: [String: FB2Attachment]

    static func make(from data: Data) -> FB2Source {
        let encoding = FB2Encoding.declared(in: data)
        // Вложения ищутся по разметке, а она в однобайтовых кодировках и UTF-8 одна и та же; UTF-16 и UTF-32
        // сначала перекодируются целиком.
        let file = encoding.isASCIICompatible ? data : FB2Encoding.utf8(of: data, encoding: encoding)
        let start = encoding.isASCIICompatible ? encoding.bodyStart : 0
        let recoding = encoding.isASCIICompatible ? encoding.name.flatMap { $0 == .utf8 ? nil : $0 } : nil

        let (pieces, attachments) = cutAttachments(from: file, start: start, headerEncoding: recoding ?? .utf8)
        var text = SourceTextWriter(capacity: file.count - start)
        if let recoding, let recoded = recode(pieces, of: file, from: recoding) {
            for piece in recoded { text.append(piece) }
        } else {
            for piece in pieces { file[piece].withUnsafeBytes { text.append($0) } }
        }
        return FB2Source(text: SourceText(bytes: text.finished()), attachments: attachments)
    }

    // Своё правило вложений, как в движке; у FB Loader своё (FB2DescriptionParser) — расхождение осознанное, решение 1а спеки.
    private static func cutAttachments(
        from file: Data, start: Int, headerEncoding: String.Encoding
    ) -> ([Range<Int>], [String: FB2Attachment]) {
        let openMarker = Data("<binary".utf8)
        let headerEndMarker = Data(">".utf8)
        let closeMarker = Data("</binary>".utf8)
        var pieces: [Range<Int>] = []
        var attachments: [String: FB2Attachment] = [:]
        var cursor = file.startIndex + start
        while let open = file.range(of: openMarker, in: cursor..<file.endIndex),
              let headerEnd = file.range(of: headerEndMarker, in: open.upperBound..<file.endIndex),
              let close = file.range(of: closeMarker, in: headerEnd.upperBound..<file.endIndex) {
            pieces.append(cursor..<open.lowerBound)
            cursor = close.upperBound
            let headerBytes = file.subdata(in: open.upperBound..<headerEnd.lowerBound)
            let header = String(data: headerBytes, encoding: headerEncoding) ?? String(decoding: headerBytes, as: UTF8.self)
            let attributes = FB2TagAttributes.parse(header)
            guard let id = attributes["id"], !id.isEmpty else { continue }
            attachments[id] = FB2Attachment(file: file, body: headerEnd.upperBound..<close.lowerBound)
        }
        pieces.append(cursor..<file.endIndex)
        return (pieces, attachments)
    }

    private static func recode(_ pieces: [Range<Int>], of file: Data, from encoding: String.Encoding) -> [String]? {
        var result: [String] = []
        result.reserveCapacity(pieces.count)
        for piece in pieces {
            guard let string = String(data: file.subdata(in: piece), encoding: encoding) else { return nil }
            result.append(string)
        }
        return result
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

    /// Строка из перекодировки хранится не в UTF-8: её байты берутся копией, а не через withUTF8 — тот
    /// перестраивает такую строку и на десятках мегабайт стоит десятые доли секунды.
    mutating func append(_ string: String) {
        if string.utf8.withContiguousStorageIfAvailable({ append($0) }) != nil { return }
        Array(string.utf8).withUnsafeBufferPointer { append($0) }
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
