/// The elements of an array inside a mutable JSON document.
///
/// An `UnsafeMutableJSONArray` does not keep its document alive. It is only valid until the
/// document is freed.
@frozen
public struct UnsafeMutableJSONArray: Sequence {

    @usableFromInline
    let ptr: MutValPtr

    @inlinable
    init(_ ptr: MutValPtr) {
        self.ptr = ptr
    }

    /// An iterator over the elements of a mutable array.
    ///
    /// Other than through ``removeCurrent()``, the array must not be changed while it is iterated.
    @frozen
    public struct Iterator: IteratorProtocol {

        @usableFromInline
        var base: RawMutArrIter

        @inlinable
        init(_ ptr: MutValPtr) {
            base = mutArrIterWith(ptr)
        }

        /// Whether the iterator has more elements.
        @inlinable
        public var hasNext: Bool {
            base.idx < base.max
        }

        /// Advances to the next element and returns it, or `nil` if no next element exists.
        @inlinable
        public mutating func next() -> UnsafeMutableJSONValue? {
            mutArrIterNext(&base).map(UnsafeMutableJSONValue.init)
        }

        /// Remove the element that the last call to ``next()`` returned from the array.
        /// - Returns: The removed element, or `nil` if there is no current element.
        @inlinable
        @discardableResult
        public mutating func removeCurrent() -> UnsafeMutableJSONValue? {
            mutArrIterRemove(&base).map(UnsafeMutableJSONValue.init)
        }
    }

    /// The array as a value.
    @inlinable
    public var value: UnsafeMutableJSONValue {
        UnsafeMutableJSONValue(ptr)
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
    public var first: UnsafeMutableJSONValue? {
        mutArrGetFirst(ptr).map(UnsafeMutableJSONValue.init)
    }

    /// The last element of the array, or `nil` if the array is empty.
    @inlinable
    public var last: UnsafeMutableJSONValue? {
        mutArrGetLast(ptr).map(UnsafeMutableJSONValue.init)
    }

    /// The element at the given position.
    ///
    /// The elements before `index` are traversed, so prefer iteration over repeated subscripting.
    /// - Parameter index: The position of the element.
    /// - Returns: The element, or `nil` if `index` is out of bounds.
    @inlinable
    public subscript(index: Int) -> UnsafeMutableJSONValue? {
        mutArrGet(ptr, index).map(UnsafeMutableJSONValue.init)
    }

    /// Returns an iterator over the elements of the array.
    @inlinable
    public func makeIterator() -> Iterator {
        Iterator(ptr)
    }

    /// Insert a value at the given position.
    ///
    /// Elements before the position are traversed, unless the position is the start or the end.
    /// - Parameters:
    ///   - value: The value to insert. It must belong to the same document and must not already
    ///     be in a container.
    ///   - index: The position at which to insert, from `0` to ``count``.
    /// - Returns: `false` if `index` is out of bounds.
    @inlinable
    @discardableResult
    public func insert(_ value: UnsafeMutableJSONValue, at index: Int) -> Bool {
        mutArrInsert(ptr, value.ptr, index)
    }

    /// Add a value at the end of the array.
    /// - Parameter value: The value to add. It must belong to the same document and must not
    ///   already be in a container.
    @inlinable
    public func append(_ value: UnsafeMutableJSONValue) {
        _ = mutArrAppend(ptr, value.ptr)
    }

    /// Add a value at the start of the array.
    /// - Parameter value: The value to add. It must belong to the same document and must not
    ///   already be in a container.
    @inlinable
    public func prepend(_ value: UnsafeMutableJSONValue) {
        _ = mutArrPrepend(ptr, value.ptr)
    }

    /// Replace the element at the given position.
    /// - Parameters:
    ///   - index: The position of the element to replace.
    ///   - value: The new value. It must belong to the same document and must not already be in a
    ///     container.
    /// - Returns: The replaced element, or `nil` if `index` is out of bounds.
    @inlinable
    @discardableResult
    public func replace(at index: Int, with value: UnsafeMutableJSONValue) -> UnsafeMutableJSONValue? {
        mutArrReplace(ptr, index, value.ptr).map(UnsafeMutableJSONValue.init)
    }

    /// Remove the element at the given position.
    /// - Parameter index: The position of the element to remove.
    /// - Returns: The removed element, or `nil` if `index` is out of bounds.
    @inlinable
    @discardableResult
    public func remove(at index: Int) -> UnsafeMutableJSONValue? {
        mutArrRemove(ptr, index).map(UnsafeMutableJSONValue.init)
    }

    /// Remove the first element of the array.
    /// - Returns: The removed element, or `nil` if the array is empty.
    @inlinable
    @discardableResult
    public func removeFirst() -> UnsafeMutableJSONValue? {
        mutArrRemoveFirst(ptr).map(UnsafeMutableJSONValue.init)
    }

    /// Remove the last element of the array.
    ///
    /// The whole array is traversed to find the element before the last one.
    /// - Returns: The removed element, or `nil` if the array is empty.
    @inlinable
    @discardableResult
    public func removeLast() -> UnsafeMutableJSONValue? {
        mutArrRemoveLast(ptr).map(UnsafeMutableJSONValue.init)
    }

    /// Remove a range of elements.
    /// - Parameters:
    ///   - index: The position of the first element to remove.
    ///   - count: The number of elements to remove.
    /// - Returns: `false` if the range is out of bounds.
    @inlinable
    @discardableResult
    public func removeSubrange(from index: Int, count: Int) -> Bool {
        mutArrRemoveRange(ptr, index, count)
    }

    /// Remove every element of the array.
    @inlinable
    public func removeAll() {
        _ = mutArrClear(ptr)
    }

    /// Rotate the array so that the element at the given position becomes the first element.
    /// - Parameter index: The position of the element that becomes the first element.
    /// - Returns: `false` if `index` is out of bounds.
    @inlinable
    @discardableResult
    public func rotate(toStartAt index: Int) -> Bool {
        mutArrRotate(ptr, index)
    }
}
