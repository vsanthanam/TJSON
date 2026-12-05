/// The key-value pairs of an object inside a mutable JSON document.
///
/// A `MutableJSONObject` keeps its document alive, so it is always safe to use. Pairs keep their
/// insertion order, and duplicate keys are allowed. If the underlying value is changed to something
/// other than an object, the object behaves as if it were empty and ignores changes.
@frozen
public struct MutableJSONObject: Sequence {

    /// The document that contains the object.
    public let document: MutableJSONDocument

    @usableFromInline
    let ptr: MutValPtr

    @inlinable
    init(_ document: MutableJSONDocument, _ ptr: MutValPtr) {
        self.document = document
        self.ptr = ptr
    }

    /// A key-value pair of an object.
    public typealias Element = (key: String, value: MutableJSONValue)

    /// An iterator over the key-value pairs of a mutable object.
    ///
    /// The iterator visits the pairs that the object had when the iterator was created.
    @frozen
    public struct Iterator: IteratorProtocol {

        @usableFromInline
        let document: MutableJSONDocument

        @usableFromInline
        var base: RawMutObjIter

        @inlinable
        init(_ document: MutableJSONDocument, _ ptr: MutValPtr) {
            self.document = document
            base = mutObjIterWith(ptr)
        }

        /// Advances to the next key-value pair and returns it, or `nil` if no next pair exists.
        @inlinable
        public mutating func next() -> Element? {
            guard let key = mutObjIterNext(&base) else { return nil }
            let name = String(decoding: UnsafeBufferPointer(start: key.str, count: key.len), as: UTF8.self)
            return (name, MutableJSONValue(document, key.next))
        }
    }

    /// The object as a value.
    @inlinable
    public var value: MutableJSONValue {
        MutableJSONValue(document, ptr)
    }

    /// The number of key-value pairs in the object.
    @inlinable
    public var count: Int {
        mutObjSize(ptr)
    }

    /// Whether the object has no key-value pairs.
    @inlinable
    public var isEmpty: Bool {
        mutObjSize(ptr) == 0
    }

    /// The number of key-value pairs in the object.
    @inlinable
    public var underestimatedCount: Int {
        mutObjSize(ptr)
    }

    /// The value for the given key.
    ///
    /// The object is searched linearly. If the object has duplicate keys, the first match is returned.
    /// - Parameter key: The key to look up.
    /// - Returns: The value, or `nil` if the object has no such key.
    @inlinable
    public subscript(key: String) -> MutableJSONValue? {
        var key = key
        guard let value = key.withUTF8({ mutObjGetn(ptr, $0.baseAddress ?? emptyUTF8, $0.count) }) else { return nil }
        return MutableJSONValue(document, value)
    }

    /// Returns an iterator over the key-value pairs of the object.
    @inlinable
    public func makeIterator() -> Iterator {
        Iterator(document, ptr)
    }

    /// Set the content for a key, replacing every existing pair that has the same key.
    ///
    /// The object is searched linearly. If no pair has the key, a new pair is added at the end.
    /// - Parameters:
    ///   - element: The new content, or `nil` to remove every pair that has the key.
    ///   - key: The key.
    /// - Returns: The new value, or `nil` if the pairs were removed or the value is no longer an object.
    @discardableResult
    public func setValue(_ element: JSONElement?, forKey key: String) -> MutableJSONValue? {
        guard ptr.isObj else { return nil }
        guard let element else {
            removeValue(forKey: key)
            return nil
        }
        let value = allocated(materialize(element, document.ptr))
        _ = mutObjPut(ptr, makeKey(key), value)
        return MutableJSONValue(document, value)
    }

    /// Add a key-value pair at the end of the object, without checking for an existing key.
    ///
    /// This is a constant time operation, and it can create duplicate keys. Use
    /// ``setValue(_:forKey:)`` to replace an existing pair instead.
    /// - Parameters:
    ///   - key: The key.
    ///   - element: The content of the value.
    /// - Returns: The new value, or `nil` if the value is no longer an object.
    @discardableResult
    public func append(key: String, value element: JSONElement) -> MutableJSONValue? {
        guard ptr.isObj else { return nil }
        let value = allocated(materialize(element, document.ptr))
        _ = mutObjAdd(ptr, makeKey(key), value)
        return MutableJSONValue(document, value)
    }

    /// Insert a key-value pair at the given position, without checking for an existing key.
    /// - Parameters:
    ///   - key: The key.
    ///   - element: The content of the value.
    ///   - index: The position at which to insert, from `0` to ``count``.
    /// - Returns: The new value, or `nil` if `index` is out of bounds.
    @discardableResult
    public func insert(key: String, value element: JSONElement, at index: Int) -> MutableJSONValue? {
        guard ptr.isObj, UInt(bitPattern: index) <= UInt(bitPattern: ptr.len) else { return nil }
        let value = allocated(materialize(element, document.ptr))
        _ = mutObjInsert(ptr, makeKey(key), value, index)
        return MutableJSONValue(document, value)
    }

    /// Remove every pair that has the given key.
    ///
    /// The object is searched linearly.
    /// - Parameter key: The key to remove.
    /// - Returns: The value of the first removed pair, which is no longer part of the document's
    ///   content, or `nil` if the object has no such key.
    @discardableResult
    public func removeValue(forKey key: String) -> MutableJSONValue? {
        var key = key
        guard let old = key.withUTF8({ mutObjRemoveKeyn(ptr, $0.baseAddress ?? emptyUTF8, $0.count) }) else { return nil }
        return MutableJSONValue(document, old)
    }

    /// Remove every key-value pair of the object.
    public func removeAll() {
        _ = mutObjClear(ptr)
    }

    /// Rename every pair that has the given key.
    /// - Parameters:
    ///   - key: The key to rename.
    ///   - newKey: The new key.
    /// - Returns: `false` if the object has no such key.
    @discardableResult
    public func renameKey(_ key: String, to newKey: String) -> Bool {
        guard ptr.isObj else { return false }
        return UnsafeMutableJSONObject(ptr).renameKey(key, to: newKey, in: document.storage)
    }

    /// Rotate the object so that the pair at the given position becomes the first pair.
    /// - Parameter index: The position of the pair that becomes the first pair.
    /// - Returns: `false` if `index` is out of bounds.
    @discardableResult
    public func rotate(toStartAt index: Int) -> Bool {
        mutObjRotate(ptr, index)
    }

    func makeKey(_ key: String) -> MutValPtr {
        var key = key
        return allocated(key.withUTF8 { mutStrncpy(document.ptr, $0.baseAddress ?? emptyUTF8, $0.count) })
    }
}
