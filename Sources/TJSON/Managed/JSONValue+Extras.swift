extension JSONValue: Equatable {

    /// Returns whether two values have the same content.
    ///
    /// Containers are compared recursively. Objects are equal if they have the same key-value pairs
    /// in any order, and numbers are equal if they have the same type and value.
    public static func == (lhs: JSONValue, rhs: JSONValue) -> Bool {
        valEquals(lhs.ptr, rhs.ptr)
    }
}

extension JSONValue {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String) -> JSONValue? {
        guard let value = unsafe.value(atPointer: pointer) else { return nil }
        return JSONValue(document, value.ptr)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(pointer: String) throws(JSONPointerError) -> JSONValue {
        try JSONValue(document, unsafe.resolve(pointer: pointer).ptr)
    }

    /// Returns a new document that is the result of applying a JSON Patch (RFC 6902) to this value.
    /// - Parameter patch: The patch, which must be an array of operations.
    /// - Returns: The patched document.
    /// - Throws: ``JSONPatchError`` if the patch is invalid or an operation fails.
    public func applyingPatch(_ patch: JSONValue) throws(JSONPatchError) -> MutableJSONDocument {
        let result = MutableJSONDocument()
        result.ptr.pointee.root = try result.storage.applyingPatch(patch.unsafe, to: unsafe).ptr
        return result
    }

    /// Returns a new document that is the result of applying a JSON Merge Patch (RFC 7396) to this
    /// value.
    /// - Parameter patch: The merge patch.
    /// - Returns: The patched document.
    public func applyingMergePatch(_ patch: JSONValue) -> MutableJSONDocument {
        let result = MutableJSONDocument()
        result.ptr.pointee.root = allocated(mergePatch(result.ptr, ptr, patch.ptr))
        return result
    }
}

extension JSONDocument {

    /// Read a JSON document from a file.
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - options: Options that control how the text is read.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    /// - Throws: ``JSONReadError`` if the file cannot be read or is not a valid JSON document.
    public convenience init(
        contentsOfFile path: String,
        options: JSONReadOptions = [],
        allocator: JSONAllocator? = nil
    ) throws(JSONReadError) {
        try self.init(adopting: .read(contentsOfFile: path, options: options, allocator: allocator))
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String) -> JSONValue? {
        root.value(atPointer: pointer)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(pointer: String) throws(JSONPointerError) -> JSONValue {
        try root.resolve(pointer: pointer)
    }

    /// Returns a new document that is the result of applying a JSON Patch (RFC 6902) to this document.
    /// - Parameter patch: The patch, which must be an array of operations.
    /// - Returns: The patched document.
    /// - Throws: ``JSONPatchError`` if the patch is invalid or an operation fails.
    public func applyingPatch(_ patch: JSONValue) throws(JSONPatchError) -> MutableJSONDocument {
        try root.applyingPatch(patch)
    }

    /// Returns a new document that is the result of applying a JSON Merge Patch (RFC 7396) to this
    /// document.
    /// - Parameter patch: The merge patch.
    /// - Returns: The patched document.
    public func applyingMergePatch(_ patch: JSONValue) -> MutableJSONDocument {
        root.applyingMergePatch(patch)
    }
}
