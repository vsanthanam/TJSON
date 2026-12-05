extension UnsafeMutableJSONArray {

    /// Create a `null` value and add it at the end of the array.
    /// - Parameter document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendNull(in document: UnsafeMutableJSONDocument) -> Bool {
        mutArrAppend(ptr, mutNull(document.ptr))
    }

    /// Create a boolean value and add it at the end of the array.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendBool(_ value: Bool, in document: UnsafeMutableJSONDocument) -> Bool {
        mutArrAppend(ptr, mutBool(document.ptr, value))
    }

    /// Create an unsigned integer value and add it at the end of the array.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendUnsignedInteger(_ value: UInt64, in document: UnsafeMutableJSONDocument) -> Bool {
        mutArrAppend(ptr, mutUInt(document.ptr, value))
    }

    /// Create a signed integer value and add it at the end of the array.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendInteger(_ value: Int64, in document: UnsafeMutableJSONDocument) -> Bool {
        mutArrAppend(ptr, mutSInt(document.ptr, value))
    }

    /// Create a real number value and add it at the end of the array.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendReal(_ value: Double, in document: UnsafeMutableJSONDocument) -> Bool {
        mutArrAppend(ptr, mutDouble(document.ptr, value))
    }

    /// Create a real number value that is written with single precision and add it at the end of
    /// the array.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendReal(_ value: Float, in document: UnsafeMutableJSONDocument) -> Bool {
        mutArrAppend(ptr, mutFloat(document.ptr, value))
    }

    /// Create a string value and add it at the end of the array. The string is copied into the
    /// document.
    /// - Parameters:
    ///   - string: The content of the new value.
    ///   - document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func appendString(_ string: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var string = string
        return string.withUTF8 { mutArrAppend(ptr, mutStrncpy(document.ptr, $0.baseAddress ?? emptyUTF8, $0.count)) }
    }

    /// Create a string value from a string literal, without copying it, and add it at the end of
    /// the array.
    ///
    /// A short literal that needs no escaping is marked so that it is written without being checked.
    /// - Parameters:
    ///   - string: The content of the new value.
    ///   - document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendString(_ string: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        mutArrAppend(ptr, document.makeString(string)?.ptr)
    }

    /// Create a string value from UTF-8 bytes and add it at the end of the array. The bytes are
    /// copied into the document.
    /// - Parameters:
    ///   - utf8: The UTF-8 bytes of the string.
    ///   - document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendString(utf8: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutArrAppend(ptr, mutStrncpy(document.ptr, utf8.baseAddress ?? emptyUTF8, utf8.count))
    }

    /// Create a string value that refers to memory you manage and add it at the end of the array.
    ///
    /// The bytes are not copied, so they must stay valid and unchanged for as long as the document
    /// is in use.
    /// - Parameters:
    ///   - utf8: The UTF-8 bytes of the string.
    ///   - document: The document that the array belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendString(utf8NoCopy utf8: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutArrAppend(ptr, mutStrn(document.ptr, utf8.baseAddress ?? emptyUTF8, utf8.count))
    }

    /// Create an empty array and add it at the end of the array.
    /// - Parameter document: The document that the array belongs to.
    /// - Returns: The new array, or `nil` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendArray(in document: UnsafeMutableJSONDocument) -> UnsafeMutableJSONArray? {
        guard let val = mutArr(document.ptr), mutArrAppend(ptr, val) else { return nil }
        return UnsafeMutableJSONArray(val)
    }

    /// Create an empty object and add it at the end of the array.
    /// - Parameter document: The document that the array belongs to.
    /// - Returns: The new object, or `nil` if memory allocation failed.
    @inlinable
    @discardableResult
    public func appendObject(in document: UnsafeMutableJSONDocument) -> UnsafeMutableJSONObject? {
        guard let val = mutObj(document.ptr), mutArrAppend(ptr, val) else { return nil }
        return UnsafeMutableJSONObject(val)
    }
}
