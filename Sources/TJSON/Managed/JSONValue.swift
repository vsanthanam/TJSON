/// A value inside an immutable JSON document.
///
/// A `JSONValue` keeps its document alive, so it is always safe to use. Reading through it involves
/// reference counting; use ``UnsafeJSONValue`` in code where that cost matters.
@frozen
public struct JSONValue: @unchecked Sendable {

    /// The document that contains the value.
    public let document: JSONDocument

    @usableFromInline
    let ptr: ValPtr

    @inlinable
    init(_ document: JSONDocument, _ ptr: ValPtr) {
        self.document = document
        self.ptr = ptr
    }

    @inlinable
    var unsafe: UnsafeJSONValue {
        UnsafeJSONValue(ptr)
    }

    /// Calls a closure with the unmanaged value that backs this value.
    ///
    /// The unmanaged value, and every value obtained from it, is only valid for the duration of the
    /// call.
    /// - Parameter body: A closure that takes the unmanaged value.
    /// - Returns: The value that `body` returns.
    /// - Throws: The error that `body` throws.
    @inlinable
    public func withUnsafeValue<Result, Failure: Error>(
        _ body: (UnsafeJSONValue) throws(Failure) -> Result
    ) throws(Failure) -> Result {
        try body(unsafe)
    }

    /// The type of the value.
    @inlinable
    public var type: JSONType {
        unsafe.type
    }

    /// The subtype of the value.
    @inlinable
    public var subtype: JSONSubtype {
        unsafe.subtype
    }

    /// A description of the value's type, such as `"string"`, `"uint"` or `"array"`.
    public var typeDescription: String {
        unsafe.typeDescription
    }

    /// Whether the value is a raw string.
    @inlinable
    public var isRaw: Bool {
        unsafe.isRaw
    }

    /// Whether the value is `null`.
    @inlinable
    public var isNull: Bool {
        unsafe.isNull
    }

    /// Whether the value is `true`.
    @inlinable
    public var isTrue: Bool {
        unsafe.isTrue
    }

    /// Whether the value is `false`.
    @inlinable
    public var isFalse: Bool {
        unsafe.isFalse
    }

    /// Whether the value is a boolean.
    @inlinable
    public var isBool: Bool {
        unsafe.isBool
    }

    /// Whether the value is an unsigned integer.
    @inlinable
    public var isUnsignedInteger: Bool {
        unsafe.isUnsignedInteger
    }

    /// Whether the value is a signed integer.
    @inlinable
    public var isSignedInteger: Bool {
        unsafe.isSignedInteger
    }

    /// Whether the value is an integer, signed or unsigned.
    @inlinable
    public var isInteger: Bool {
        unsafe.isInteger
    }

    /// Whether the value is a real number.
    @inlinable
    public var isReal: Bool {
        unsafe.isReal
    }

    /// Whether the value is a number, either an integer or a real number.
    @inlinable
    public var isNumber: Bool {
        unsafe.isNumber
    }

    /// Whether the value is a string.
    @inlinable
    public var isString: Bool {
        unsafe.isString
    }

    /// Whether the value is an array.
    @inlinable
    public var isArray: Bool {
        unsafe.isArray
    }

    /// Whether the value is an object.
    @inlinable
    public var isObject: Bool {
        unsafe.isObject
    }

    /// Whether the value is a container, either an array or an object.
    @inlinable
    public var isContainer: Bool {
        unsafe.isContainer
    }

    /// The boolean content of the value, or `nil` if the value is not a boolean.
    @inlinable
    public var bool: Bool? {
        unsafe.bool
    }

    /// The content of the value as a `UInt64`, or `nil` if the value is not an integer that fits.
    @inlinable
    public var uint64: UInt64? {
        unsafe.uint64
    }

    /// The content of the value as an `Int64`, or `nil` if the value is not an integer that fits.
    @inlinable
    public var int64: Int64? {
        unsafe.int64
    }

    /// The content of the value as an `Int`, or `nil` if the value is not an integer that fits.
    @inlinable
    public var int: Int? {
        unsafe.int
    }

    /// The content of the value as a `UInt`, or `nil` if the value is not an integer that fits.
    @inlinable
    public var uint: UInt? {
        unsafe.uint
    }

    /// The content of the value as a `Double`, or `nil` if the value is not a real number.
    ///
    /// Integers are not converted. Use ``double`` to read any number as a `Double`.
    @inlinable
    public var real: Double? {
        unsafe.real
    }

    /// The content of the value converted to a `Double`, or `nil` if the value is not a number.
    @inlinable
    public var double: Double? {
        unsafe.double
    }

    /// The content of the value as a `String`, or `nil` if the value is not a string.
    ///
    /// Reading this property copies the string's bytes. To inspect them in place, use
    /// ``withUTF8(_:)``.
    @inlinable
    public var string: String? {
        unsafe.string
    }

    /// The content of the value as a raw string, or `nil` if the value is not a raw string.
    @inlinable
    public var rawString: String? {
        unsafe.rawString
    }

    /// Calls a closure with the UTF-8 bytes of the string or raw string.
    ///
    /// The bytes are followed by a null terminator and are only valid for the duration of the call.
    /// - Parameter body: A closure that takes the bytes.
    /// - Returns: The value that `body` returns, or `nil` if the value is neither a string nor a
    ///   raw string.
    /// - Throws: The error that `body` throws.
    @inlinable
    public func withUTF8<Result, Failure: Error>(
        _ body: (UnsafeBufferPointer<UInt8>) throws(Failure) -> Result
    ) throws(Failure) -> Result? {
        guard let bytes = unsafe.utf8 ?? unsafe.rawUTF8 else { return nil }
        return try body(bytes)
    }

    /// The length of the value's content.
    ///
    /// The length is the number of UTF-8 bytes in a string or raw string, the number of elements in
    /// an array, or the number of key-value pairs in an object. It has no meaning for other types.
    @inlinable
    public var count: Int {
        unsafe.count
    }

    /// Whether the value is a string whose UTF-8 bytes equal the given string's.
    /// - Parameter string: The string to compare with.
    /// - Returns: `true` if the value is a string with the same content.
    @inlinable
    public func equals(_ string: String) -> Bool {
        unsafe.equals(string)
    }

    /// The elements of the array, or `nil` if the value is not an array.
    @inlinable
    public var array: JSONArray? {
        isArray ? JSONArray(document, ptr) : nil
    }

    /// The key-value pairs of the object, or `nil` if the value is not an object.
    @inlinable
    public var object: JSONObject? {
        isObject ? JSONObject(document, ptr) : nil
    }

    /// The element at the given position of the array.
    ///
    /// If the array is flat, meaning that none of its elements is a container, this is a constant
    /// time operation. Otherwise the elements before `index` are traversed.
    /// - Parameter index: The position of the element.
    /// - Returns: The element, or `nil` if the value is not an array or `index` is out of bounds.
    @inlinable
    public subscript(index: Int) -> JSONValue? {
        guard let value = unsafe[index] else { return nil }
        return JSONValue(document, value.ptr)
    }

    /// The value for the given key of the object.
    ///
    /// The object is searched linearly. If the object has duplicate keys, the first match is returned.
    /// - Parameter key: The key to look up.
    /// - Returns: The value, or `nil` if the value is not an object or has no such key.
    @inlinable
    public subscript(key: String) -> JSONValue? {
        guard let value = unsafe[key] else { return nil }
        return JSONValue(document, value.ptr)
    }

    /// Returns the value as a string of JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The JSON text.
    /// - Throws: ``JSONWriteError`` if the value cannot be written.
    public func jsonString(options: JSONWriteOptions = []) throws(JSONWriteError) -> String {
        try unsafe.jsonString(options: options)
    }

    /// Returns the value as UTF-8 encoded JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The bytes of the JSON text.
    /// - Throws: ``JSONWriteError`` if the value cannot be written.
    public func jsonBytes(options: JSONWriteOptions = []) throws(JSONWriteError) -> [UInt8] {
        try unsafe.jsonBytes(options: options)
    }

    /// Write the value as JSON text to a file, replacing the file if it exists.
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - options: Options that control how the text is written.
    /// - Throws: ``JSONWriteError`` if the value cannot be written.
    public func write(toFile path: String, options: JSONWriteOptions = []) throws(JSONWriteError) {
        try unsafe.write(toFile: path, options: options)
    }
}
