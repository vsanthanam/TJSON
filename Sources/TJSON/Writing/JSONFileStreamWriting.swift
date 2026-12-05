extension UnsafeJSONValue {

    /// Write the value as JSON text to a file stream.
    ///
    /// The stream is not closed.
    /// - Parameters:
    ///   - file: The file stream to write to.
    ///   - options: Options that control how the text is written.
    ///   - allocator: The allocator for temporary memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONWriteError`` if the value cannot be written.
    public func write(
        to file: JSONFileStream,
        options: JSONWriteOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONWriteError) {
        var err = RawWriteError(code: 0, msg: .none)
        if !writeFP(file, ptr, options.rawValue, allocator ?? .default, &err) {
            throw JSONWriteError(err)
        }
    }
}

extension UnsafeJSONDocument {

    /// Write the document as JSON text to a file stream.
    ///
    /// The stream is not closed.
    /// - Parameters:
    ///   - file: The file stream to write to.
    ///   - options: Options that control how the text is written.
    ///   - allocator: The allocator for temporary memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONWriteError`` if the document cannot be written.
    public func write(
        to file: JSONFileStream,
        options: JSONWriteOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONWriteError) {
        try root.write(to: file, options: options, allocator: allocator)
    }
}

extension UnsafeMutableJSONValue {

    /// Write the value as JSON text to a file stream.
    ///
    /// The stream is not closed.
    /// - Parameters:
    ///   - file: The file stream to write to.
    ///   - options: Options that control how the text is written.
    ///   - allocator: The allocator for temporary memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONWriteError`` if the value cannot be written.
    public func write(
        to file: JSONFileStream,
        options: JSONWriteOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONWriteError) {
        var err = RawWriteError(code: 0, msg: .none)
        if !mutWriteFP(file, ptr, 0, options.rawValue, allocator ?? .default, &err) {
            throw JSONWriteError(err)
        }
    }
}

extension UnsafeMutableJSONDocument {

    /// Write the document as JSON text to a file stream.
    ///
    /// The stream is not closed.
    /// - Parameters:
    ///   - file: The file stream to write to.
    ///   - options: Options that control how the text is written.
    ///   - allocator: The allocator for temporary memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONWriteError`` if the document is empty or cannot be written.
    public func write(
        to file: JSONFileStream,
        options: JSONWriteOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONWriteError) {
        var err = RawWriteError(code: 0, msg: .none)
        if !mutWriteFP(file, ptr.pointee.root, mutDocEstimatedValNum(ptr), options.rawValue, allocator ?? .default, &err) {
            throw JSONWriteError(err)
        }
    }
}
