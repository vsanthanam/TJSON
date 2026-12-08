/// A reader that reads one JSON document from text that arrives in pieces.
///
/// Create the reader with the total length of the text, then alternate between ``append(_:)-(UnsafeRawBufferPointer)``
/// and ``read()`` as pieces arrive. Reading picks up where it left off, so no part of the text is
/// read twice:
///
/// ```swift
/// let reader = try JSONIncrementalReader(capacity: contentLength)
/// for try await chunk in chunks {
///     reader.append(chunk)
///     if let document = try reader.read() {
///         return document
///     }
/// }
/// ```
///
/// The reader only reads standard JSON: options that enable non-standard syntax are ignored.
public final class JSONIncrementalReader {

    /// The total length of the JSON text in bytes.
    public let capacity: Int

    /// The number of bytes that have been appended so far.
    public private(set) var count = 0

    let allocator: JSONAllocator

    var buffer: UnsafeMutableRawPointer?

    let state: UnsafeMutablePointer<RawIncrState>

    /// Create a reader for JSON text of a known length.
    /// - Parameters:
    ///   - capacity: The total length of the JSON text in bytes.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the reader's and the document's memory, or `nil` to use the
    ///     default allocator.
    /// - Throws: ``JSONReadError`` if `capacity` is negative or memory allocation fails.
    public init(capacity: Int, options: JSONReadOptions = [], allocator: JSONAllocator? = nil) throws(JSONReadError) {
        let allocator = allocator ?? .default
        guard capacity >= 0, capacity < Int.max - paddingSize else {
            throw JSONReadError(RawReadError(code: rcInvalidParameter, msg: .inputDataNull, pos: 0))
        }
        guard let buffer = allocator.malloc(allocator.context, capacity + paddingSize) else {
            throw JSONReadError(RawReadError(code: rcMemoryAllocation, msg: .malloc, pos: 0))
        }
        guard let state = incrNew(buffer, capacity, options.rawValue | rfInsitu, allocator) else {
            allocator.free(allocator.context, buffer)
            throw JSONReadError(RawReadError(code: rcMemoryAllocation, msg: .malloc, pos: 0))
        }
        self.capacity = capacity
        self.allocator = allocator
        self.buffer = buffer
        self.state = state
    }

    deinit {
        incrFree(state)
        if let buffer {
            allocator.free(allocator.context, buffer)
        }
    }

    /// Add the next piece of the JSON text.
    /// - Parameter bytes: The UTF-8 bytes that follow the ones appended so far. Appending more than
    ///   ``capacity`` bytes in total, or appending after the document was read, is a programmer error.
    public func append(_ bytes: UnsafeRawBufferPointer) {
        guard let buffer else {
            preconditionFailure("JSONIncrementalReader: the document has already been read")
        }
        precondition(bytes.count <= capacity - count, "JSONIncrementalReader: more bytes appended than its capacity")
        if let source = bytes.baseAddress {
            (buffer + count).copyMemory(from: source, byteCount: bytes.count)
        }
        count += bytes.count
    }

    /// Add the next piece of the JSON text.
    /// - Parameter bytes: The UTF-8 bytes that follow the ones appended so far. Appending more than
    ///   ``capacity`` bytes in total, or appending after the document was read, is a programmer error.
    public func append(_ bytes: some Sequence<UInt8>) {
        let append = { (buffer: UnsafeBufferPointer<UInt8>) in
            self.append(UnsafeRawBufferPointer(buffer))
        }
        if bytes.withContiguousStorageIfAvailable(append) == nil {
            Array(bytes).withUnsafeBufferPointer(append)
        }
    }

    /// Continue reading with the text that has been appended so far.
    /// - Returns: The document if it is complete, or `nil` if more of the text is needed.
    /// - Throws: ``JSONReadError`` if the text is not a valid JSON document, or if the document was
    ///   already read.
    public func read() throws(JSONReadError) -> JSONDocument? {
        if count == 0, capacity != 0, buffer != nil {
            return nil
        }
        var err = RawReadError()
        guard let doc = incrReadDocument(state, count, &err) else {
            if err.code == rcMore {
                return nil
            }
            throw JSONReadError(err)
        }
        doc.pointee.strPool = buffer?.assumingMemoryBound(to: UInt8.self)
        buffer = nil
        return JSONDocument(adopting: UnsafeJSONDocument(doc))
    }
}
