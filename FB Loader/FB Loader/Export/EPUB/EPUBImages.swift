import Foundation

/// Картинки, которые попадут в пакет: обложка и вложения, на которые ссылается разметка. Одинаковые байты — один файл.
nonisolated final class EPUBImages {
    struct Item {
        let manifestID: String
        /// Путь от папки пакета.
        let path: String
        let picture: EPUBPicture
    }

    private(set) var items: [Item] = []
    private var byBytes: [Data: Item] = [:]
    private var byAttachment: [String: Item?] = [:]

    /// nil — байты не картинка.
    func add(_ bytes: Data) -> Item? {
        if let known = byBytes[bytes] { return known }
        guard let picture = EPUBPicture(bytes) else { return nil }
        let number = items.count + 1
        let item = Item(
            manifestID: "img\(number)", path: EPUBLayout.imagePath(number: number, fileExtension: picture.fileExtension),
            picture: picture
        )
        items.append(item)
        byBytes[bytes] = item
        return item
    }

    /// nil — адрес не на вложение книги, вложения нет или это не картинка.
    func item(forImageAddress address: String, in book: FB2Book) -> Item? {
        if let known = byAttachment[address] { return known }
        let item = book.attachment(forImageAddress: address).flatMap { add($0.data) }
        byAttachment[address] = item
        return item
    }
}
