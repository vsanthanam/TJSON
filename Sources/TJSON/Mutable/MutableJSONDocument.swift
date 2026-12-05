/// A mutable JSON document.
///
/// A `MutableJSONDocument` owns the memory of every value created in it. The memory is freed when
/// the last reference to the document goes away, and every ``MutableJSONValue`` obtained from the
/// document keeps it alive. Values are only released together with the whole document, so removing a
/// value from a container does not reclaim its memory.
///
/// New content is described with ``JSONElement`` and is always created fresh in the document, so a
/// value can never end up in two containers. A mutable document is not safe to use from several
/// threads at once. Creating content stops the program if memory allocation fails.
public final class MutableJSONDocument {

    @usableFromInline
    let storage: UnsafeMutableJSONDocument

    init(adopting storage: UnsafeMutableJSONDocument) {
        self.storage = storage
    }

    deinit {
        storage.free()
    }

    @usableFromInline
    var ptr: MutDocPtr {
        storage.ptr
    }

    /// Create an empty document, which has no root value.
    /// - Parameter allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    public convenience init(allocator: JSONAllocator? = nil) {
        self.init(adopting: UnsafeMutableJSONDocument(allocated(mutDocNew(allocator))))
    }

    /// Create a document with the given content.
    /// - Parameters:
    ///   - root: The content of the root value.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    public convenience init(_ root: JSONElement, allocator: JSONAllocator? = nil) {
        self.init(allocator: allocator)
        ptr.pointee.root = allocated(materialize(root, ptr))
    }

    /// Create a mutable copy of an immutable document.
    /// - Parameters:
    ///   - document: The document to copy.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    public convenience init(copying document: JSONDocument, allocator: JSONAllocator? = nil) {
        self.init(adopting: UnsafeMutableJSONDocument(allocated(docMutCopy(document.storage.ptr, allocator))))
    }

    /// Create a copy of a mutable document.
    /// - Parameters:
    ///   - document: The document to copy.
    ///   - allocator: The allocator for the document's memory, or `nil` to use the default allocator.
    public convenience init(copying document: MutableJSONDocument, allocator: JSONAllocator? = nil) {
        self.init(adopting: UnsafeMutableJSONDocument(allocated(mutDocMutCopy(document.ptr, allocator))))
    }

    /// The root value of the document, or `nil` if the document is empty.
    public var root: MutableJSONValue? {
        guard let root = ptr.pointee.root else { return nil }
        return MutableJSONValue(self, root)
    }

    /// Replace the root value of the document.
    /// - Parameter element: The content of the new root value, or `nil` to empty the document.
    /// - Returns: The new root value, or `nil` if the document was emptied.
    @discardableResult
    public func setRoot(_ element: JSONElement?) -> MutableJSONValue? {
        guard let element else {
            ptr.pointee.root = nil
            return nil
        }
        let root = allocated(materialize(element, ptr))
        ptr.pointee.root = root
        return MutableJSONValue(self, root)
    }

    /// Create an immutable copy of the document.
    /// - Parameter allocator: The allocator for the new document's memory, or `nil` to use the default allocator.
    /// - Returns: The copy, or `nil` if the document is empty.
    public func immutableCopy(allocator: JSONAllocator? = nil) -> JSONDocument? {
        guard ptr.pointee.root != nil else { return nil }
        return JSONDocument(adopting: UnsafeJSONDocument(allocated(mutDocImutCopy(ptr, allocator))))
    }

    /// Calls a closure with the unmanaged document that backs this document.
    ///
    /// The unmanaged document, and every value obtained from it, is only valid for the duration of
    /// the call. Do not free it.
    /// - Parameter body: A closure that takes the unmanaged document.
    /// - Returns: The value that `body` returns.
    /// - Throws: The error that `body` throws.
    public func withUnsafeDocument<Result, Failure: Error>(
        _ body: (UnsafeMutableJSONDocument) throws(Failure) -> Result
    ) throws(Failure) -> Result {
        try body(storage)
    }

    /// Returns the document as a string of JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The JSON text.
    /// - Throws: ``JSONWriteError`` if the document is empty or cannot be written.
    public func jsonString(options: JSONWriteOptions = []) throws(JSONWriteError) -> String {
        try storage.jsonString(options: options)
    }

    /// Returns the document as UTF-8 encoded JSON text.
    /// - Parameter options: Options that control how the text is written.
    /// - Returns: The bytes of the JSON text.
    /// - Throws: ``JSONWriteError`` if the document is empty or cannot be written.
    public func jsonBytes(options: JSONWriteOptions = []) throws(JSONWriteError) -> [UInt8] {
        try storage.jsonBytes(options: options)
    }

    /// Write the document as JSON text to a file, replacing the file if it exists.
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - options: Options that control how the text is written.
    /// - Throws: ``JSONWriteError`` if the document is empty or cannot be written.
    public func write(toFile path: String, options: JSONWriteOptions = []) throws(JSONWriteError) {
        try storage.write(toFile: path, options: options)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String) -> MutableJSONValue? {
        guard let value = storage.value(atPointer: pointer) else { return nil }
        return MutableJSONValue(self, value.ptr)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(pointer: String) throws(JSONPointerError) -> MutableJSONValue {
        try MutableJSONValue(self, storage.resolve(pointer: pointer).ptr)
    }

    /// Insert new content at the location that a JSON Pointer refers to.
    ///
    /// If the location is an array index, the content is inserted before the element at that index;
    /// the index `-` appends to the array. If the location is an object key, a new pair is added.
    /// An empty pointer sets the root of the document, if the document is empty.
    /// - Parameters:
    ///   - element: The content to insert.
    ///   - pointer: The JSON Pointer.
    ///   - createParents: Whether to create the objects that are missing along the path.
    /// - Throws: ``JSONPointerError`` if the content cannot be inserted.
    public func add(_ element: JSONElement, atPointer pointer: String, createParents: Bool = true) throws(JSONPointerError) {
        try storage.add(UnsafeMutableJSONValue(allocated(materialize(element, ptr))), atPointer: pointer, createParents: createParents)
    }

    /// Set the content at the location that a JSON Pointer refers to.
    ///
    /// Unlike ``add(_:atPointer:createParents:)``, an existing array element or object pair at the
    /// location is replaced. An empty pointer sets the root of the document.
    /// - Parameters:
    ///   - element: The new content, or `nil` to remove the existing value.
    ///   - pointer: The JSON Pointer.
    ///   - createParents: Whether to create the objects that are missing along the path.
    /// - Throws: ``JSONPointerError`` if the content cannot be set.
    public func set(_ element: JSONElement?, atPointer pointer: String, createParents: Bool = true) throws(JSONPointerError) {
        let value = element.map { UnsafeMutableJSONValue(allocated(materialize($0, ptr))) }
        try storage.set(value, atPointer: pointer, createParents: createParents)
    }

    /// Replace the existing value at the location that a JSON Pointer refers to.
    /// - Parameters:
    ///   - pointer: The JSON Pointer. An empty pointer replaces the root of the document.
    ///   - element: The new content.
    /// - Returns: The replaced value, which is no longer part of the document's content.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func replace(atPointer pointer: String, with element: JSONElement) throws(JSONPointerError) -> MutableJSONValue {
        let value = UnsafeMutableJSONValue(allocated(materialize(element, ptr)))
        return try MutableJSONValue(self, storage.replace(atPointer: pointer, with: value).ptr)
    }

    /// Remove the value at the location that a JSON Pointer refers to.
    /// - Parameter pointer: The JSON Pointer. An empty pointer removes the root of the document.
    /// - Returns: The removed value, which is no longer part of the document's content.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func remove(atPointer pointer: String) throws(JSONPointerError) -> MutableJSONValue {
        try MutableJSONValue(self, storage.remove(atPointer: pointer).ptr)
    }

    /// Returns a new document that is the result of applying a JSON Patch (RFC 6902) to this document.
    ///
    /// This document is not modified.
    /// - Parameter patch: The patch, which must be an array of operations.
    /// - Returns: The patched document.
    /// - Throws: ``JSONPatchError`` if the patch is invalid or an operation fails.
    public func applyingPatch(_ patch: JSONElement) throws(JSONPatchError) -> MutableJSONDocument {
        try applyPatch(patch, to: ptr.pointee.root)
    }

    /// Returns a new document that is the result of applying a JSON Merge Patch (RFC 7396) to this
    /// document.
    ///
    /// This document is not modified.
    /// - Parameter patch: The merge patch.
    /// - Returns: The patched document.
    public func applyingMergePatch(_ patch: JSONElement) -> MutableJSONDocument {
        applyMergePatch(patch, to: ptr.pointee.root)
    }
}

func applyPatch(_ patch: JSONElement, to original: MutValPtr?) throws(JSONPatchError) -> MutableJSONDocument {
    let result = MutableJSONDocument()
    var err = RawPatchErr()
    guard let root = mutPatch(result.ptr, original, allocated(materialize(patch, result.ptr)), &err) else {
        throw JSONPatchError(err)
    }
    result.ptr.pointee.root = root
    return result
}

func applyMergePatch(_ patch: JSONElement, to original: MutValPtr?) -> MutableJSONDocument {
    let result = MutableJSONDocument()
    result.ptr.pointee.root = allocated(mutMergePatch(result.ptr, original, allocated(materialize(patch, result.ptr))))
    return result
}
