import Foundation

/// Сведения о книге для пакета — те же, что в карточке: каталог и описание FB2 тем же разборщиком.
nonisolated struct EPUBBookInfo {
    let identifier: String
    let title: String
    let language: String
    let authors: [String]
    let translators: [String]
    let series: (name: String, number: Int16?)?
    let genres: [String]
    let annotation: String?
    let dateWritten: String?
    let publisher: String?
    let publishYear: String?
    let isbn: String?

    /// Язык, когда каталог его не знает: «не определён» (BCP 47).
    private static let unknownLanguage = "und"

    init(book: Book, library: Library, description: FB2BookInfo, fb2: Data) {
        identifier = Self.identifier(of: fb2)
        title = book.title
        language = book.language.isEmpty ? Self.unknownLanguage : book.language
        authors = book.authorIDs.compactMap { library.author(id: $0)?.displayName }
        translators = description.translators.map(\.displayName).filter { !$0.isEmpty }
        series = book.seriesID.flatMap { library.series(id: $0) }.map { ($0.name, book.seriesNum) }
        genres = book.genreIDs.compactMap { library.genreByID[$0]?.name }
        annotation = description.annotation.flatMap { $0.isEmpty ? nil : $0 }
        dateWritten = description.dateWritten.flatMap { $0.isEmpty ? nil : $0 }
        publisher = description.publisher
        publishYear = description.publishYear
        isbn = description.isbn
    }

    /// Хэш содержимого FB2 (решение 9а спеки) в виде UUID: меняется только с содержимым.
    private static func identifier(of fb2: Data) -> String {
        var bytes = Array(SHA256.hash(of: fb2).prefix(16))
        // Поля версии и варианта UUID (RFC 9562, 4.1–4.2): версия 8 — «своя схема».
        bytes[6] = (bytes[6] & 0x0F) | 0x80
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let uuid = UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
        return "urn:uuid:" + uuid.uuidString.lowercased()
    }
}
