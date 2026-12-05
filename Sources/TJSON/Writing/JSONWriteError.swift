/// An error raised when a value cannot be written as JSON text.
public struct JSONWriteError: Error, Sendable, Hashable, CustomStringConvertible {

    /// The reason a write failed.
    public enum Code: UInt32, Sendable, Hashable {

        /// A parameter was invalid, such as an empty output buffer.
        case invalidParameter = 1

        /// Memory allocation failed, or the output buffer was too small.
        case memoryAllocation = 2

        /// A value had an invalid type.
        case invalidValueType = 3

        /// A number was `nan` or `inf`, which JSON cannot represent.
        case nanOrInf = 4

        /// A file could not be opened.
        case fileOpen = 5

        /// A file could not be written.
        case fileWrite = 6

        /// A string contained invalid UTF-8.
        case invalidString = 7

        /// The value was nested too deeply.
        case depth = 8
    }

    /// The reason the write failed.
    public let code: Code

    /// A short description of the failure.
    public let message: String

    /// A textual description of the error.
    public var description: String {
        message
    }

    init(_ raw: RawWriteError) {
        code = Code(rawValue: raw.code) ?? .invalidParameter
        message = raw.msg.text
    }
}
