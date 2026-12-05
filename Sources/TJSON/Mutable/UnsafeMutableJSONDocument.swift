/// An unmanaged, mutable JSON document.
///
/// An `UnsafeMutableJSONDocument` owns the memory of every value created from it, but it is not
/// reference counted: you must call ``free()`` exactly once when you are done with it, and you must
/// not use the document or any of its values afterwards. Prefer ``MutableJSONDocument`` unless you
/// need to avoid reference counting.
///
/// Values are allocated from the document's memory pools and are only released when the whole
/// document is freed, so removing a value from a container does not reclaim its memory.
@frozen
public struct UnsafeMutableJSONDocument {

    @usableFromInline
    let ptr: MutDocPtr

    @inlinable
    init(_ ptr: MutDocPtr) {
        self.ptr = ptr
    }

    /// Create an empty mutable document.
    /// - Parameter allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    /// - Returns: The document, or `nil` if memory allocation failed. You are responsible for
    ///   calling ``free()`` on it.
    public static func make(allocator: JSONAllocator? = nil) -> UnsafeMutableJSONDocument? {
        mutDocNew(allocator).map(UnsafeMutableJSONDocument.init)
    }

    /// Create a mutable copy of an immutable document.
    /// - Parameters:
    ///   - document: The document to copy.
    ///   - allocator: The allocator for the new document's memory, or `nil` to use the default allocator.
    /// - Returns: The copy, or `nil` if memory allocation failed. You are responsible for calling
    ///   ``free()`` on it.
    public static func make(copying document: UnsafeJSONDocument, allocator: JSONAllocator? = nil) -> UnsafeMutableJSONDocument? {
        docMutCopy(document.ptr, allocator).map(UnsafeMutableJSONDocument.init)
    }

    /// Create a copy of the document.
    /// - Parameter allocator: The allocator for the new document's memory, or `nil` to use the default allocator.
    /// - Returns: The copy, or `nil` if memory allocation failed. You are responsible for calling
    ///   ``free()`` on it.
    public func copy(allocator: JSONAllocator? = nil) -> UnsafeMutableJSONDocument? {
        mutDocMutCopy(ptr, allocator).map(UnsafeMutableJSONDocument.init)
    }

    /// Create an immutable copy of the document.
    /// - Parameter allocator: The allocator for the new document's memory, or `nil` to use the default allocator.
    /// - Returns: The copy, or `nil` if the document has no root or memory allocation failed. You
    ///   are responsible for calling `free()` on it.
    public func immutableCopy(allocator: JSONAllocator? = nil) -> UnsafeJSONDocument? {
        mutDocImutCopy(ptr, allocator).map(UnsafeJSONDocument.init)
    }

    /// Free the document and all of its values.
    ///
    /// The document and every value obtained from it are invalid after this call.
    public func free() {
        mutDocFree(ptr)
    }

    /// The root value of the document, or `nil` if the document is empty.
    @inlinable
    public var root: UnsafeMutableJSONValue? {
        get {
            ptr.pointee.root.map(UnsafeMutableJSONValue.init)
        }
        nonmutating set {
            ptr.pointee.root = newValue?.ptr
        }
    }

    /// Set the size of the memory chunks from which the document allocates copied strings.
    ///
    /// Call this before creating values to reserve memory for them up front.
    /// - Parameter byteCount: The size of the next chunk in bytes.
    /// - Returns: `false` if `byteCount` is zero or too large.
    @discardableResult
    public func setStringPoolSize(_ byteCount: Int) -> Bool {
        mutDocSetStrPoolSize(ptr, byteCount)
    }

    /// Set the size of the memory chunks from which the document allocates values.
    ///
    /// Call this before creating values to reserve memory for them up front.
    /// - Parameter valueCount: The number of values that the next chunk can hold.
    /// - Returns: `false` if `valueCount` is zero or too large.
    @discardableResult
    public func setValuePoolSize(_ valueCount: Int) -> Bool {
        mutDocSetValPoolSize(ptr, valueCount)
    }

    /// Create a `null` value.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeNull() -> UnsafeMutableJSONValue? {
        mutNull(ptr).map(UnsafeMutableJSONValue.init)
    }

    /// Create a boolean value.
    /// - Parameter value: The content of the value.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeBool(_ value: Bool) -> UnsafeMutableJSONValue? {
        mutBool(ptr, value).map(UnsafeMutableJSONValue.init)
    }

    /// Create an unsigned integer value.
    /// - Parameter value: The content of the value.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeUnsignedInteger(_ value: UInt64) -> UnsafeMutableJSONValue? {
        mutUInt(ptr, value).map(UnsafeMutableJSONValue.init)
    }

    /// Create a signed integer value.
    /// - Parameter value: The content of the value.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeInteger(_ value: Int64) -> UnsafeMutableJSONValue? {
        mutSInt(ptr, value).map(UnsafeMutableJSONValue.init)
    }

    /// Create a real number value.
    /// - Parameter value: The content of the value.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeReal(_ value: Double) -> UnsafeMutableJSONValue? {
        mutDouble(ptr, value).map(UnsafeMutableJSONValue.init)
    }

    /// Create a real number value that is written with single precision.
    /// - Parameter value: The content of the value.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeReal(_ value: Float) -> UnsafeMutableJSONValue? {
        mutFloat(ptr, value).map(UnsafeMutableJSONValue.init)
    }

    /// Create a string value. The string is copied into the document.
    /// - Parameter string: The content of the value.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    @_disfavoredOverload
    public func makeString(_ string: String) -> UnsafeMutableJSONValue? {
        var string = string
        return string.withUTF8 { mutStrncpy(ptr, $0.baseAddress ?? emptyUTF8, $0.count) }.map(UnsafeMutableJSONValue.init)
    }

    /// Create a string value from UTF-8 bytes. The bytes are copied into the document.
    /// - Parameter utf8: The UTF-8 bytes of the string.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeString(utf8: UnsafeBufferPointer<UInt8>) -> UnsafeMutableJSONValue? {
        mutStrncpy(ptr, utf8.baseAddress ?? emptyUTF8, utf8.count).map(UnsafeMutableJSONValue.init)
    }

    /// Create a string value that refers to memory you manage.
    ///
    /// The bytes are not copied, so they must stay valid and unchanged for as long as the document
    /// is in use.
    /// - Parameter utf8: The UTF-8 bytes of the string.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeString(utf8NoCopy utf8: UnsafeBufferPointer<UInt8>) -> UnsafeMutableJSONValue? {
        mutStrn(ptr, utf8.baseAddress ?? emptyUTF8, utf8.count).map(UnsafeMutableJSONValue.init)
    }

    /// Create a string value from a string literal, without copying it.
    ///
    /// A short literal that needs no escaping is marked so that it is written without being checked.
    /// - Parameter string: The content of the value.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeString(_ string: StaticString) -> UnsafeMutableJSONValue? {
        guard string.hasPointerRepresentation else { return makeString(string.description) }
        guard let val = mutStrn(ptr, string.utf8Start, string.utf8CodeUnitCount) else { return nil }
        if isStrNoEsc(string.utf8Start, string.utf8CodeUnitCount) { val.setStrNoEsc(true) }
        return UnsafeMutableJSONValue(val)
    }

    /// Create a raw string value. The text is copied into the document.
    ///
    /// A raw string is written to JSON text exactly as it is, without quotes or escaping.
    /// - Parameter text: The content of the value.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeRaw(_ text: String) -> UnsafeMutableJSONValue? {
        var text = text
        return text.withUTF8 { mutRawncpy(ptr, $0.baseAddress ?? emptyUTF8, $0.count) }.map(UnsafeMutableJSONValue.init)
    }

    /// Create a raw string value from UTF-8 bytes. The bytes are copied into the document.
    ///
    /// A raw string is written to JSON text exactly as it is, without quotes or escaping.
    /// - Parameter utf8: The UTF-8 bytes of the raw string.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeRaw(utf8: UnsafeBufferPointer<UInt8>) -> UnsafeMutableJSONValue? {
        mutRawncpy(ptr, utf8.baseAddress ?? emptyUTF8, utf8.count).map(UnsafeMutableJSONValue.init)
    }

    /// Create a raw string value that refers to memory you manage.
    ///
    /// A raw string is written to JSON text exactly as it is, without quotes or escaping. The bytes
    /// are not copied, so they must stay valid and unchanged for as long as the document is in use.
    /// - Parameter utf8: The UTF-8 bytes of the raw string.
    /// - Returns: The value, or `nil` if memory allocation failed.
    @inlinable
    public func makeRaw(utf8NoCopy utf8: UnsafeBufferPointer<UInt8>) -> UnsafeMutableJSONValue? {
        mutRawn(ptr, utf8.baseAddress ?? emptyUTF8, utf8.count).map(UnsafeMutableJSONValue.init)
    }

    /// Create an empty array.
    /// - Returns: The array, or `nil` if memory allocation failed.
    @inlinable
    public func makeArray() -> UnsafeMutableJSONArray? {
        mutArr(ptr).map(UnsafeMutableJSONArray.init)
    }

    /// Create an array of booleans.
    /// - Parameter values: The elements of the array.
    /// - Returns: The array, or `nil` if memory allocation failed.
    public func makeArray(_ values: UnsafeBufferPointer<Bool>) -> UnsafeMutableJSONArray? {
        mutArrWithBool(ptr, values.baseAddress, values.count).map(UnsafeMutableJSONArray.init)
    }

    /// Create an array of signed integers.
    /// - Parameter values: The elements of the array.
    /// - Returns: The array, or `nil` if memory allocation failed.
    public func makeArray<Integer: FixedWidthInteger & SignedInteger>(_ values: UnsafeBufferPointer<Integer>) -> UnsafeMutableJSONArray? {
        mutArrWithSInt(ptr, values.baseAddress, values.count).map(UnsafeMutableJSONArray.init)
    }

    /// Create an array of unsigned integers.
    /// - Parameter values: The elements of the array.
    /// - Returns: The array, or `nil` if memory allocation failed.
    public func makeArray<Integer: FixedWidthInteger & UnsignedInteger>(_ values: UnsafeBufferPointer<Integer>) -> UnsafeMutableJSONArray? {
        mutArrWithUInt(ptr, values.baseAddress, values.count).map(UnsafeMutableJSONArray.init)
    }

    /// Create an array of real numbers.
    /// - Parameter values: The elements of the array.
    /// - Returns: The array, or `nil` if memory allocation failed.
    public func makeArray(_ values: UnsafeBufferPointer<Double>) -> UnsafeMutableJSONArray? {
        mutArrWithDouble(ptr, values.baseAddress, values.count).map(UnsafeMutableJSONArray.init)
    }

    /// Create an array of real numbers that are written with single precision.
    /// - Parameter values: The elements of the array.
    /// - Returns: The array, or `nil` if memory allocation failed.
    public func makeArray(_ values: UnsafeBufferPointer<Float>) -> UnsafeMutableJSONArray? {
        mutArrWithFloat(ptr, values.baseAddress, values.count).map(UnsafeMutableJSONArray.init)
    }

    /// Create an array of strings. The strings are copied into the document.
    /// - Parameter strings: The elements of the array.
    /// - Returns: The array, or `nil` if memory allocation failed.
    public func makeArray(_ strings: some Sequence<String>) -> UnsafeMutableJSONArray? {
        guard let array = makeArray() else { return nil }
        for string in strings {
            guard let value = makeString(string) else { return nil }
            array.append(value)
        }
        return array
    }

    /// Create an array of strings from UTF-8 bytes. The bytes are copied into the document.
    /// - Parameter strings: The UTF-8 bytes of each element of the array.
    /// - Returns: The array, or `nil` if memory allocation failed.
    public func makeArray(utf8 strings: UnsafeBufferPointer<UnsafeBufferPointer<UInt8>>) -> UnsafeMutableJSONArray? {
        mutArrWithUTF8(ptr, strings.baseAddress, strings.count, true).map(UnsafeMutableJSONArray.init)
    }

    /// Create an array of strings that refer to memory you manage.
    ///
    /// The bytes are not copied, so they must stay valid and unchanged for as long as the document
    /// is in use.
    /// - Parameter strings: The UTF-8 bytes of each element of the array.
    /// - Returns: The array, or `nil` if memory allocation failed.
    public func makeArray(utf8NoCopy strings: UnsafeBufferPointer<UnsafeBufferPointer<UInt8>>) -> UnsafeMutableJSONArray? {
        mutArrWithUTF8(ptr, strings.baseAddress, strings.count, false).map(UnsafeMutableJSONArray.init)
    }

    /// Create an empty object.
    /// - Returns: The object, or `nil` if memory allocation failed.
    @inlinable
    public func makeObject() -> UnsafeMutableJSONObject? {
        mutObj(ptr).map(UnsafeMutableJSONObject.init)
    }

    /// Create an object whose keys and values are strings that refer to memory you manage.
    ///
    /// The bytes are not copied, so they must stay valid and unchanged for as long as the document
    /// is in use.
    /// - Parameter pairs: The UTF-8 bytes of the key and of the value of each pair of the object.
    /// - Returns: The object, or `nil` if memory allocation failed.
    public func makeObject(
        utf8NoCopy pairs: UnsafeBufferPointer<(key: UnsafeBufferPointer<UInt8>, value: UnsafeBufferPointer<UInt8>)>
    ) -> UnsafeMutableJSONObject? {
        mutObjWithUTF8(ptr, pairs.baseAddress, pairs.count).map(UnsafeMutableJSONObject.init)
    }

    /// Create a value with the given content.
    /// - Parameter element: The content of the value. Strings are copied into the document, and
    ///   values from other documents are copied deeply.
    /// - Returns: The value, or `nil` if memory allocation failed.
    public func make(_ element: JSONElement) -> UnsafeMutableJSONValue? {
        materialize(element, ptr).map(UnsafeMutableJSONValue.init)
    }

    /// Create a deep copy of a value from an immutable document.
    /// - Parameter value: The value to copy.
    /// - Returns: The copy, which belongs to this document, or `nil` if memory allocation failed.
    public func copy(_ value: UnsafeJSONValue) -> UnsafeMutableJSONValue? {
        valMutCopy(ptr, value.ptr).map(UnsafeMutableJSONValue.init)
    }

    /// Create a deep copy of a value from this or another mutable document.
    /// - Parameter value: The value to copy.
    /// - Returns: The copy, which belongs to this document, or `nil` if memory allocation failed.
    public func copy(_ value: UnsafeMutableJSONValue) -> UnsafeMutableJSONValue? {
        mutValMutCopy(ptr, value.ptr).map(UnsafeMutableJSONValue.init)
    }
}
