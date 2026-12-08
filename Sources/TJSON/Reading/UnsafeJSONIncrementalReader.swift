/// An unmanaged reader that reads one JSON document in several steps.
///
/// An incremental reader keeps its progress between calls to ``read(availableCount:)``, so a large
/// document can be read in slices, or while its text is still arriving. It only reads standard
/// JSON: options that enable non-standard syntax are ignored.
///
/// The reader is not reference counted: you must call ``free()`` exactly once when you are done
/// with it, whether or not it produced a document.
public struct UnsafeJSONIncrementalReader {

    let state: UnsafeMutablePointer<RawIncrState>

    /// Create a reader for UTF-8 text.
    ///
    /// The whole text is copied when the reader is created, so it does not need to outlive the
    /// reader.
    /// - Parameters:
    ///   - bytes: The complete UTF-8 encoded JSON text.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the reader's and the document's memory, or `nil` to use the
    ///     default allocator.
    /// - Returns: The reader, or `nil` if memory allocation failed. You are responsible for calling
    ///   ``free()`` on it.
    public static func make(
        _ bytes: UnsafeRawBufferPointer,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) -> UnsafeJSONIncrementalReader? {
        let buf = UnsafeMutableRawPointer(mutating: bytes.baseAddress ?? UnsafeRawPointer(emptyUTF8))
        let flg = options.rawValue & ~rfInsitu
        return incrNew(buf, bytes.count, flg, allocator ?? .default).map(UnsafeJSONIncrementalReader.init)
    }

    /// Create a reader that reads UTF-8 text in place, without copying it.
    ///
    /// The reader modifies the buffer while it reads, and the document's strings point into it, so
    /// the buffer must outlive the document. The text does not need to be present when the reader
    /// is created: each call to ``read(availableCount:)`` only looks at the bytes that you say are
    /// available. The space for the text must be followed by at least
    /// ``UnsafeJSONDocument/paddingSize`` bytes of padding, which the reader overwrites.
    /// - Parameters:
    ///   - buffer: A buffer with room for the JSON text followed by padding.
    ///   - count: The length of the complete JSON text in bytes, excluding the padding.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the reader's and the document's memory, or `nil` to use the
    ///     default allocator.
    /// - Returns: The reader, or `nil` if the buffer is too small or memory allocation failed. You
    ///   are responsible for calling ``free()`` on it.
    public static func make(
        inPlace buffer: UnsafeMutableRawBufferPointer,
        count: Int,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) -> UnsafeJSONIncrementalReader? {
        guard count >= 0, buffer.count >= count, buffer.count - count >= paddingSize else { return nil }
        let flg = options.rawValue | rfInsitu
        return incrNew(buffer.baseAddress, count, flg, allocator ?? .default).map(UnsafeJSONIncrementalReader.init)
    }

    /// Continue reading with the text that is available so far.
    /// - Parameter availableCount: The number of bytes from the start of the text that the reader
    ///   may look at. It must be greater than zero and must not decrease between calls.
    /// - Returns: The document if it is complete, or `nil` if more of the text is needed; call this
    ///   method again with a larger count. You are responsible for calling `free()` on the document.
    /// - Throws: ``JSONReadError`` if the text is not a valid JSON document.
    public func read(availableCount: Int) throws(JSONReadError) -> UnsafeJSONDocument? {
        var err = RawReadError()
        if let doc = incrReadDocument(state, availableCount, &err) {
            return UnsafeJSONDocument(doc)
        }
        if err.code == rcMore {
            return nil
        }
        throw JSONReadError(err)
    }

    /// Free the reader.
    ///
    /// A document that the reader produced stays valid and must be freed separately.
    public func free() {
        incrFree(state)
    }
}
