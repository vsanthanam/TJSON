/// The elements of an array inside a mutable JSON document.
///
/// A `MutableJSONArray` keeps its document alive, so it is always safe to use. If the underlying
/// value is changed to something other than an array, the array behaves as if it were empty and
/// ignores changes.
@frozen
public struct MutableJSONArray: Sequence {

    /// The document that contains the array.
    public let document: MutableJSONDocument

    @usableFromInline
    let ptr: MutValPtr

    @inlinable
    init(_ document: MutableJSONDocument, _ ptr: MutValPtr) {
        self.document = document
        self.ptr = ptr
    }

    /// An iterator over the elements of a mutable array.
    ///
    /// The iterator visits the elements that the array had when the iterator was created.
    @frozen
    public struct Iterator: IteratorProtocol {

        @usableFromInline
        let document: MutableJSONDocument

        @usableFromInline
        var base: RawMutArrIter

        @inlinable
        init(_ document: MutableJSONDocument, _ ptr: MutValPtr) {
            self.document = document
            base = mutArrIterWith(ptr)
        }

        /// Advances to the next element and returns it, or `nil` if no next element exists.
        @inlinable
        public mutating func next() -> MutableJSONValue? {
            guard let value = mutArrIterNext(&base) else { return nil }
            return MutableJSONValue(document, value)
        }
    }

    /// The array as a value.
    @inlinable
    public var value: MutableJSONValue {
        MutableJSONValue(document, ptr)
    }

    /// The number of elements in the array.
    @inlinable
    public var count: Int {
        mutArrSize(ptr)
    }

    /// Whether the array has no elements.
    @inlinable
    public var isEmpty: Bool {
        mutArrSize(ptr) == 0
    }

    /// The number of elements in the array.
    @inlinable
    public var underestimatedCount: Int {
        mutArrSize(ptr)
    }

    /// The first element of the array, or `nil` if the array is empty.
    @inlinable
    public var first: MutableJSONValue? {
        guard let value = mutArrGetFirst(ptr) else { return nil }
        return MutableJSONValue(document, value)
    }

    /// The last element of the array, or `nil` if the array is empty.
    @inlinable
    public var last: MutableJSONValue? {
        guard let value = mutArrGetLast(ptr) else { return nil }
        return MutableJSONValue(document, value)
    }

    /// The element at the given position.
    ///
    /// The elements before `index` are traversed, so prefer iteration over repeated subscripting.
    /// - Parameter index: The position of the element.
    /// - Returns: The element, or `nil` if `index` is out of bounds.
    @inlinable
    public subscript(index: Int) -> MutableJSONValue? {
        guard let value = mutArrGet(ptr, index) else { return nil }
        return MutableJSONValue(document, value)
    }

    /// Returns an iterator over the elements of the array.
    @inlinable
    public func makeIterator() -> Iterator {
        Iterator(document, ptr)
    }

    /// Add new content at the end of the array.
    /// - Parameter element: The content to add.
    /// - Returns: The new element, or `nil` if the value is no longer an array.
    @discardableResult
    public func append(_ element: JSONElement) -> MutableJSONValue? {
        guard ptr.isArr else { return nil }
        let value = allocated(materialize(element, document.ptr))
        mutArrAppend(ptr, value)
        return MutableJSONValue(document, value)
    }

    /// Add new content at the start of the array.
    /// - Parameter element: The content to add.
    /// - Returns: The new element, or `nil` if the value is no longer an array.
    @discardableResult
    public func prepend(_ element: JSONElement) -> MutableJSONValue? {
        guard ptr.isArr else { return nil }
        let value = allocated(materialize(element, document.ptr))
        _ = mutArrPrepend(ptr, value)
        return MutableJSONValue(document, value)
    }

    /// Insert new content at the given position.
    ///
    /// Elements before the position are traversed, unless the position is the start or the end.
    /// - Parameters:
    ///   - element: The content to insert.
    ///   - index: The position at which to insert, from `0` to ``count``.
    /// - Returns: The new element, or `nil` if `index` is out of bounds.
    @discardableResult
    public func insert(_ element: JSONElement, at index: Int) -> MutableJSONValue? {
        guard ptr.isArr, UInt(bitPattern: index) <= UInt(bitPattern: ptr.len) else { return nil }
        let value = allocated(materialize(element, document.ptr))
        _ = mutArrInsert(ptr, value, index)
        return MutableJSONValue(document, value)
    }

    /// Replace the element at the given position with new content.
    /// - Parameters:
    ///   - index: The position of the element to replace.
    ///   - element: The new content.
    /// - Returns: The replaced element, which is no longer part of the document's content, or `nil`
    ///   if `index` is out of bounds.
    @discardableResult
    public func replace(at index: Int, with element: JSONElement) -> MutableJSONValue? {
        guard ptr.isArr, UInt(bitPattern: index) < UInt(bitPattern: ptr.len) else { return nil }
        let value = allocated(materialize(element, document.ptr))
        guard let old = mutArrReplace(ptr, index, value) else { return nil }
        return MutableJSONValue(document, old)
    }

    /// Remove the element at the given position.
    /// - Parameter index: The position of the element to remove.
    /// - Returns: The removed element, which is no longer part of the document's content, or `nil`
    ///   if `index` is out of bounds.
    @discardableResult
    public func remove(at index: Int) -> MutableJSONValue? {
        guard let old = mutArrRemove(ptr, index) else { return nil }
        return MutableJSONValue(document, old)
    }

    /// Remove the first element of the array.
    /// - Returns: The removed element, which is no longer part of the document's content, or `nil`
    ///   if the array is empty.
    @discardableResult
    public func removeFirst() -> MutableJSONValue? {
        guard let old = mutArrRemoveFirst(ptr) else { return nil }
        return MutableJSONValue(document, old)
    }

    /// Remove the last element of the array.
    ///
    /// The whole array is traversed to find the element before the last one.
    /// - Returns: The removed element, which is no longer part of the document's content, or `nil`
    ///   if the array is empty.
    @discardableResult
    public func removeLast() -> MutableJSONValue? {
        guard let old = mutArrRemoveLast(ptr) else { return nil }
        return MutableJSONValue(document, old)
    }

    /// Remove a range of elements.
    /// - Parameters:
    ///   - index: The position of the first element to remove.
    ///   - count: The number of elements to remove.
    /// - Returns: `false` if the range is out of bounds.
    @discardableResult
    public func removeSubrange(from index: Int, count: Int) -> Bool {
        mutArrRemoveRange(ptr, index, count)
    }

    /// Remove every element of the array.
    public func removeAll() {
        _ = mutArrClear(ptr)
    }

    /// Rotate the array so that the element at the given position becomes the first element.
    /// - Parameter index: The position of the element that becomes the first element.
    /// - Returns: `false` if `index` is out of bounds.
    @discardableResult
    public func rotate(toStartAt index: Int) -> Bool {
        mutArrRotate(ptr, index)
    }
}
