/// An error raised when JSON text cannot be read.
public struct JSONReadError: Error, Sendable, Hashable, CustomStringConvertible {

    /// The reason a read failed.
    public enum Code: UInt32, Sendable, Hashable {

        /// A parameter was invalid, such as empty input.
        case invalidParameter = 1

        /// Memory allocation failed.
        case memoryAllocation = 2

        /// The input contained nothing but whitespace.
        case emptyContent = 3

        /// Unexpected content followed the document, such as `[123]abc`.
        case unexpectedContent = 4

        /// The input ended before the document was complete, such as `[123`.
        case unexpectedEnd = 5

        /// An unexpected character appeared inside the document, such as `[abc]`.
        case unexpectedCharacter = 6

        /// The document structure was invalid, such as `[1,]`.
        case jsonStructure = 7

        /// A comment was invalid, such as an unclosed multi-line comment.
        case invalidComment = 8

        /// A number was invalid, such as `123.e12` or `000`.
        case invalidNumber = 9

        /// A string was invalid, such as one with an invalid escape or invalid UTF-8.
        case invalidString = 10

        /// A literal was invalid, such as `truu`.
        case literal = 11

        /// A file could not be opened.
        case fileOpen = 12

        /// A file could not be read.
        case fileRead = 13

        /// An incremental read needs more data to continue.
        case more = 14

        /// The document was nested too deeply.
        case depth = 15
    }

    /// The reason the read failed.
    public let code: Code

    /// A short description of the failure.
    public let message: String

    /// The byte offset in the input at which the failure occurred.
    public let position: Int

    /// A textual description of the error, including the position at which it occurred.
    public var description: String {
        "\(message) at byte \(position)"
    }

    init(_ raw: RawReadError) {
        code = Code(rawValue: raw.code) ?? .invalidParameter
        message = raw.msg.text
        position = raw.pos
    }
}
