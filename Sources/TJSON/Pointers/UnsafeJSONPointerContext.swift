/// The position of a value that a JSON Pointer resolved to inside a mutable document.
///
/// Looking up a pointer with a context records the container that holds the target, so that you
/// can then add a value next to the target, replace it, or remove it without resolving the pointer
/// a second time.
@frozen
public struct UnsafeJSONPointerContext {

    @usableFromInline
    var raw: RawPtrCtx

    /// Creates an empty context.
    @inlinable
    public init() {
        raw = RawPtrCtx()
    }

    /// The container that holds the target of the pointer, or `nil` if the pointer has not been
    /// resolved or refers to the root value.
    @inlinable
    public var container: UnsafeMutableJSONValue? {
        raw.ctn.map(UnsafeMutableJSONValue.init)
    }

    /// The value before the target of the pointer in the container, or `nil` if the pointer has not
    /// been resolved or did not find its target.
    ///
    /// If the container is an object, this is the key before the key of the target; if the target
    /// is the first element or pair, this is the last one, because containers are circular.
    @inlinable
    public var previous: UnsafeMutableJSONValue? {
        raw.pre.map(UnsafeMutableJSONValue.init)
    }

    /// The value that the last call to ``replace(with:)`` or ``remove()`` took out of the container.
    @inlinable
    public var removed: UnsafeMutableJSONValue? {
        raw.old.map(UnsafeMutableJSONValue.init)
    }

    /// Add a value to the container, after the target of the pointer.
    ///
    /// If the pointer did not find its target, the value is added at the end of the container.
    /// - Parameters:
    ///   - key: The key, which is required if the container is an object. It must be a string value
    ///     that belongs to the same document and is not already in a container.
    ///   - value: The value to add. It must belong to the same document and must not already be in
    ///     a container.
    /// - Returns: `false` if there is no container, or if the container is an object and `key` is `nil`.
    @discardableResult
    public mutating func append(key: UnsafeMutableJSONValue? = nil, value: UnsafeMutableJSONValue) -> Bool {
        ptrCtxAppend(&raw, key?.ptr, value.ptr)
    }

    /// Replace the target of the pointer.
    /// - Parameter value: The new value. It must belong to the same document and must not already
    ///   be in a container.
    /// - Returns: `false` if the pointer did not find its target.
    @discardableResult
    public mutating func replace(with value: UnsafeMutableJSONValue) -> Bool {
        ptrCtxReplace(&raw, value.ptr)
    }

    /// Remove the target of the pointer from its container.
    /// - Returns: `false` if the pointer did not find its target.
    @discardableResult
    public mutating func remove() -> Bool {
        ptrCtxRemove(&raw)
    }
}

@inlinable
func rawContext(_ context: UnsafeMutablePointer<UnsafeJSONPointerContext>?) -> UnsafeMutablePointer<RawPtrCtx>? {
    UnsafeMutableRawPointer(context)?.assumingMemoryBound(to: RawPtrCtx.self)
}

extension UnsafeMutableJSONValue {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value, and
    /// records where it was found.
    /// - Parameters:
    ///   - pointer: The JSON Pointer, such as `"/users/0/name"`.
    ///   - context: On return, the position of the target, which is filled in even if only the
    ///     last component of the pointer is missing.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String, context: inout UnsafeJSONPointerContext) -> UnsafeMutableJSONValue? {
        var pointer = pointer
        return pointer.withUTF8 { mutPtrGetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, &context.raw, nil) }.map(UnsafeMutableJSONValue.init)
    }

    /// Create an immutable document that holds a copy of the value.
    /// - Parameter allocator: The allocator for the new document's memory, or `nil` to use the default allocator.
    /// - Returns: The document, or `nil` if memory allocation failed. You are responsible for
    ///   calling `free()` on it.
    public func immutableCopy(allocator: JSONAllocator? = nil) -> UnsafeJSONDocument? {
        mutValImutCopy(ptr, allocator).map(UnsafeJSONDocument.init)
    }
}

extension UnsafeMutableJSONDocument {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, and records where it was found.
    /// - Parameters:
    ///   - pointer: The JSON Pointer, such as `"/users/0/name"`.
    ///   - context: On return, the position of the target, which is filled in even if only the
    ///     last component of the pointer is missing.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String, context: inout UnsafeJSONPointerContext) -> UnsafeMutableJSONValue? {
        var pointer = pointer
        return pointer.withUTF8 { mutDocPtrGetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, &context.raw, nil) }.map(UnsafeMutableJSONValue.init)
    }
}
