/// A position in JSON text, expressed as a line and a column.
public struct JSONTextLocation: Sendable, Hashable, CustomStringConvertible {

    /// The line number, starting from 1.
    public let line: Int

    /// The column number, counted in Unicode scalars and starting from 1.
    public let column: Int

    /// The number of Unicode scalars before the position.
    public let characterIndex: Int

    /// A textual description of the location, such as `"line 3, column 14"`.
    public var description: String {
        "line \(line), column \(column)"
    }

    /// Locate a byte offset in UTF-8 text.
    /// - Parameters:
    ///   - byteOffset: The byte offset to locate, from `0` to the length of the text.
    ///   - utf8: The UTF-8 encoded text.
    /// - Returns: `nil` if the offset is out of bounds.
    public init?(byteOffset: Int, in utf8: UnsafeRawBufferPointer) {
        var line = 0
        var column = 0
        var character = 0
        let text = utf8.baseAddress?.assumingMemoryBound(to: UInt8.self) ?? emptyUTF8
        guard locatePos(text, utf8.count, byteOffset, &line, &column, &character) else { return nil }
        self.line = line
        self.column = column
        characterIndex = character
    }

    /// Locate a byte offset in the UTF-8 encoding of a string.
    /// - Parameters:
    ///   - byteOffset: The byte offset to locate, from `0` to the length of the encoded string.
    ///   - string: The text.
    /// - Returns: `nil` if the offset is out of bounds.
    public init?(byteOffset: Int, in string: String) {
        var string = string
        guard let location = string.withUTF8({ JSONTextLocation(byteOffset: byteOffset, in: UnsafeRawBufferPointer($0)) }) else {
            return nil
        }
        self = location
    }
}

extension JSONReadError {

    /// Returns the line and column at which the error occurred.
    /// - Parameter utf8: The UTF-8 encoded text that was read.
    /// - Returns: The location, or `nil` if the error's position is not inside the text.
    public func location(in utf8: UnsafeRawBufferPointer) -> JSONTextLocation? {
        JSONTextLocation(byteOffset: position, in: utf8)
    }

    /// Returns the line and column at which the error occurred.
    /// - Parameter string: The text that was read.
    /// - Returns: The location, or `nil` if the error's position is not inside the text.
    public func location(in string: String) -> JSONTextLocation? {
        JSONTextLocation(byteOffset: position, in: string)
    }
}
