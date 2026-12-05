/// An unmanaged, immutable JSON document.
///
/// An `UnsafeJSONDocument` owns the memory of every value read from a piece of JSON text, but it is
/// not reference counted: you must call ``free()`` exactly once when you are done with it, and you
/// must not use the document or any of its values afterwards. Prefer ``JSONDocument`` unless you need
/// to avoid reference counting.
@frozen
public struct UnsafeJSONDocument: @unchecked Sendable {

    @usableFromInline
    let ptr: DocPtr

    @inlinable
    init(_ ptr: DocPtr) {
        self.ptr = ptr
    }

    /// Read a JSON document from UTF-8 text.
    ///
    /// The input is copied, so it does not need to outlive the document.
    /// - Parameters:
    ///   - bytes: The UTF-8 encoded JSON text.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    /// - Returns: The document. You are responsible for calling ``free()`` on it.
    /// - Throws: ``JSONReadError`` if the text is not a valid JSON document.
    public static func read(
        _ bytes: UnsafeRawBufferPointer,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONReadError) -> UnsafeJSONDocument {
        var err = RawReadError()
        let flg = options.rawValue & ~rfInsitu
        guard let doc = readDocument(bytes.baseAddress, bytes.count, flg, allocator ?? .default, &err) else {
            throw JSONReadError(err)
        }
        return UnsafeJSONDocument(doc)
    }

    /// Read a JSON document from UTF-8 text in place, without copying the input.
    ///
    /// The reader modifies the buffer while it reads, and the document's strings point into it, so the
    /// buffer must outlive the document. The JSON text must be followed by at least
    /// ``paddingSize`` bytes of padding, which the reader overwrites.
    /// - Parameters:
    ///   - buffer: A buffer holding the JSON text followed by padding.
    ///   - count: The length of the JSON text in bytes, excluding the padding.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    /// - Returns: The document. You are responsible for calling ``free()`` on it.
    /// - Throws: ``JSONReadError`` if the text is not a valid JSON document.
    public static func read(
        inPlace buffer: UnsafeMutableRawBufferPointer,
        count: Int,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONReadError) -> UnsafeJSONDocument {
        var err = RawReadError()
        guard count >= 0, buffer.count >= count, buffer.count - count >= paddingSize else {
            throw JSONReadError(RawReadError(code: rcInvalidParameter, msg: .inputDataNull, pos: 0))
        }
        let flg = options.rawValue | rfInsitu
        (buffer.baseAddress.unsafelyUnwrapped + count).initializeMemory(as: UInt8.self, repeating: 0, count: paddingSize)
        guard let doc = readDocument(buffer.baseAddress, count, flg, allocator ?? .default, &err) else {
            throw JSONReadError(err)
        }
        return UnsafeJSONDocument(doc)
    }

    /// The number of padding bytes that must follow JSON text that is read in place.
    public static var paddingSize: Int {
        4
    }

    /// The root value of the document.
    @inlinable
    public var root: UnsafeJSONValue {
        UnsafeJSONValue(ptr.pointee.root.unsafelyUnwrapped)
    }

    /// The number of bytes of the input that were read.
    @inlinable
    public var readSize: Int {
        ptr.pointee.datRead
    }

    /// The number of values in the document.
    @inlinable
    public var valueCount: Int {
        ptr.pointee.valRead
    }

    /// Free the document and all of its values.
    ///
    /// The document and every value obtained from it are invalid after this call.
    public func free() {
        freeDocument(ptr)
    }
}
