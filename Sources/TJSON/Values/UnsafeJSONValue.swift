/// An unmanaged reference to a value inside an immutable JSON document.
///
/// An `UnsafeJSONValue` is a thin wrapper around a pointer into the document's memory, and reading
/// through it costs nothing more than the pointer dereference. It does not keep the document alive:
/// the value is only valid until its document is freed, and using it after that is undefined
/// behavior. Prefer ``JSONValue`` unless you need to avoid reference counting.
@frozen
public struct UnsafeJSONValue: @unchecked Sendable {

    @usableFromInline
    let ptr: ValPtr

    @inlinable
    init(_ ptr: ValPtr) {
        self.ptr = ptr
    }

    /// The type of the value.
    @inlinable
    public var type: JSONType {
        JSONType(rawValue: ptr.typeBits).unsafelyUnwrapped
    }

    /// The subtype of the value.
    @inlinable
    public var subtype: JSONSubtype {
        JSONSubtype(rawValue: ptr.subtypeBits)
    }

    /// The tag of the value, which combines its type and subtype.
    @inlinable
    public var tag: UInt8 {
        ptr.tagBits
    }

    /// A description of the value's type, such as `"string"`, `"uint"` or `"array"`.
    public var typeDescription: String {
        rawTypeDescription(ptr.tagBits)
    }

    /// Whether the value is a raw string.
    @inlinable
    public var isRaw: Bool {
        ptr.typeBits == 1
    }

    /// Whether the value is `null`.
    @inlinable
    public var isNull: Bool {
        ptr.typeBits == 2
    }

    /// Whether the value is `true`.
    @inlinable
    public var isTrue: Bool {
        ptr.tagBits == 3 | 8
    }

    /// Whether the value is `false`.
    @inlinable
    public var isFalse: Bool {
        ptr.tagBits == 3
    }

    /// Whether the value is a boolean.
    @inlinable
    public var isBool: Bool {
        ptr.typeBits == 3
    }

    /// Whether the value is an unsigned integer.
    @inlinable
    public var isUnsignedInteger: Bool {
        ptr.tagBits == 4
    }

    /// Whether the value is a signed integer.
    @inlinable
    public var isSignedInteger: Bool {
        ptr.tagBits == 4 | 8
    }

    /// Whether the value is an integer, signed or unsigned.
    @inlinable
    public var isInteger: Bool {
        ptr.tagBits & ~8 == 4
    }

    /// Whether the value is a real number.
    @inlinable
    public var isReal: Bool {
        ptr.tagBits == 4 | 16
    }

    /// Whether the value is a number, either an integer or a real number.
    @inlinable
    public var isNumber: Bool {
        ptr.typeBits == 4
    }

    /// Whether the value is a string.
    @inlinable
    public var isString: Bool {
        ptr.typeBits == 5
    }

    /// Whether the value is an array.
    @inlinable
    public var isArray: Bool {
        ptr.typeBits == 6
    }

    /// Whether the value is an object.
    @inlinable
    public var isObject: Bool {
        ptr.typeBits == 7
    }

    /// Whether the value is a container, either an array or an object.
    @inlinable
    public var isContainer: Bool {
        ptr.isContainer
    }

    /// The boolean content of the value, or `nil` if the value is not a boolean.
    @inlinable
    public var bool: Bool? {
        isBool ? ptr.tagBits & 8 != 0 : nil
    }

    /// The content of the value as a `UInt64`, or `nil` if the value is not an integer that fits.
    @inlinable
    public var uint64: UInt64? {
        let tag = ptr.tagBits
        if tag == 4 { return ptr.u64 }
        if tag == 4 | 8, ptr.i64 >= 0 { return ptr.u64 }
        return nil
    }

    /// The content of the value as an `Int64`, or `nil` if the value is not an integer that fits.
    @inlinable
    public var int64: Int64? {
        let tag = ptr.tagBits
        if tag == 4 | 8 { return ptr.i64 }
        if tag == 4, ptr.i64 >= 0 { return ptr.i64 }
        return nil
    }

    /// The content of the value as an `Int`, or `nil` if the value is not an integer that fits.
    @inlinable
    public var int: Int? {
        guard let value = int64 else { return nil }
        return Int(exactly: value)
    }

    /// The content of the value as a `UInt`, or `nil` if the value is not an integer that fits.
    @inlinable
    public var uint: UInt? {
        guard let value = uint64 else { return nil }
        return UInt(exactly: value)
    }

    /// The content of the value as a `Double`, or `nil` if the value is not a real number.
    ///
    /// Integers are not converted. Use ``double`` to read any number as a `Double`.
    @inlinable
    public var real: Double? {
        isReal ? ptr.f64 : nil
    }

    /// The content of the value converted to a `Double`, or `nil` if the value is not a number.
    @inlinable
    public var double: Double? {
        let tag = ptr.tagBits
        if tag == 4 | 16 { return ptr.f64 }
        if tag == 4 | 8 { return Double(ptr.i64) }
        if tag == 4 { return Double(ptr.u64) }
        return nil
    }

    /// The unsigned integer stored in the value, without checking the value's type.
    ///
    /// The result is the stored 64 bits reinterpreted as a `UInt64`. It is only meaningful if the
    /// value is an integer.
    @inlinable
    public var uncheckedUInt64: UInt64 {
        ptr.u64
    }

    /// The signed integer stored in the value, without checking the value's type.
    ///
    /// The result is the stored 64 bits reinterpreted as an `Int64`. It is only meaningful if the
    /// value is an integer.
    @inlinable
    public var uncheckedInt64: Int64 {
        ptr.i64
    }

    /// The real number stored in the value, without checking the value's type.
    ///
    /// The result is the stored 64 bits reinterpreted as a `Double`. It is only meaningful if the
    /// value is a real number.
    @inlinable
    public var uncheckedReal: Double {
        ptr.f64
    }

    /// The content of the value as a `String`, or `nil` if the value is not a string.
    ///
    /// Reading this property copies the string's bytes. To inspect them in place, use ``utf8``.
    @inlinable
    public var string: String? {
        guard isString, let str = ptr.str else { return nil }
        return String(decoding: UnsafeBufferPointer(start: str, count: ptr.len), as: UTF8.self)
    }

    /// The UTF-8 bytes of the string, or `nil` if the value is not a string.
    ///
    /// The bytes are stored in the document and are followed by a null terminator. They are valid
    /// until the document is freed.
    @inlinable
    public var utf8: UnsafeBufferPointer<UInt8>? {
        guard isString, let str = ptr.str else { return nil }
        return UnsafeBufferPointer(start: str, count: ptr.len)
    }

    /// The content of the value as a raw string, or `nil` if the value is not a raw string.
    @inlinable
    public var rawString: String? {
        guard isRaw, let str = ptr.str else { return nil }
        return String(decoding: UnsafeBufferPointer(start: str, count: ptr.len), as: UTF8.self)
    }

    /// The UTF-8 bytes of the raw string, or `nil` if the value is not a raw string.
    ///
    /// The bytes are stored in the document and are followed by a null terminator. They are valid
    /// until the document is freed.
    @inlinable
    public var rawUTF8: UnsafeBufferPointer<UInt8>? {
        guard isRaw, let str = ptr.str else { return nil }
        return UnsafeBufferPointer(start: str, count: ptr.len)
    }

    /// The length of the value's content.
    ///
    /// The length is the number of UTF-8 bytes in a string or raw string, the number of elements in
    /// an array, or the number of key-value pairs in an object. It has no meaning for other types.
    @inlinable
    public var count: Int {
        ptr.len
    }

    /// Whether the value is a string whose UTF-8 bytes equal the given string's.
    /// - Parameter string: The string to compare with.
    /// - Returns: `true` if the value is a string with the same content.
    @inlinable
    public func equals(_ string: String) -> Bool {
        guard isString else { return false }
        var string = string
        return string.withUTF8 { ptr.equalsBytes($0.baseAddress, $0.count) }
    }

    /// Whether the value is a string whose UTF-8 bytes equal the given bytes.
    /// - Parameter utf8: The bytes to compare with.
    /// - Returns: `true` if the value is a string with the same content.
    @inlinable
    public func equals(utf8: UnsafeBufferPointer<UInt8>) -> Bool {
        isString && ptr.equalsBytes(utf8.baseAddress, utf8.count)
    }

    /// The elements of the array, or `nil` if the value is not an array.
    @inlinable
    public var array: UnsafeJSONArray? {
        isArray ? UnsafeJSONArray(ptr) : nil
    }

    /// The key-value pairs of the object, or `nil` if the value is not an object.
    @inlinable
    public var object: UnsafeJSONObject? {
        isObject ? UnsafeJSONObject(ptr) : nil
    }

    /// The element at the given position of the array.
    ///
    /// If the array is flat, meaning that none of its elements is a container, this is a constant
    /// time operation. Otherwise the elements before `index` are traversed.
    /// - Parameter index: The position of the element.
    /// - Returns: The element, or `nil` if the value is not an array or `index` is out of bounds.
    @inlinable
    public subscript(index: Int) -> UnsafeJSONValue? {
        guard _fastPath(isArray) else { return nil }
        return UnsafeJSONArray(ptr)[index]
    }

    /// The value for the given key of the object.
    ///
    /// The object is searched linearly. If the object has duplicate keys, the first match is returned.
    /// - Parameter key: The key to look up.
    /// - Returns: The value, or `nil` if the value is not an object or has no such key.
    @inlinable
    public subscript(key: String) -> UnsafeJSONValue? {
        guard _fastPath(isObject) else { return nil }
        return UnsafeJSONObject(ptr)[key]
    }
}

func rawTypeDescription(_ tag: UInt8) -> String {
    switch tag {
    case typeRaw | subtypeNone: "raw"
    case typeNull | subtypeNone: "null"
    case typeStr | subtypeNone: "string"
    case typeStr | subtypeNoEsc: "string"
    case typeArr | subtypeNone: "array"
    case typeObj | subtypeNone: "object"
    case typeBool | subtypeTrue: "true"
    case typeBool | subtypeFalse: "false"
    case typeNum | subtypeUInt: "uint"
    case typeNum | subtypeSInt: "sint"
    case typeNum | subtypeReal: "real"
    default: "unknown"
    }
}
