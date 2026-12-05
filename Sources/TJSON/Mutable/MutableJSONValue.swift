/// A value inside a mutable JSON document.
///
/// A `MutableJSONValue` keeps its document alive, so it is always safe to use. A value that has been
/// removed from its container stays readable, but it is no longer part of the document's content.
@frozen
public struct MutableJSONValue {

    /// The document that contains the value.
    public let document: MutableJSONDocument

    @usableFromInline
    let ptr: MutValPtr

    @inlinable
    init(_ document: MutableJSONDocument, _ ptr: MutValPtr) {
        self.document = document
        self.ptr = ptr
    }

    @inlinable
    var unsafe: UnsafeMutableJSONValue {
        UnsafeMutableJSONValue(ptr)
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
        _ body: (UnsafeMutableJSONValue) throws(Failure) -> Result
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

    /// The tag of the value, which combines its type and subtype.
    @inlinable
    public var tag: UInt8 {
        unsafe.tag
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
    /// The bytes are only valid for the duration of the call, and the document must not be changed
    /// during it.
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

    /// Whether the value and another value have the same content.
    ///
    /// Containers are compared recursively. Objects are equal if they have the same key-value pairs
    /// in any order, and numbers are equal if they have the same type and value.
    /// - Parameter other: The value to compare with.
    /// - Returns: `true` if the values are equal.
    public func isEqual(to other: MutableJSONValue) -> Bool {
        unsafeMutEquals(ptr, other.ptr)
    }

    /// The elements of the array, or `nil` if the value is not an array.
    @inlinable
    public var array: MutableJSONArray? {
        isArray ? MutableJSONArray(document, ptr) : nil
    }

    /// The key-value pairs of the object, or `nil` if the value is not an object.
    @inlinable
    public var object: MutableJSONObject? {
        isObject ? MutableJSONObject(document, ptr) : nil
    }

    /// The element at the given position of the array.
    ///
    /// The elements before `index` are traversed, so prefer iteration over repeated subscripting.
    /// - Parameter index: The position of the element.
    /// - Returns: The element, or `nil` if the value is not an array or `index` is out of bounds.
    @inlinable
    public subscript(index: Int) -> MutableJSONValue? {
        guard let value = mutArrGet(ptr, index) else { return nil }
        return MutableJSONValue(document, value)
    }

    /// The value for the given key of the object.
    ///
    /// The object is searched linearly. If the object has duplicate keys, the first match is returned.
    /// - Parameter key: The key to look up.
    /// - Returns: The value, or `nil` if the value is not an object or has no such key.
    @inlinable
    public subscript(key: String) -> MutableJSONValue? {
        guard let value = unsafe[key] else { return nil }
        return MutableJSONValue(document, value.ptr)
    }

    /// Replace the content of the value, in place.
    ///
    /// The value keeps its position in its container. If the value was an array or an object, its
    /// elements or pairs are no longer part of the document's content.
    /// - Parameter element: The new content.
    public func set(_ element: JSONElement) {
        switch element {
        case .null:
            ptr.setNull()
        case let .bool(value):
            ptr.setBool(value)
        case let .unsignedInteger(value):
            ptr.setUInt(value)
        case let .integer(value):
            if value < 0 {
                ptr.setSInt(value)
            } else {
                ptr.setUInt(UInt64(value))
            }
        case let .real(value):
            ptr.setDouble(value)
        default:
            let fresh = allocated(materialize(element, document.ptr))
            ptr.pointee.tag = fresh.pointee.tag
            ptr.pointee.uni = fresh.pointee.uni
        }
    }

    /// Set the number of digits after the decimal point with which the real number is written.
    ///
    /// This overrides ``JSONWriteOptions/fixedPrecision(_:)`` for this value.
    /// - Parameter digits: The maximum number of digits after the decimal point, from 1 to 15, or
    ///   `0` to write the shortest text that reads back as the same number.
    /// - Returns: `false` if the value is not a real number.
    @discardableResult
    public func setFixedPrecision(_ digits: Int) -> Bool {
        unsafe.setFixedPrecision(digits)
    }

    /// Set whether the real number is written with single precision.
    ///
    /// This overrides ``JSONWriteOptions/singlePrecision`` for this value.
    /// - Parameter singlePrecision: Whether to write the number as a `Float`.
    /// - Returns: `false` if the value is not a real number.
    @discardableResult
    public func setSinglePrecision(_ singlePrecision: Bool) -> Bool {
        unsafe.setSinglePrecision(singlePrecision)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String) -> MutableJSONValue? {
        guard let value = unsafe.value(atPointer: pointer) else { return nil }
        return MutableJSONValue(document, value.ptr)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(pointer: String) throws(JSONPointerError) -> MutableJSONValue {
        try MutableJSONValue(document, unsafe.resolve(pointer: pointer).ptr)
    }

    /// Insert new content at the location that a JSON Pointer refers to, relative to this value.
    ///
    /// If the location is an array index, the content is inserted before the element at that index;
    /// the index `-` appends to the array. If the location is an object key, a new pair is added.
    /// - Parameters:
    ///   - element: The content to insert.
    ///   - pointer: The JSON Pointer. It must not be empty.
    ///   - createParents: Whether to create the objects that are missing along the path.
    /// - Throws: ``JSONPointerError`` if the content cannot be inserted.
    public func add(_ element: JSONElement, atPointer pointer: String, createParents: Bool = true) throws(JSONPointerError) {
        let value = UnsafeMutableJSONValue(allocated(materialize(element, document.ptr)))
        try unsafe.add(value, atPointer: pointer, in: document.storage, createParents: createParents)
    }

    /// Set the content at the location that a JSON Pointer refers to, relative to this value.
    ///
    /// Unlike ``add(_:atPointer:createParents:)``, an existing array element or object pair at the
    /// location is replaced.
    /// - Parameters:
    ///   - element: The new content, or `nil` to remove the existing value.
    ///   - pointer: The JSON Pointer. It must not be empty.
    ///   - createParents: Whether to create the objects that are missing along the path.
    /// - Throws: ``JSONPointerError`` if the content cannot be set.
    public func set(_ element: JSONElement?, atPointer pointer: String, createParents: Bool = true) throws(JSONPointerError) {
        let value = element.map { UnsafeMutableJSONValue(allocated(materialize($0, document.ptr))) }
        try unsafe.set(value, atPointer: pointer, in: document.storage, createParents: createParents)
    }

    /// Replace the existing value at the location that a JSON Pointer refers to, relative to this value.
    /// - Parameters:
    ///   - pointer: The JSON Pointer. It must not be empty.
    ///   - element: The new content.
    /// - Returns: The replaced value, which is no longer part of the document's content.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func replace(atPointer pointer: String, with element: JSONElement) throws(JSONPointerError) -> MutableJSONValue {
        let value = UnsafeMutableJSONValue(allocated(materialize(element, document.ptr)))
        return try MutableJSONValue(document, unsafe.replace(atPointer: pointer, with: value).ptr)
    }

    /// Remove the value at the location that a JSON Pointer refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer. It must not be empty.
    /// - Returns: The removed value, which is no longer part of the document's content.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func remove(atPointer pointer: String) throws(JSONPointerError) -> MutableJSONValue {
        try MutableJSONValue(document, unsafe.remove(atPointer: pointer).ptr)
    }

    /// Returns a new document that is the result of applying a JSON Patch (RFC 6902) to this value.
    ///
    /// This value is not modified.
    /// - Parameter patch: The patch, which must be an array of operations.
    /// - Returns: The patched document.
    /// - Throws: ``JSONPatchError`` if the patch is invalid or an operation fails.
    public func applyingPatch(_ patch: JSONElement) throws(JSONPatchError) -> MutableJSONDocument {
        try applyPatch(patch, to: ptr)
    }

    /// Returns a new document that is the result of applying a JSON Merge Patch (RFC 7396) to this
    /// value.
    ///
    /// This value is not modified.
    /// - Parameter patch: The merge patch.
    /// - Returns: The patched document.
    public func applyingMergePatch(_ patch: JSONElement) -> MutableJSONDocument {
        applyMergePatch(patch, to: ptr)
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

extension MutableJSONValue: Equatable {

    /// Returns whether two values have the same content.
    ///
    /// Containers are compared recursively. Objects are equal if they have the same key-value pairs
    /// in any order, and numbers are equal if they have the same type and value.
    public static func == (lhs: MutableJSONValue, rhs: MutableJSONValue) -> Bool {
        unsafeMutEquals(lhs.ptr, rhs.ptr)
    }
}
