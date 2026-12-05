/// An error raised when a JSON Pointer cannot be resolved or applied.
public struct JSONPointerError: Error, Sendable, Hashable, CustomStringConvertible {

    /// The reason a JSON Pointer operation failed.
    public enum Code: UInt32, Sendable, Hashable {

        /// A parameter was invalid.
        case invalidParameter = 1

        /// The pointer had invalid syntax, such as a missing leading `/` or an invalid escape.
        case syntax = 2

        /// The pointer referred to a value that does not exist.
        case resolve = 3

        /// The document had no root value.
        case nullRoot = 4

        /// The root of a bare value cannot be set; use a document instead.
        case setRoot = 5

        /// Memory allocation failed.
        case memoryAllocation = 6
    }

    /// The reason the operation failed.
    public let code: Code

    /// A short description of the failure.
    public let message: String

    /// The byte offset in the pointer at which the failure occurred.
    public let position: Int

    /// A textual description of the error, including the position at which it occurred.
    public var description: String {
        "\(message) at byte \(position)"
    }

    init(_ raw: RawPtrErr) {
        code = Code(rawValue: raw.code) ?? .invalidParameter
        message = raw.msg.text
        position = raw.pos
    }
}
