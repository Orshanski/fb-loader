import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Картинка для пакета: тип и собственная высота — по самим байтам, а не по пометке в FB2.
nonisolated struct EPUBPicture {
    let data: Data
    let mediaType: String
    let fileExtension: String
    /// В пикселях; nil — у картинки нет растра (SVG).
    let pixelHeight: Int?

    /// Основные типы EPUB 3 (EPUB 3.3, «Core media types») идут как есть, прочий растр — в PNG.
    private static let coreTypes: [UTType] = [.jpeg, .png, .gif, .webP, .svg]

    /// nil — байты не картинка.
    init?(_ bytes: Data) {
        if let svg = Self.svg(bytes) {
            self = svg
            return
        }
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let typeName = CGImageSourceGetType(source).map({ $0 as String }),
              let type = UTType(typeName),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        else { return nil }
        if Self.coreTypes.contains(type), let mime = type.preferredMIMEType, let ext = type.preferredFilenameExtension {
            self.init(data: bytes, mediaType: mime, fileExtension: ext, pixelHeight: height)
            return
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil), let png = Self.png(image) else { return nil }
        self.init(data: png, mediaType: "image/png", fileExtension: "png", pixelHeight: height)
    }

    private init(data: Data, mediaType: String, fileExtension: String, pixelHeight: Int?) {
        self.data = data
        self.mediaType = mediaType
        self.fileExtension = fileExtension
        self.pixelHeight = pixelHeight
    }

    private static func svg(_ bytes: Data) -> EPUBPicture? {
        let head = String(decoding: bytes.prefix(512), as: UTF8.self)
        guard head.contains("<svg") else { return nil }
        return EPUBPicture(data: bytes, mediaType: "image/svg+xml", fileExtension: "svg", pixelHeight: nil)
    }

    private static func png(_ image: CGImage) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
