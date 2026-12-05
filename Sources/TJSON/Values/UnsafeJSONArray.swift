/// An unmanaged view of the elements of an array inside an immutable JSON document.
///
/// Like ``UnsafeJSONValue``, the view is only valid until its document is freed.
@frozen
public struct UnsafeJSONArray: Sequence, @unchecked Sendable {

    @usableFromInline
    let ptr: ValPtr

    @inlinable
    init(_ ptr: ValPtr) {
        self.ptr = ptr
    }

    /// An iterator over the elements of an array.
    @frozen
    public struct Iterator: IteratorProtocol {

        @usableFromInline
        var index: Int

        @usableFromInline
        let max: Int

        @usableFromInline
        var current: ValPtr

        @inlinable
        init(_ ptr: ValPtr) {
            index = 0
            max = ptr.len
            current = ptr.first
        }

        /// Whether the iterator has another element.
        @inlinable
        public var hasNext: Bool {
            index < max
        }

        /// Advance to the next element and return it.
        /// - Returns: The next element, or `nil` if the iterator is exhausted.
        @inlinable
        public mutating func next() -> UnsafeJSONValue? {
            guard index < max else { return nil }
            let value = current
            current = value.nextSibling
            index &+= 1
            return UnsafeJSONValue(value)
        }
    }

    /// The array as a value.
    @inlinable
    public var value: UnsafeJSONValue {
        UnsafeJSONValue(ptr)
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

    /// A lower bound on the number of elements, which is the exact count.
    @inlinable
    public var underestimatedCount: Int {
        ptr.len
    }

    /// The first element of the array, or `nil` if the array is empty.
    @inlinable
    public var first: UnsafeJSONValue? {
        ptr.len > 0 ? UnsafeJSONValue(ptr.first) : nil
    }

    /// The last element of the array, or `nil` if the array is empty.
    ///
    /// If the array is flat, meaning that none of its elements is a container, this is a constant
    /// time operation. Otherwise every element is traversed.
    @inlinable
    public var last: UnsafeJSONValue? {
        var len = ptr.len
        guard _fastPath(len > 0) else { return nil }
        var value = ptr.first
        if ptr.isFlatArray {
            return UnsafeJSONValue(value + (len &- 1))
        }
        while len > 1 {
            value = value.nextSibling
            len &-= 1
        }
        return UnsafeJSONValue(value)
    }

    /// The element at the given position.
    ///
    /// If the array is flat, meaning that none of its elements is a container, this is a constant
    /// time operation. Otherwise the elements before `index` are traversed.
    /// - Parameter index: The position of the element.
    /// - Returns: The element, or `nil` if `index` is out of bounds.
    @inlinable
    public subscript(index: Int) -> UnsafeJSONValue? {
        guard _fastPath(UInt(bitPattern: index) < UInt(bitPattern: ptr.len)) else { return nil }
        var value = ptr.first
        if ptr.isFlatArray {
            return UnsafeJSONValue(value + index)
        }
        var remaining = index
        while remaining > 0 {
            value = value.nextSibling
            remaining &-= 1
        }
        return UnsafeJSONValue(value)
    }

    /// Returns an iterator over the elements of the array.
    @inlinable
    public func makeIterator() -> Iterator {
        Iterator(ptr)
    }
}
