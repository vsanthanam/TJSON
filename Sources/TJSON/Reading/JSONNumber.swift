/// A number read from JSON text.
public enum JSONNumber: Sendable, Hashable {

    /// A non-negative integer that fits in 64 bits.
    case unsignedInteger(UInt64)

    /// A negative integer that fits in 64 bits.
    case signedInteger(Int64)

    /// A real number, or an integer that does not fit in 64 bits.
    case real(Double)

    /// The text of a number that was kept as it is, because the number was read with
    /// ``JSONReadOptions/numberAsRaw`` or ``JSONReadOptions/bignumAsRaw``.
    case raw(String)

    /// Read a number from the start of null-terminated UTF-8 text.
    ///
    /// Reading stops at the first byte that cannot be part of the number.
    /// - Parameters:
    ///   - text: The null-terminated text, which must begin with the number.
    ///   - options: Options that control how the number is read. Only
    ///     ``JSONReadOptions/numberAsRaw``, ``JSONReadOptions/bignumAsRaw``,
    ///     ``JSONReadOptions/allowInfAndNaN`` and ``JSONReadOptions/allowExtendedNumbers`` apply.
    /// - Returns: The number and the count of bytes that it occupies in the text.
    /// - Throws: ``JSONReadError`` if the text does not begin with a valid number.
    public static func read(
        from text: UnsafePointer<UInt8>,
        options: JSONReadOptions = []
    ) throws(JSONReadError) -> (number: JSONNumber, byteCount: Int) {
        var err = RawReadError()
        var raw = RawValue(tag: 0, uni: 0)
        guard let end = readNumber(text, &raw, options.rawValue, &err) else {
            throw JSONReadError(err)
        }
        let number: JSONNumber = withUnsafeMutablePointer(to: &raw) { val in
            switch val.tagBits {
            case 4: .unsignedInteger(val.u64)
            case 4 | 8: .signedInteger(val.i64)
            case 4 | 16: .real(val.f64)
            default: .raw(String(decoding: UnsafeBufferPointer(start: val.str, count: val.len), as: UTF8.self))
            }
        }
        return (number, end - text)
    }

    /// Read a number from a string.
    /// - Parameters:
    ///   - text: The text of the number.
    ///   - options: Options that control how the number is read. Only
    ///     ``JSONReadOptions/numberAsRaw``, ``JSONReadOptions/bignumAsRaw``,
    ///     ``JSONReadOptions/allowInfAndNaN`` and ``JSONReadOptions/allowExtendedNumbers`` apply.
    /// - Throws: ``JSONReadError`` if the text is not a valid number, or if anything follows the
    ///   number.
    public init(parsing text: String, options: JSONReadOptions = []) throws(JSONReadError) {
        let result = text.withCString { cString in
            Result { () throws(JSONReadError) in
                let start = UnsafeRawPointer(cString).assumingMemoryBound(to: UInt8.self)
                let read = try JSONNumber.read(from: start, options: options)
                if start[read.byteCount] != 0 {
                    throw JSONReadError(RawReadError(code: rcUnexpectedContent, msg: .garbage, pos: read.byteCount))
                }
                return read.number
            }
        }
        self = try result.get()
    }
}

extension UnsafeMutableJSONValue {

    /// Change the value to a number read from the start of null-terminated UTF-8 text.
    ///
    /// Reading stops at the first byte that cannot be part of the number. If the number is kept as
    /// raw text, the value refers to `text` without copying it, so the text must stay valid and
    /// unchanged for as long as the value refers to it.
    /// - Parameters:
    ///   - text: The null-terminated text, which must begin with the number.
    ///   - options: Options that control how the number is read.
    /// - Returns: The count of bytes that the number occupies in the text.
    /// - Throws: ``JSONReadError`` if the text does not begin with a valid number.
    @discardableResult
    public func setNumber(parsing text: UnsafePointer<UInt8>, options: JSONReadOptions = []) throws(JSONReadError) -> Int {
        var err = RawReadError()
        guard let end = readNumber(text, ptr, options.rawValue, &err) else {
            throw JSONReadError(err)
        }
        return end - text
    }
}
