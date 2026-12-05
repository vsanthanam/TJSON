/// An unmanaged reference to a value inside a mutable JSON document.
///
/// An `UnsafeMutableJSONValue` is a thin wrapper around a pointer into the document's memory. It
/// does not keep the document alive: the value is only valid until its document is freed, and
/// using it after that is undefined behavior. Prefer ``MutableJSONValue`` unless you need to avoid
/// reference counting.
///
/// A value can be the root of its document or a member of a single container. Adding one value to
/// two containers, or to the same container twice, corrupts the document; make a copy with
/// ``UnsafeMutableJSONDocument/copy(_:)-(UnsafeMutableJSONValue)`` instead.
@frozen
public struct UnsafeMutableJSONValue {

    @usableFromInline
    let ptr: MutValPtr

    @inlinable
    init(_ ptr: MutValPtr) {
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
        ptr.isRaw
    }

    /// Whether the value is `null`.
    @inlinable
    public var isNull: Bool {
        ptr.isNull
    }

    /// Whether the value is `true`.
    @inlinable
    public var isTrue: Bool {
        ptr.isTrue
    }

    /// Whether the value is `false`.
    @inlinable
    public var isFalse: Bool {
        ptr.isFalse
    }

    /// Whether the value is a boolean.
    @inlinable
    public var isBool: Bool {
        ptr.isBool
    }

    /// Whether the value is an unsigned integer.
    @inlinable
    public var isUnsignedInteger: Bool {
        ptr.isUInt
    }

    /// Whether the value is a signed integer.
    @inlinable
    public var isSignedInteger: Bool {
        ptr.isSInt
    }

    /// Whether the value is an integer, signed or unsigned.
    @inlinable
    public var isInteger: Bool {
        ptr.isInt
    }

    /// Whether the value is a real number.
    @inlinable
    public var isReal: Bool {
        ptr.isReal
    }

    /// Whether the value is a number, either an integer or a real number.
    @inlinable
    public var isNumber: Bool {
        ptr.isNum
    }

    /// Whether the value is a string.
    @inlinable
    public var isString: Bool {
        ptr.isStr
    }

    /// Whether the value is an array.
    @inlinable
    public var isArray: Bool {
        ptr.isArr
    }

    /// Whether the value is an object.
    @inlinable
    public var isObject: Bool {
        ptr.isObj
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
    /// The bytes are valid until the document is freed or the value is changed.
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
    /// The bytes are valid until the document is freed or the value is changed.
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
        return string.withUTF8 { ptr.equalsStrn($0.baseAddress, $0.count) }
    }

    /// Whether the value is a string whose UTF-8 bytes equal the given bytes.
    /// - Parameter utf8: The bytes to compare with.
    /// - Returns: `true` if the value is a string with the same content.
    @inlinable
    public func equals(utf8: UnsafeBufferPointer<UInt8>) -> Bool {
        isString && ptr.equalsStrn(utf8.baseAddress, utf8.count)
    }

    /// Whether the value and another value have the same content.
    ///
    /// Containers are compared recursively. Objects are equal if they have the same key-value pairs
    /// in any order, and numbers are equal if they have the same type and value.
    /// - Parameter other: The value to compare with.
    /// - Returns: `true` if the values are equal.
    public func isEqual(to other: UnsafeMutableJSONValue) -> Bool {
        unsafeMutEquals(ptr, other.ptr)
    }

    /// The elements of the array, or `nil` if the value is not an array.
    @inlinable
    public var array: UnsafeMutableJSONArray? {
        isArray ? UnsafeMutableJSONArray(ptr) : nil
    }

    /// The key-value pairs of the object, or `nil` if the value is not an object.
    @inlinable
    public var object: UnsafeMutableJSONObject? {
        isObject ? UnsafeMutableJSONObject(ptr) : nil
    }

    /// The element at the given position of the array.
    ///
    /// The elements before `index` are traversed, so prefer iteration over repeated subscripting.
    /// - Parameter index: The position of the element.
    /// - Returns: The element, or `nil` if the value is not an array or `index` is out of bounds.
    @inlinable
    public subscript(index: Int) -> UnsafeMutableJSONValue? {
        mutArrGet(ptr, index).map(UnsafeMutableJSONValue.init)
    }

    /// The value for the given key of the object.
    ///
    /// The object is searched linearly. If the object has duplicate keys, the first match is returned.
    /// - Parameter key: The key to look up.
    /// - Returns: The value, or `nil` if the value is not an object or has no such key.
    @inlinable
    public subscript(key: String) -> UnsafeMutableJSONValue? {
        var key = key
        return key.withUTF8 { mutObjGetn(ptr, $0.baseAddress ?? emptyUTF8, $0.count) }.map(UnsafeMutableJSONValue.init)
    }

    /// Change the value to `null`.
    @inlinable
    public func setNull() {
        ptr.setNull()
    }

    /// Change the value to a boolean.
    /// - Parameter value: The new content.
    @inlinable
    public func set(_ value: Bool) {
        ptr.setBool(value)
    }

    /// Change the value to an unsigned integer.
    /// - Parameter value: The new content.
    @inlinable
    public func set(_ value: UInt64) {
        ptr.setUInt(value)
    }

    /// Change the value to a signed integer.
    /// - Parameter value: The new content.
    @inlinable
    public func set(_ value: Int64) {
        ptr.setSInt(value)
    }

    /// Change the value to a signed integer.
    /// - Parameter value: The new content.
    @inlinable
    public func set(_ value: Int) {
        ptr.setSInt(Int64(value))
    }

    /// Change the value to a real number.
    /// - Parameter value: The new content.
    @inlinable
    public func set(_ value: Double) {
        ptr.setDouble(value)
    }

    /// Change the value to a real number that is written with single precision.
    /// - Parameter value: The new content.
    @inlinable
    public func set(_ value: Float) {
        ptr.setFloat(value)
    }

    /// Change the value to a string that refers to memory you manage.
    ///
    /// The bytes are not copied, so they must stay valid and unchanged for as long as the value
    /// refers to them.
    /// - Parameter utf8: The UTF-8 bytes of the string.
    @inlinable
    public func set(utf8NoCopy utf8: UnsafeBufferPointer<UInt8>) {
        ptr.setStrn(utf8.baseAddress ?? emptyUTF8, utf8.count)
    }

    /// Change the value to a string. The string is copied into the document.
    /// - Parameters:
    ///   - string: The new content.
    ///   - document: The document that the value belongs to.
    /// - Returns: `false` if memory allocation failed, in which case the value is unchanged.
    @inlinable
    @discardableResult
    public func set(_ string: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var string = string
        return string.withUTF8 { mutSetStrncpy(ptr, $0.baseAddress ?? emptyUTF8, $0.count, document.ptr) }
    }

    /// Change the value to a string. The bytes are copied into the document.
    /// - Parameters:
    ///   - utf8: The UTF-8 bytes of the string.
    ///   - document: The document that the value belongs to.
    /// - Returns: `false` if memory allocation failed, in which case the value is unchanged.
    @inlinable
    @discardableResult
    public func set(utf8: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutSetStrncpy(ptr, utf8.baseAddress ?? emptyUTF8, utf8.count, document.ptr)
    }

    /// Change the value to a raw string that refers to memory you manage.
    ///
    /// A raw string is written to JSON text exactly as it is, without quotes or escaping. The bytes
    /// are not copied, so they must stay valid and unchanged for as long as the value refers to them.
    /// - Parameter utf8: The UTF-8 bytes of the raw string.
    @inlinable
    public func set(rawUTF8NoCopy utf8: UnsafeBufferPointer<UInt8>) {
        ptr.setRaw(utf8.baseAddress ?? emptyUTF8, utf8.count)
    }

    /// Change the value to an empty array.
    ///
    /// Any elements or pairs that the value contained are detached from it.
    @inlinable
    public func setEmptyArray() {
        ptr.setArr(0)
    }

    /// Change the value to an empty object.
    ///
    /// Any elements or pairs that the value contained are detached from it.
    @inlinable
    public func setEmptyObject() {
        ptr.setObj(0)
    }

    /// Set whether the string can be written without checking it for characters that need escaping.
    ///
    /// Only mark a string this way if it consists solely of printable ASCII characters other than
    /// `"` and `\`.
    /// - Parameter noEscape: Whether the string needs no escaping.
    /// - Returns: `false` if the value is not a string.
    @inlinable
    @discardableResult
    public func setStringNeedsNoEscaping(_ noEscape: Bool) -> Bool {
        guard isString else { return false }
        ptr.setStrNoEsc(noEscape)
        return true
    }

    /// Set the number of digits after the decimal point with which the real number is written.
    ///
    /// This overrides ``JSONWriteOptions/fixedPrecision(_:)`` for this value.
    /// - Parameter digits: The maximum number of digits after the decimal point, from 1 to 15, or
    ///   `0` to write the shortest text that reads back as the same number.
    /// - Returns: `false` if the value is not a real number.
    @inlinable
    @discardableResult
    public func setFixedPrecision(_ digits: Int) -> Bool {
        guard isReal else { return false }
        ptr.setFpToFixed(Int32(truncatingIfNeeded: digits & 0xF))
        return true
    }

    /// Set whether the real number is written with single precision.
    ///
    /// This overrides ``JSONWriteOptions/singlePrecision`` for this value.
    /// - Parameter singlePrecision: Whether to write the number as a `Float`.
    /// - Returns: `false` if the value is not a real number.
    @inlinable
    @discardableResult
    public func setSinglePrecision(_ singlePrecision: Bool) -> Bool {
        guard isReal else { return false }
        ptr.setFpToFloat(singlePrecision)
        return true
    }
}

@usableFromInline
struct EmptyBytes: @unchecked Sendable {

    @usableFromInline
    let pointer: UnsafePointer<UInt8>

    init() {
        let memory = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        memory.initialize(to: 0)
        pointer = UnsafePointer(memory)
    }
}

@usableFromInline
let emptyBytes = EmptyBytes()

@usableFromInline
var emptyUTF8: UnsafePointer<UInt8> {
    emptyBytes.pointer
}
