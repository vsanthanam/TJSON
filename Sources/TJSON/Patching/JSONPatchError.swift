/// An error raised when a JSON Patch cannot be applied.
public struct JSONPatchError: Error, Sendable, Hashable, CustomStringConvertible {

    /// The reason a JSON Patch failed.
    public enum Code: UInt32, Sendable, Hashable {

        /// A parameter was invalid, such as a patch that is not an array.
        case invalidParameter = 1

        /// Memory allocation failed.
        case memoryAllocation = 2

        /// An operation was not an object.
        case invalidOperation = 3

        /// An operation was missing a required member, such as `op`, `path`, `from` or `value`.
        case missingKey = 4

        /// A member of an operation had an invalid type or content.
        case invalidMember = 5

        /// A `test` operation found that the values were not equal.
        case equal = 6

        /// A JSON Pointer in an operation could not be resolved or applied.
        case pointer = 7
    }

    /// The reason the patch failed.
    public let code: Code

    /// The position in the patch of the operation that failed.
    public let operationIndex: Int

    /// A short description of the failure.
    public let message: String

    /// The JSON Pointer error that caused the failure, if ``code`` is ``Code/pointer``.
    public let pointerError: JSONPointerError?

    /// A textual description of the error, including the position of the operation that failed.
    public var description: String {
        "\(message) in operation \(operationIndex)"
    }

    init(_ raw: RawPatchErr) {
        code = Code(rawValue: raw.code) ?? .invalidParameter
        operationIndex = raw.idx
        message = raw.msg.text
        pointerError = raw.code == patchErrPointer ? JSONPointerError(raw.ptr) : nil
    }
}
