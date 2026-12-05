/// The key-value pairs of an object inside an immutable JSON document.
///
/// A `JSONObject` keeps its document alive, so it is always safe to use. Pairs are kept in the
/// order in which they appeared in the JSON text, and duplicate keys are preserved.
@frozen
public struct JSONObject: Sequence, @unchecked Sendable {

    /// The document that contains the object.
    public let document: JSONDocument

    @usableFromInline
    let ptr: ValPtr

    @inlinable
    init(_ document: JSONDocument, _ ptr: ValPtr) {
        self.document = document
        self.ptr = ptr
    }

    /// A key-value pair of an object. The key is always a string.
    public typealias Element = (key: JSONValue, value: JSONValue)

    /// An iterator over the key-value pairs of an object.
    @frozen
    public struct Iterator: IteratorProtocol {

        @usableFromInline
        let document: JSONDocument

        @usableFromInline
        var base: UnsafeJSONObject.Iterator

        @inlinable
        init(_ document: JSONDocument, _ ptr: ValPtr) {
            self.document = document
            base = UnsafeJSONObject.Iterator(ptr)
        }

        /// Advances to the next key-value pair and returns it, or `nil` if no next pair exists.
        @inlinable
        public mutating func next() -> Element? {
            guard let (key, value) = base.next() else { return nil }
            return (JSONValue(document, key.ptr), JSONValue(document, value.ptr))
        }

        /// Advances to the pair with the given key and returns its value.
        ///
        /// The search starts at the iterator's position and wraps around, so looking up keys in the
        /// order in which they appear in the object takes constant time per key.
        /// - Parameter key: The key to look up.
        /// - Returns: The value, or `nil` if the object has no such key.
        @inlinable
        public mutating func value(forKey key: String) -> JSONValue? {
            guard let value = base.value(forKey: key) else { return nil }
            return JSONValue(document, value.ptr)
        }
    }

    /// The object as a value.
    @inlinable
    public var value: JSONValue {
        JSONValue(document, ptr)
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
    public subscript(key: String) -> JSONValue? {
        guard let value = UnsafeJSONObject(ptr)[key] else { return nil }
        return JSONValue(document, value.ptr)
    }

    /// Returns an iterator over the key-value pairs of the object.
    @inlinable
    public func makeIterator() -> Iterator {
        Iterator(document, ptr)
    }
}
