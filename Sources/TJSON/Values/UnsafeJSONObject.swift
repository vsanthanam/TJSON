/// An unmanaged view of the key-value pairs of an object inside an immutable JSON document.
///
/// Like ``UnsafeJSONValue``, the view is only valid until its document is freed.
@frozen
public struct UnsafeJSONObject: Sequence, @unchecked Sendable {

    @usableFromInline
    let ptr: ValPtr

    @inlinable
    init(_ ptr: ValPtr) {
        self.ptr = ptr
    }

    /// A key-value pair of an object.
    public typealias Element = (key: UnsafeJSONValue, value: UnsafeJSONValue)

    /// An iterator over the key-value pairs of an object.
    @frozen
    public struct Iterator: IteratorProtocol {

        @usableFromInline
        var index: Int

        @usableFromInline
        let max: Int

        @usableFromInline
        var current: ValPtr

        @usableFromInline
        let object: ValPtr

        @inlinable
        init(_ ptr: ValPtr) {
            index = 0
            max = ptr.len
            current = ptr.first
            object = ptr
        }

        /// Whether the iterator has another key-value pair.
        @inlinable
        public var hasNext: Bool {
            index < max
        }

        /// Advance to the next key-value pair and return it.
        /// - Returns: The next pair, or `nil` if the iterator is exhausted.
        @inlinable
        public mutating func next() -> Element? {
            guard index < max else { return nil }
            let key = current
            index &+= 1
            current = (key + 1).nextSibling
            return (UnsafeJSONValue(key), UnsafeJSONValue(key + 1))
        }

        /// Advance to the pair with the given key and return its value.
        ///
        /// The search starts at the iterator's position and wraps around, so looking up keys in the
        /// order they appear in the object takes linear time overall. If the key is found, the
        /// iterator is positioned after it; otherwise the iterator is unchanged.
        /// - Parameter key: The key to look up.
        /// - Returns: The value for the key, or `nil` if the object has no such key.
        @inlinable
        public mutating func value(forKey key: String) -> UnsafeJSONValue? {
            var key = key
            return key.withUTF8 { value(forUTF8Key: $0) }
        }

        /// Advance to the pair with the given key and return its value.
        ///
        /// The search starts at the iterator's position and wraps around, so looking up keys in the
        /// order they appear in the object takes linear time overall. If the key is found, the
        /// iterator is positioned after it; otherwise the iterator is unchanged.
        /// - Parameter key: The UTF-8 bytes of the key to look up.
        /// - Returns: The value for the key, or `nil` if the object has no such key.
        @inlinable
        public mutating func value(forUTF8Key key: UnsafeBufferPointer<UInt8>) -> UnsafeJSONValue? {
            var idx = index
            var max = max
            var cur = current
            if _slowPath(idx == max && max != 0) {
                idx = 0
                cur = object.first
            }
            while idx < max {
                idx &+= 1
                let next = (cur + 1).nextSibling
                if cur.equalsBytes(key.baseAddress, key.count) {
                    index = idx
                    current = next
                    return UnsafeJSONValue(cur + 1)
                }
                cur = next
                if idx == self.max && index < self.max {
                    idx = 0
                    max = index
                    cur = object.first
                }
            }
            return nil
        }
    }

    /// The object as a value.
    @inlinable
    public var value: UnsafeJSONValue {
        UnsafeJSONValue(ptr)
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

    /// A lower bound on the number of key-value pairs, which is the exact count.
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
    public subscript(key: String) -> UnsafeJSONValue? {
        var key = key
        return key.withUTF8 { self[utf8: $0] }
    }

    /// The value for the given key.
    ///
    /// The object is searched linearly. If the object has duplicate keys, the first match is returned.
    /// - Parameter key: The UTF-8 bytes of the key to look up.
    /// - Returns: The value, or `nil` if the object has no such key.
    @inlinable
    public subscript(utf8 key: UnsafeBufferPointer<UInt8>) -> UnsafeJSONValue? {
        var len = ptr.len
        var cur = ptr.first
        while len > 0 {
            if cur.equalsBytes(key.baseAddress, key.count) { return UnsafeJSONValue(cur + 1) }
            cur = (cur + 1).nextSibling
            len &-= 1
        }
        return nil
    }

    /// Returns an iterator over the key-value pairs of the object.
    @inlinable
    public func makeIterator() -> Iterator {
        Iterator(ptr)
    }
}
