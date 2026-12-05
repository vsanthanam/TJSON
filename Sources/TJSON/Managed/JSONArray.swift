/// The elements of an array inside an immutable JSON document.
///
/// A `JSONArray` keeps its document alive, so it is always safe to use.
@frozen
public struct JSONArray: Sequence, @unchecked Sendable {

    /// The document that contains the array.
    public let document: JSONDocument

    @usableFromInline
    let ptr: ValPtr

    @inlinable
    init(_ document: JSONDocument, _ ptr: ValPtr) {
        self.document = document
        self.ptr = ptr
    }

    /// An iterator over the elements of an array.
    @frozen
    public struct Iterator: IteratorProtocol {

        @usableFromInline
        let document: JSONDocument

        @usableFromInline
        var base: UnsafeJSONArray.Iterator

        @inlinable
        init(_ document: JSONDocument, _ ptr: ValPtr) {
            self.document = document
            base = UnsafeJSONArray.Iterator(ptr)
        }

        /// Advances to the next element and returns it, or `nil` if no next element exists.
        @inlinable
        public mutating func next() -> JSONValue? {
            guard let value = base.next() else { return nil }
            return JSONValue(document, value.ptr)
        }
    }

    /// The array as a value.
    @inlinable
    public var value: JSONValue {
        JSONValue(document, ptr)
    }

    /// The number of elements in the array.
    @inlinable
    public var count: Int {
        ptr.len
    }

    /// Whether the array has no elements.
    @inlinable
    public var isEmpty: Bool {
        ptr.len == 0
    }

    /// The number of elements in the array.
    @inlinable
    public var underestimatedCount: Int {
        ptr.len
    }

    /// The first element of the array, or `nil` if the array is empty.
    @inlinable
    public var first: JSONValue? {
        guard let value = UnsafeJSONArray(ptr).first else { return nil }
        return JSONValue(document, value.ptr)
    }

    /// The last element of the array, or `nil` if the array is empty.
    ///
    /// If the array is flat, meaning that none of its elements is a container, this is a constant
    /// time operation. Otherwise the whole array is traversed.
    @inlinable
    public var last: JSONValue? {
        guard let value = UnsafeJSONArray(ptr).last else { return nil }
        return JSONValue(document, value.ptr)
    }

    /// The element at the given position.
    ///
    /// If the array is flat, meaning that none of its elements is a container, this is a constant
    /// time operation. Otherwise the elements before `index` are traversed, so prefer iteration
    /// over repeated subscripting.
    /// - Parameter index: The position of the element.
    /// - Returns: The element, or `nil` if `index` is out of bounds.
    @inlinable
    public subscript(index: Int) -> JSONValue? {
        guard let value = UnsafeJSONArray(ptr)[index] else { return nil }
        return JSONValue(document, value.ptr)
    }

    /// Returns an iterator over the elements of the array.
    @inlinable
    public func makeIterator() -> Iterator {
        Iterator(document, ptr)
    }
}
