// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/ReaderRole.swift; убрана подпись к картинке (caption) — подписи
// не выделяются; приставка меток вынесена в classPrefix — по ней конвертер EPUB оставляет метки и снимает прочие классы.

/// Смысл блока в общей разметке: метку ставит движок (ReaderRoles), стиль читалки оформляет по ней.
/// Свой префикс — чтобы не задеть классы книги с теми же словами.
nonisolated public enum ReaderRole: String, CaseIterable, Sendable {
    /// Любой цитатный блок (`QuoteMarkup.Block.isQuote`) — рядом с меткой его вида.
    case quote
    case epigraph
    case poem
    case stanza
    case verse = "verse-line"
    /// Текст стихов (`PoemMarkup.holdsVerses`): по этой метке сборка страницы считает стихи строфы.
    case verseText = "verse-text"
    case stanzaTitle = "stanza-title"
    case cite
    case annotation
    case subtitle
    case author = "text-author"
    case date
    /// Тело сносок и примечаний.
    case notes
    /// Абзац, целиком занятый картинкой: не абзац текста.
    case picture
    /// Абзац текста: у него действуют настройки отбивки, отступа и выравнивания.
    case paragraph
    /// Картинка, с которой начинается текст главы или раздела: её обтекает текст.
    case leadPicture = "lead-picture"
    /// Маленькая картинка посреди строки текста: высотой в строку.
    case icon
    case bookTitle = "book-title"
    case bookEpigraph = "book-epigraph"
    /// Таблица с данными: линии ей рисует наш стиль.
    case dataTable = "data-table"
    /// Заголовок (HeadingMarkup): h1–h6, header и hgroup с заголовком.
    case heading
    /// Ссылка на сноску: открывается окном.
    case noteref
    /// Заголовок отдельной сноски внутри примечаний.
    case noteTitle = "note-title"
    /// Ряд шапки таблицы (`TableRows.isHead`): держится за следующим рядом.
    case tableHead = "table-head"

    public static let classPrefix = "reader-"

    public var className: String { Self.classPrefix + rawValue }

    /// Метка уровня заголовка в строении книги.
    public static func levelClassName(_ level: Int) -> String { classPrefix + "level-\(level)" }
}
