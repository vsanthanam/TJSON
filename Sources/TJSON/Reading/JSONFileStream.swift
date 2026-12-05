#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#elseif canImport(WASILibc)
import WASILibc
#elseif os(Windows)
import ucrt
#endif

#if canImport(Darwin) || canImport(Glibc) || os(Windows)
/// A C standard library file stream, as returned by `fopen`.
public typealias JSONFileStream = UnsafeMutablePointer<FILE>
#else
/// A C standard library file stream, as returned by `fopen`.
public typealias JSONFileStream = OpaquePointer
#endif

extension UnsafeJSONDocument {

    /// Read a JSON document from a file.
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    /// - Returns: The document. You are responsible for calling ``free()`` on it.
    /// - Throws: ``JSONReadError`` if the file cannot be read or is not a valid JSON document.
    public static func read(
        contentsOfFile path: String,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONReadError) -> UnsafeJSONDocument {
        var err = RawReadError()
        let flg = options.rawValue & ~rfInsitu
        guard let doc = path.withCString({ readFile($0, flg, allocator ?? .default, &err) }) else {
            throw JSONReadError(err)
        }
        return UnsafeJSONDocument(doc)
    }

    /// Read a JSON document from a file stream.
    ///
    /// The stream is read from its current position to its end, and it is not closed.
    /// - Parameters:
    ///   - file: The file stream to read from.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    /// - Returns: The document. You are responsible for calling ``free()`` on it.
    /// - Throws: ``JSONReadError`` if the stream cannot be read or is not a valid JSON document.
    public static func read(
        from file: JSONFileStream,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONReadError) -> UnsafeJSONDocument {
        var err = RawReadError()
        let flg = options.rawValue & ~rfInsitu
        guard let doc = readFP(file, flg, allocator ?? .default, &err) else {
            throw JSONReadError(err)
        }
        return UnsafeJSONDocument(doc)
    }

    /// Returns the largest amount of memory that reading JSON text of a given length can allocate.
    ///
    /// Use this to size the buffer of ``JSONAllocator/pool(buffer:)`` so that a read never runs
    /// out of memory.
    /// - Parameters:
    ///   - length: The length of the JSON text in bytes.
    ///   - options: The options that the text will be read with.
    ///   - inPlace: Whether the text will be read in place.
    /// - Returns: The number of bytes, or `0` if the amount does not fit in an `Int`.
    public static func maximumMemoryUsage(
        forInputLength length: Int,
        options: JSONReadOptions = [],
        inPlace: Bool = false
    ) -> Int {
        let flg = inPlace ? options.rawValue | rfInsitu : options.rawValue & ~rfInsitu
        return readMaxMemoryUsage(length, flg)
    }
}
