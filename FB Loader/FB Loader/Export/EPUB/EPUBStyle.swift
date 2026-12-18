/// Стиль читалки движка для EPUB. Копия ReaderEngine 1945ca1: Resources/tag-defaults.css, reader.css, reader-always.css,
/// ReaderStyle.swift (tagDefaults, ruled, окно сноски); правила разрыва — по CoreText/PageBreakJoints.swift и BreakRules.swift.
/// Убрано то, что выбирает читатель: шрифт, кегль, междустрочие, выравнивание, отбивка абзацев, цвета (приглушённое —
/// прозрачностью 0.62, как в пробе); служебные метки вёрстки движка (--reader-gap) и списки — их в FB2 нет.
nonisolated enum EPUBStyle {
    /// Класс обёртки, которую конвертер ставит вокруг краёв строфы.
    static let keepTogetherClass = "keep"
    /// Класс блока, с которого движок начинает новую страницу (секция движка), — кроме первого в файле.
    static let pageStartClass = "page-start"
    /// Собственная высота картинки в строке — в её стиле; значок ли она, стиль решает при показе.
    static let naturalHeightVariable = "--natural-height"
    /// `epub:type` текста сноски: по нему Книги открывают её окном.
    static let footnoteType = "footnote"

    /// Не рвутся внутри и не отрываются от следующего (BreakRules.keepWithNext, reader-always.css движка).
    private static let keptWithNext: [ReaderRole] = [.heading, .tableHead, .subtitle, .stanzaTitle]
    private static let keptWithNextSelector = keptWithNext.map { "." + $0.className }.joined(separator: ", ")

    private typealias R = ReaderRole
    private static let footnote = "aside[epub|type~=\"\(footnoteType)\"]"

    static let css = """
    @namespace epub "\(EpubType.namespace)";

    body { margin-left: 0; margin-right: 0; padding-left: 0; padding-right: 0; }
    body, aside { overflow-wrap: break-word; }
    p, blockquote, h1, h2, h3, h4, h5, h6 { margin: 0; }
    blockquote { margin-left: 2em; }
    h1, h2, h3, h4, h5, h6 { font-weight: 700; text-indent: 0; }
    h1 { font-size: 2em; }
    h2 { font-size: 1.5em; }
    h3 { font-size: 1.17em; }
    strong, b { font-weight: 700; }
    em, i, cite { font-style: italic; }
    sup { font-size: 0.8333em; vertical-align: super; }
    sub { font-size: 0.8333em; vertical-align: sub; }
    s, strike, del { text-decoration: line-through; }
    code { font-family: monospace; font-size: 0.8125em; }
    img { max-width: 100%; }
    table { text-indent: 0; border-spacing: 2px; margin-top: 0.5rlh; margin-bottom: 0.5rlh; }
    thead, tbody, tfoot, tr { vertical-align: middle; }
    td, th { font-size: 80%; vertical-align: inherit; }
    th { font-weight: bold; text-align: center; }

    .\(R.paragraph.className) { margin-top: 0; margin-bottom: 0; text-indent: 2em; }
    a.\(R.noteref.className) { color: inherit; text-decoration: none; }
    sup a.\(R.noteref.className) { font-size: .75em; vertical-align: super; }

    .\(R.picture.className) { text-align: center; margin-top: 1.2em; margin-bottom: 1.2em; }
    img.\(R.picture.className) { display: block; margin-left: auto; margin-right: auto; }
    img.\(R.leadPicture.className) { float: left; max-width: 60%; margin-right: 1em; margin-bottom: 0.3em; }
    /* Значок — не выше трёх строк (ImageMetrics.iconLines): ростом 1.2em, иначе своей высотой. */
    img.\(R.icon.className) {
        --icon: calc((sign(3rlh - var(\(naturalHeightVariable)) + 0.01px) + 1) / 2);
        height: calc(1.2em * var(--icon) + var(\(naturalHeightVariable)) * (1 - var(--icon)));
    }

    .\(R.heading.className) { text-align: center; font-weight: 700; text-indent: 0; }
    .\(R.levelClassName(1)), .\(R.levelClassName(2)) { margin: 1rlh 0 1rlh; }
    .\(R.levelClassName(3)), .\(R.levelClassName(4)), .\(R.levelClassName(5)), .\(R.levelClassName(6)), .\(R.subtitle.className) {
        margin: 1rlh 0 0.5rlh;
    }
    .\(R.levelClassName(1)) { font-size: 1.6em; }
    .\(R.levelClassName(2)) { font-size: 1.45em; }
    .\(R.levelClassName(3)) { font-size: 1.3em; }
    .\(R.levelClassName(4)), .\(R.levelClassName(5)), .\(R.levelClassName(6)) { font-size: 1.15em; opacity: 0.62; font-style: italic; }
    :is(.\(R.heading.className), .\(R.subtitle.className)) + :is(.\(R.heading.className), .\(R.subtitle.className)) { margin-top: 0; }
    :is(.\(R.heading.className), .\(R.subtitle.className)) + section > .\(R.heading.className):first-child,
    :is(.\(R.heading.className), .\(R.subtitle.className)) + section > section:first-child > .\(R.heading.className):first-child {
        margin-top: 0;
    }
    \((1...6).map { ".\(R.levelClassName($0)):has(+ .\(R.levelClassName($0)))" }.joined(separator: ", ")) {
        margin-bottom: 0;
    }
    .\(R.noteTitle.className) { text-align: start; margin: 0.5rlh 0; }
    .\(R.bookTitle.className) { margin: 2rlh 0 0.5rlh; }

    /* Окно сноски движка (ReaderStyle: footnoteFontScale, footnoteVariables, отступ 0). */
    \(footnote) { font-size: 0.9em; }
    \(footnote) .\(R.paragraph.className) { text-indent: 0; }
    \(footnote) :is(.\(R.levelClassName(1)), .\(R.levelClassName(2)), .\(R.levelClassName(3))) { font-size: 1em; }
    \(footnote) .\(R.heading.className) { text-align: start; }

    .\(R.subtitle.className) { text-align: center; font-size: 1em; font-style: italic; font-weight: 600; opacity: 0.62; text-indent: 0; }
    .\(R.cite.className), .\(R.poem.className), .\(R.epigraph.className) { font-style: italic; font-size: 0.94em; }
    .\(R.cite.className) { margin: 0.5rlh 2.6em; }
    .\(R.poem.className) { margin: 0.5rlh 0; }
    .\(R.quote.className):not(.\(R.poem.className)) .\(R.paragraph.className) { text-indent: 0; }
    .\(R.quote.className) .\(R.quote.className) { font-size: 1em; }
    .\(R.epigraph.className) .\(R.cite.className) { margin: 0; }
    .\(R.poem.className) .\(R.heading.className) { font-style: normal; }
    .\(R.stanzaTitle.className) { font-weight: 700; }
    .\(R.stanza.className) { margin: 0.5rlh 0; text-indent: 0; }
    .\(R.poem.className) .\(R.stanza.className), .\(R.poem.className).\(R.stanza.className) { margin-left: 2.6em; }
    .\(R.quote.className):not(.\(R.poem.className)) .\(R.stanza.className) { margin-left: 0; }
    .\(R.verse.className) { display: block; margin-top: 0; margin-bottom: 0; padding-left: 1em; text-indent: -1em; }
    .\(R.epigraph.className) { margin: 0.5rlh 0 0.5rlh 20%; }
    .\(R.bookEpigraph.className) { margin-top: 2rlh; }
    .\(R.annotation.className) { opacity: 0.62; font-size: 0.95em; margin: 1rlh 1.6em; }
    .\(R.author.className) { text-align: end; opacity: 0.62; font-weight: 650; margin-top: 0.25rlh; }
    .\(R.date.className) { text-align: end; opacity: 0.62; font-size: 0.92em; margin-top: 0.5rlh; }

    .\(R.dataTable.className) { border-collapse: collapse; }
    .\(R.dataTable.className), .\(R.dataTable.className) td, .\(R.dataTable.className) th { border: 1px solid currentColor; }
    .\(R.dataTable.className) td, .\(R.dataTable.className) th { padding: .25em; }

    .\(pageStartClass) { break-before: page; page-break-before: always; -webkit-column-break-before: always; }
    \(keptWithNextSelector) { break-inside: avoid; page-break-inside: avoid; -webkit-column-break-inside: avoid; }
    /* Картинка от следующего не отрывается по решению 6а спеки; в движке у неё своё правило — строки текста под ней. */
    \(keptWithNextSelector), .\(R.picture.className) { break-after: avoid; }
    .\(R.author.className), .\(R.date.className) { break-before: avoid; page-break-before: avoid; -webkit-column-break-before: avoid; }
    .\(keepTogetherClass), table, tr, .\(R.verse.className) {
        break-inside: avoid; page-break-inside: avoid; -webkit-column-break-inside: avoid;
    }
    .\(R.paragraph.className) { orphans: 2; widows: 2; }
    .\(R.picture.className) + .\(R.paragraph.className) { orphans: 3; }
    """
}
