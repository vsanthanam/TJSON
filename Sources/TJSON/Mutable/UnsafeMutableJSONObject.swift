/// The key-value pairs of an object inside a mutable JSON document.
///
/// An `UnsafeMutableJSONObject` does not keep its document alive. It is only valid until the
/// document is freed. Pairs keep their insertion order, and duplicate keys are allowed.
@frozen
public struct UnsafeMutableJSONObject: Sequence {

    @usableFromInline
    let ptr: MutValPtr

    @inlinable
    init(_ ptr: MutValPtr) {
        self.ptr = ptr
    }

    /// A key-value pair of an object. The key is always a string.
    public typealias Element = (key: UnsafeMutableJSONValue, value: UnsafeMutableJSONValue)

    /// An iterator over the key-value pairs of a mutable object.
    ///
    /// Other than through ``removeCurrent()``, the object must not be changed while it is iterated.
    @frozen
    public struct Iterator: IteratorProtocol {

        @usableFromInline
        var base: RawMutObjIter

        @inlinable
        init(_ ptr: MutValPtr) {
            base = mutObjIterWith(ptr)
        }

        /// Whether the iterator has more key-value pairs.
        @inlinable
        public var hasNext: Bool {
            base.idx < base.max
        }

        /// Advances to the next key-value pair and returns it, or `nil` if no next pair exists.
        @inlinable
        public mutating func next() -> Element? {
            guard let key = mutObjIterNext(&base) else { return nil }
            return (UnsafeMutableJSONValue(key), UnsafeMutableJSONValue(key.next))
        }

        /// Advances to the pair with the given key and returns its value.
        ///
        /// The search starts at the iterator's position and wraps around, so looking up keys in the
        /// order in which they appear in the object takes constant time per key.
        /// - Parameter key: The key to look up.
        /// - Returns: The value, or `nil` if the object has no such key.
        @inlinable
        public mutating func value(forKey key: String) -> UnsafeMutableJSONValue? {
            var key = key
            return key.withUTF8 { mutObjIterGetn(&base, $0.baseAddress ?? emptyUTF8, $0.count) }.map(UnsafeMutableJSONValue.init)
        }

        /// Advances to the pair with the given key and returns its value.
        ///
        /// The search starts at the iterator's position and wraps around, so looking up keys in the
        /// order in which they appear in the object takes constant time per key.
        /// - Parameter key: The UTF-8 bytes of the key to look up.
        /// - Returns: The value, or `nil` if the object has no such key.
        @inlinable
        public mutating func value(forUTF8Key key: UnsafeBufferPointer<UInt8>) -> UnsafeMutableJSONValue? {
            mutObjIterGetn(&base, key.baseAddress ?? emptyUTF8, key.count).map(UnsafeMutableJSONValue.init)
        }

        /// Remove the pair that the last call to ``next()`` returned from the object.
        /// - Returns: The value of the removed pair, or `nil` if there is no current pair.
        @inlinable
        @discardableResult
        public mutating func removeCurrent() -> UnsafeMutableJSONValue? {
            mutObjIterRemove(&base).map(UnsafeMutableJSONValue.init)
        }
    }

    /// The object as a value.
    @inlinable
    public var value: UnsafeMutableJSONValue {
        UnsafeMutableJSONValue(ptr)
    }

    /// The number of key-value pairs in the object.
    @inlinable
    public var count: Int {
        ptr.len
    }

    /// Whether the object has no key-value pairs.
    @inlinable
    public var isEmpty: Bool {
        ptr.len == 0
    }

    /// The number of key-value pairs in the object.
    @inlinable
    public var underestimatedCount: Int {
        ptr.len
    }

    /// The value for the given key.
    ///
    /// The object is searched linearly. If the object has duplicate keys, the first match is returned.
    /// - Parameter key: The key to look up.
    /// - Returns: The value, or `nil` if the object has no such key.
    @inlinable
    public subscript(key: String) -> UnsafeMutableJSONValue? {
        var key = key
        return key.withUTF8 { mutObjGetn(ptr, $0.baseAddress ?? emptyUTF8, $0.count) }.map(UnsafeMutableJSONValue.init)
    }

    /// The value for the given key.
    ///
    /// The object is searched linearly. If the object has duplicate keys, the first match is returned.
    /// - Parameter key: The UTF-8 bytes of the key to look up.
    /// - Returns: The value, or `nil` if the object has no such key.
    @inlinable
    public subscript(utf8 key: UnsafeBufferPointer<UInt8>) -> UnsafeMutableJSONValue? {
        mutObjGetn(ptr, key.baseAddress ?? emptyUTF8, key.count).map(UnsafeMutableJSONValue.init)
    }

    /// Returns an iterator over the key-value pairs of the object.
    @inlinable
    public func makeIterator() -> Iterator {
        Iterator(ptr)
    }

    /// Add a key-value pair at the end of the object, without checking for an existing key.
    ///
    /// This is a constant time operation, and it can create duplicate keys. Use
    /// ``put(key:value:)`` to replace an existing pair instead.
    /// - Parameters:
    ///   - key: The key, which must be a string value. It must belong to the same document and
    ///     must not already be in a container.
    ///   - value: The value. It must belong to the same document and must not already be in a
    ///     container.
    /// - Returns: `false` if `key` is not a string.
    @inlinable
    @discardableResult
    public func add(key: UnsafeMutableJSONValue, value: UnsafeMutableJSONValue) -> Bool {
        mutObjAdd(ptr, key.ptr, value.ptr)
    }

    /// Set the value for a key, replacing every existing pair that has the same key.
    ///
    /// The object is searched linearly.
    /// - Parameters:
    ///   - key: The key, which must be a string value. It must belong to the same document and
    ///     must not already be in a container.
    ///   - value: The value, or `nil` to remove every pair that has the key. It must belong to the
    ///     same document and must not already be in a container.
    /// - Returns: `false` if `key` is not a string.
    @inlinable
    @discardableResult
    public func put(key: UnsafeMutableJSONValue, value: UnsafeMutableJSONValue?) -> Bool {
        mutObjPut(ptr, key.ptr, value?.ptr)
    }

    /// Insert a key-value pair at the given position, without checking for an existing key.
    /// - Parameters:
    ///   - key: The key, which must be a string value. It must belong to the same document and
    ///     must not already be in a container.
    ///   - value: The value. It must belong to the same document and must not already be in a
    ///     container.
    ///   - index: The position at which to insert, from `0` to ``count``.
    /// - Returns: `false` if `key` is not a string or `index` is out of bounds.
    @inlinable
    @discardableResult
    public func insert(key: UnsafeMutableJSONValue, value: UnsafeMutableJSONValue, at index: Int) -> Bool {
        mutObjInsert(ptr, key.ptr, value.ptr, index)
    }

    /// Remove every pair that has the given key.
    ///
    /// The object is searched linearly.
    /// - Parameter key: The key to remove.
    /// - Returns: The value of the first removed pair, or `nil` if the object has no such key.
    @inlinable
    @discardableResult
    public func removeValue(forKey key: String) -> UnsafeMutableJSONValue? {
        var key = key
        return key.withUTF8 { mutObjRemoveKeyn(ptr, $0.baseAddress ?? emptyUTF8, $0.count) }.map(UnsafeMutableJSONValue.init)
    }

    /// Remove every pair that has the given key.
    ///
    /// The object is searched linearly.
    /// - Parameter key: The UTF-8 bytes of the key to remove.
    /// - Returns: The value of the first removed pair, or `nil` if the object has no such key.
    @inlinable
    @discardableResult
    public func removeValue(forUTF8Key key: UnsafeBufferPointer<UInt8>) -> UnsafeMutableJSONValue? {
        mutObjRemoveKeyn(ptr, key.baseAddress ?? emptyUTF8, key.count).map(UnsafeMutableJSONValue.init)
    }

    /// Remove every pair whose key has the same content as the given string value.
    ///
    /// The object is searched linearly.
    /// - Parameter key: A string value that holds the key to remove. It does not have to belong to
    ///   the object.
    /// - Returns: The value of the first removed pair, or `nil` if `key` is not a string or the
    ///   object has no such key.
    @inlinable
    @discardableResult
    public func removeValue(forKey key: UnsafeMutableJSONValue) -> UnsafeMutableJSONValue? {
        mutObjRemove(ptr, key.ptr).map(UnsafeMutableJSONValue.init)
    }

    /// Remove every key-value pair of the object.
    @inlinable
    public func removeAll() {
        _ = mutObjClear(ptr)
    }

    /// Replace the value of the first pair that has the same key as the given key.
    /// - Parameters:
    ///   - key: The key, which must be a string value. It replaces the existing key, so it must
    ///     belong to the same document and must not already be in a container.
    ///   - value: The new value. It must belong to the same document and must not already be in a
    ///     container.
    /// - Returns: `false` if `key` is not a string or the object has no such key.
    @inlinable
    @discardableResult
    public func replace(key: UnsafeMutableJSONValue, value: UnsafeMutableJSONValue) -> Bool {
        mutObjReplace(ptr, key.ptr, value.ptr)
    }

    /// Rename every pair that has the given key.
    ///
    /// The new key is copied into the document.
    /// - Parameters:
    ///   - key: The key to rename.
    ///   - newKey: The new key.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if the object has no such key or memory allocation failed.
    @discardableResult
    public func renameKey(_ key: String, to newKey: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        var newKey = newKey
        return key.withUTF8 { old in
            newKey.withUTF8 { new in
                mutObjRenameKeyn(document.ptr, ptr, old.baseAddress ?? emptyUTF8, old.count, new.baseAddress ?? emptyUTF8, new.count)
            }
        }
    }

    /// Rename every pair that has the given key.
    ///
    /// The new key is copied into the document.
    /// - Parameters:
    ///   - key: The UTF-8 bytes of the key to rename.
    ///   - newKey: The UTF-8 bytes of the new key.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if the object has no such key or memory allocation failed.
    @discardableResult
    public func renameKey(
        utf8 key: UnsafeBufferPointer<UInt8>,
        to newKey: UnsafeBufferPointer<UInt8>,
        in document: UnsafeMutableJSONDocument
    ) -> Bool {
        mutObjRenameKeyn(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, newKey.baseAddress ?? emptyUTF8, newKey.count)
    }

    /// Rotate the object so that the pair at the given position becomes the first pair.
    /// - Parameter index: The position of the pair that becomes the first pair.
    /// - Returns: `false` if `index` is out of bounds.
    @inlinable
    @discardableResult
    public func rotate(toStartAt index: Int) -> Bool {
        mutObjRotate(ptr, index)
    }
}
