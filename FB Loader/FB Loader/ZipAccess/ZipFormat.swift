import Foundation

/// PKWARE APPNOTE.TXT, 4.3 и 4.4.5.
nonisolated enum ZipFormat {
    static let localHeaderSignature: UInt32 = 0x04034b50
    static let centralHeaderSignature: UInt32 = 0x02014b50
    static let endOfDirectorySignature: UInt32 = 0x06054b50
    static let zip64LocatorSignature: UInt32 = 0x07064b50
    static let zip64EndOfDirectorySignature: UInt32 = 0x06064b50

    /// Длины записей без имён и дополнений.
    static let localHeaderSize = 30
    static let endOfDirectorySize = 22

    static let stored: UInt16 = 0
    static let deflated: UInt16 = 8
}
