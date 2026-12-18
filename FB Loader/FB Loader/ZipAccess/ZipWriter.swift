import Compression
import Foundation

/// Архив ZIP в памяти: записи по порядку добавления, без ZIP64.
nonisolated struct ZipWriter {
    enum WriteError: Error { case tooLarge(name: String) }

    private var archive = Data()
    private var directory = Data()
    private var entryCount = 0

    /// Имена в UTF-8 (флаг 11); дата записи не нужна — время выгрузки пакет пишет сам (`dcterms:modified`).
    private static let flags: UInt16 = 1 << 11
    private static let version: UInt16 = 20
    private static let dosTime: UInt16 = 0
    private static let dosDate: UInt16 = (1 << 5) | 1

    /// `compress: false` — запись лежит как есть (так EPUB требует `mimetype`).
    mutating func add(_ name: String, _ data: Data, compress: Bool) throws {
        let nameBytes = Data(name.utf8)
        let packed = compress ? Self.deflate(data) : nil
        let body = packed ?? data
        let method = packed == nil ? ZipFormat.stored : ZipFormat.deflated
        guard data.count <= UInt32.max, archive.count + body.count + nameBytes.count + ZipFormat.localHeaderSize <= UInt32.max,
              nameBytes.count <= UInt16.max, entryCount < UInt16.max else {
            throw WriteError.tooLarge(name: name)
        }
        let crc = CRC32.checksum(data)
        let offset = UInt32(archive.count)

        archive.append(le32: ZipFormat.localHeaderSignature)
        archive.append(le16: Self.version)
        archive.append(le16: Self.flags)
        archive.append(le16: method)
        archive.append(le16: Self.dosTime)
        archive.append(le16: Self.dosDate)
        archive.append(le32: crc)
        archive.append(le32: UInt32(body.count))
        archive.append(le32: UInt32(data.count))
        archive.append(le16: UInt16(nameBytes.count))
        archive.append(le16: 0)
        archive.append(nameBytes)
        archive.append(body)

        directory.append(le32: ZipFormat.centralHeaderSignature)
        directory.append(le16: Self.version)
        directory.append(le16: Self.version)
        directory.append(le16: Self.flags)
        directory.append(le16: method)
        directory.append(le16: Self.dosTime)
        directory.append(le16: Self.dosDate)
        directory.append(le32: crc)
        directory.append(le32: UInt32(body.count))
        directory.append(le32: UInt32(data.count))
        directory.append(le16: UInt16(nameBytes.count))
        directory.append(le16: 0)
        directory.append(le16: 0)
        directory.append(le16: 0)
        directory.append(le16: 0)
        directory.append(le32: 0)
        directory.append(le32: offset)
        directory.append(nameBytes)
        entryCount += 1
    }

    func finished() throws -> Data {
        guard archive.count + directory.count <= UInt32.max else { throw WriteError.tooLarge(name: "") }
        var result = archive
        result.append(directory)
        result.append(le32: ZipFormat.endOfDirectorySignature)
        result.append(le16: 0)
        result.append(le16: 0)
        result.append(le16: UInt16(entryCount))
        result.append(le16: UInt16(entryCount))
        result.append(le32: UInt32(directory.count))
        result.append(le32: UInt32(archive.count))
        result.append(le16: 0)
        return result
    }

    /// nil — сжатие не дало выигрыша.
    private static func deflate(_ data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        var out = Data(count: data.count)
        let written = out.withUnsafeMutableBytes { (outBuf: UnsafeMutableRawBufferPointer) -> Int in
            data.withUnsafeBytes { (inBuf: UnsafeRawBufferPointer) -> Int in
                guard let outBase = outBuf.baseAddress?.assumingMemoryBound(to: UInt8.self),
                      let inBase = inBuf.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return 0 }
                return compression_encode_buffer(outBase, data.count, inBase, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0, written < data.count else { return nil }
        return out.prefix(written)
    }
}

private nonisolated extension Data {
    mutating func append(le16 value: UInt16) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }

    mutating func append(le32 value: UInt32) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
