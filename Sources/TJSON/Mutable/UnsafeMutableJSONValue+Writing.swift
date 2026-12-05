extension UnsafeMutableJSONValue {

    /// Write the value as JSON text into newly allocated memory.
    /// - Parameters:
    ///   - options: Options that control how the text is written.
    ///   - allocator: The allocator for the output, or `nil` to use the default allocator.
    /// - Returns: A buffer holding the UTF-8 encoded JSON text. The text is followed by a null
    ///   terminator that is not included in the buffer's count. You are responsible for releasing
    ///   the buffer with the allocator's `free` function.
    /// - Throws: ``JSONWriteError`` if the value cannot be written.
    public func write(
        options: JSONWriteOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONWriteError) -> UnsafeMutableBufferPointer<UInt8> {
        try writeMutable(ptr, 0, options, allocator)
    }

    /// Write the value as JSON text into a buffer that you provide.
    /// - Parameters:
    ///   - buffer: The destination buffer. It must have room for the text, a null terminator, and
    ///     some working space; the write fails rather than overrunning the buffer.
    ///   - options: Options that control how the text is written.
    /// - Returns: The number of bytes of UTF-8 encoded JSON text written, excluding the null terminator.
    /// - Throws: ``JSONWriteError`` if the value cannot be written or the buffer is too small.
    public func write(
        into buffer: UnsafeMutableRawBufferPointer,
        options: JSONWriteOptions = []
    ) throws(JSONWriteError) -> Int {
        var err = RawWriteError(code: 0, msg: .none)
        let len = mutWriteBuf(buffer.baseAddress?.assumingMemoryBound(to: UInt8.self), buffer.count, ptr, options.rawValue, &err)
        if err.code != 0 {
            throw JSONWriteError(err)
        }
        return len
    }

    /// Write the value as JSON text to a file, replacing the file if it exists.
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - options: Options that control how the text is written.
    ///   - allocator: The allocator for temporary memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONWriteError`` if the value cannot be written.
    public func write(
        toFile path: String,
        options: JSONWriteOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONWriteError) {
        var err = RawWriteError(code: 0, msg: .none)
        let ok = path.withCString { mutWriteFile($0, ptr, 0, options.rawValue, allocator ?? .default, &err) }
        if !ok {
            throw JSONWriteError(err)
        }
    }

    /// Returns the value as a string of JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The JSON text.
    /// - Throws: ``JSONWriteError`` if the value cannot be written.
    public func jsonString(options: JSONWriteOptions = []) throws(JSONWriteError) -> String {
        let buffer = try write(options: options)
        defer { JSONAllocator.default.free(nil, buffer.baseAddress) }
        return String(decoding: buffer, as: UTF8.self)
    }

    /// Returns the value as UTF-8 encoded JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The bytes of the JSON text.
    /// - Throws: ``JSONWriteError`` if the value cannot be written.
    public func jsonBytes(options: JSONWriteOptions = []) throws(JSONWriteError) -> [UInt8] {
        let buffer = try write(options: options)
        defer { JSONAllocator.default.free(nil, buffer.baseAddress) }
        return Array(buffer)
    }

    /// Write a number value as text into a buffer that you provide.
    ///
    /// Infinity and NaN are written as the `Infinity` and `NaN` literals.
    /// - Parameter buffer: The destination buffer, which must hold at least 21 bytes for an
    ///   integer and at least 40 bytes for a real number.
    /// - Returns: The number of bytes of text written, excluding the null terminator that follows
    ///   it, or `nil` if the value is not a number or the buffer is too small.
    public func writeNumber(into buffer: UnsafeMutableRawBufferPointer) -> Int? {
        guard buffer.count >= (isReal ? 40 : 21), let base = buffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
            return nil
        }
        guard let end = TJSON.writeNumber(ptr.asVal, base) else {
            return nil
        }
        return end - base
    }
}

extension UnsafeMutableJSONDocument {

    /// Write the document as JSON text into newly allocated memory.
    /// - Parameters:
    ///   - options: Options that control how the text is written.
    ///   - allocator: The allocator for the output, or `nil` to use the default allocator.
    /// - Returns: A buffer holding the UTF-8 encoded JSON text. The text is followed by a null
    ///   terminator that is not included in the buffer's count. You are responsible for releasing
    ///   the buffer with the allocator's `free` function.
    /// - Throws: ``JSONWriteError`` if the document is empty or cannot be written.
    public func write(
        options: JSONWriteOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONWriteError) -> UnsafeMutableBufferPointer<UInt8> {
        try writeMutable(ptr.pointee.root, mutDocEstimatedValNum(ptr), options, allocator)
    }

    /// Write the document as JSON text into a buffer that you provide.
    /// - Parameters:
    ///   - buffer: The destination buffer. It must have room for the text, a null terminator, and
    ///     some working space; the write fails rather than overrunning the buffer.
    ///   - options: Options that control how the text is written.
    /// - Returns: The number of bytes of UTF-8 encoded JSON text written, excluding the null terminator.
    /// - Throws: ``JSONWriteError`` if the document is empty, cannot be written, or the buffer is too small.
    public func write(
        into buffer: UnsafeMutableRawBufferPointer,
        options: JSONWriteOptions = []
    ) throws(JSONWriteError) -> Int {
        var err = RawWriteError(code: 0, msg: .none)
        let len = mutWriteBuf(buffer.baseAddress?.assumingMemoryBound(to: UInt8.self), buffer.count, ptr.pointee.root, options.rawValue, &err)
        if err.code != 0 {
            throw JSONWriteError(err)
        }
        return len
    }

    /// Write the document as JSON text to a file, replacing the file if it exists.
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - options: Options that control how the text is written.
    ///   - allocator: The allocator for temporary memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONWriteError`` if the document is empty or cannot be written.
    public func write(
        toFile path: String,
        options: JSONWriteOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONWriteError) {
        var err = RawWriteError(code: 0, msg: .none)
        let ok = path.withCString {
            mutWriteFile($0, ptr.pointee.root, mutDocEstimatedValNum(ptr), options.rawValue, allocator ?? .default, &err)
        }
        if !ok {
            throw JSONWriteError(err)
        }
    }

    /// Returns the document as a string of JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The JSON text.
    /// - Throws: ``JSONWriteError`` if the document is empty or cannot be written.
    public func jsonString(options: JSONWriteOptions = []) throws(JSONWriteError) -> String {
        let buffer = try write(options: options)
        defer { JSONAllocator.default.free(nil, buffer.baseAddress) }
        return String(decoding: buffer, as: UTF8.self)
    }

    /// Returns the document as UTF-8 encoded JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The bytes of the JSON text.
    /// - Throws: ``JSONWriteError`` if the document is empty or cannot be written.
    public func jsonBytes(options: JSONWriteOptions = []) throws(JSONWriteError) -> [UInt8] {
        let buffer = try write(options: options)
        defer { JSONAllocator.default.free(nil, buffer.baseAddress) }
        return Array(buffer)
    }
}

func writeMutable(
    _ root: MutValPtr?,
    _ estimatedValNum: Int,
    _ options: JSONWriteOptions,
    _ allocator: JSONAllocator?
) throws(JSONWriteError) -> UnsafeMutableBufferPointer<UInt8> {
    var err = RawWriteError(code: 0, msg: .none)
    var len = 0
    guard let dat = mutWriteValue(root, estimatedValNum, options.rawValue, allocator ?? .default, nil, &len, &err) else {
        throw JSONWriteError(err)
    }
    return UnsafeMutableBufferPointer(start: dat, count: len)
}
