/// An immutable JSON document.
///
/// A `JSONDocument` owns the memory of every value read from a piece of JSON text. The memory is
/// freed when the last reference to the document goes away, and every ``JSONValue`` obtained from
/// the document keeps it alive.
///
/// A document never changes after it is read, so it is safe to share between threads.
public final class JSONDocument: @unchecked Sendable {

    @usableFromInline
    let storage: UnsafeJSONDocument

    @usableFromInline
    init(adopting storage: UnsafeJSONDocument) {
        self.storage = storage
    }

    deinit {
        storage.free()
    }

    /// Read a JSON document from UTF-8 text.
    /// - Parameters:
    ///   - bytes: The UTF-8 encoded JSON text. The text is copied.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONReadError`` if the text is not a valid JSON document.
    public convenience init(
        reading bytes: UnsafeRawBufferPointer,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONReadError) {
        try self.init(adopting: .read(bytes, options: options, allocator: allocator))
    }

    /// Read a JSON document from a sequence of UTF-8 bytes.
    /// - Parameters:
    ///   - bytes: The UTF-8 encoded JSON text.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONReadError`` if the text is not a valid JSON document.
    public convenience init(
        reading bytes: some Sequence<UInt8>,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONReadError) {
        let read = { (buffer: UnsafeBufferPointer<UInt8>) in
            Result { () throws(JSONReadError) in
                try UnsafeJSONDocument.read(UnsafeRawBufferPointer(buffer), options: options, allocator: allocator)
            }
        }
        let result = bytes.withContiguousStorageIfAvailable(read) ?? Array(bytes).withUnsafeBufferPointer(read)
        try self.init(adopting: result.get())
    }

    /// Read a JSON document from a string.
    /// - Parameters:
    ///   - string: The JSON text.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONReadError`` if the text is not a valid JSON document.
    public convenience init(
        reading string: String,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONReadError) {
        var string = string
        let result = string.withUTF8 { buffer in
            Result { () throws(JSONReadError) in
                try UnsafeJSONDocument.read(UnsafeRawBufferPointer(buffer), options: options, allocator: allocator)
            }
        }
        try self.init(adopting: result.get())
    }

    /// The root value of the document.
    @inlinable
    public var root: JSONValue {
        JSONValue(self, storage.ptr.pointee.root.unsafelyUnwrapped)
    }

    /// The number of bytes of the input that were read.
    @inlinable
    public var readSize: Int {
        storage.readSize
    }

    /// The number of values in the document.
    @inlinable
    public var valueCount: Int {
        storage.valueCount
    }

    /// Calls a closure with the unmanaged document that backs this document.
    ///
    /// The unmanaged document, and every value obtained from it, is only valid for the duration of
    /// the call. Do not free it.
    /// - Parameter body: A closure that takes the unmanaged document.
    /// - Returns: The value that `body` returns.
    /// - Throws: The error that `body` throws.
    @inlinable
    public func withUnsafeDocument<Result, Failure: Error>(
        _ body: (UnsafeJSONDocument) throws(Failure) -> Result
    ) throws(Failure) -> Result {
        try body(storage)
    }

    /// Returns the document as a string of JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The JSON text.
    /// - Throws: ``JSONWriteError`` if the document cannot be written.
    public func jsonString(options: JSONWriteOptions = []) throws(JSONWriteError) -> String {
        try storage.jsonString(options: options)
    }

    /// Returns the document as UTF-8 encoded JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The bytes of the JSON text.
    /// - Throws: ``JSONWriteError`` if the document cannot be written.
    public func jsonBytes(options: JSONWriteOptions = []) throws(JSONWriteError) -> [UInt8] {
        try storage.root.jsonBytes(options: options)
    }

    /// Write the document as JSON text to a file, replacing the file if it exists.
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - options: Options that control how the text is written.
    /// - Throws: ``JSONWriteError`` if the document cannot be written.
    public func write(toFile path: String, options: JSONWriteOptions = []) throws(JSONWriteError) {
        try storage.write(toFile: path, options: options)
    }
}
