extension UnsafeJSONValue {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    @available(*, deprecated, renamed: "value(atPointer:)")
    public func getPointer(_ pointer: String) -> UnsafeJSONValue? {
        value(atPointer: pointer)
    }
}

extension UnsafeJSONDocument {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    @available(*, deprecated, renamed: "value(atPointer:)")
    public func getPointer(_ pointer: String) -> UnsafeJSONValue? {
        value(atPointer: pointer)
    }
}

extension UnsafeMutableJSONValue {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    @available(*, deprecated, renamed: "value(atPointer:)")
    public func getPointer(_ pointer: String) -> UnsafeMutableJSONValue? {
        value(atPointer: pointer)
    }
}

extension UnsafeMutableJSONDocument {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    @available(*, deprecated, renamed: "value(atPointer:)")
    public func getPointer(_ pointer: String) -> UnsafeMutableJSONValue? {
        value(atPointer: pointer)
    }
}
