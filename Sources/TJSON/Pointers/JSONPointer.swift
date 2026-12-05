extension UnsafeJSONValue {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String) -> UnsafeJSONValue? {
        var pointer = pointer
        return pointer.withUTF8 { ptrGetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, nil) }.map(UnsafeJSONValue.init)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(pointer: String) throws(JSONPointerError) -> UnsafeJSONValue {
        var err = RawPtrErr()
        var pointer = pointer
        guard let value = pointer.withUTF8({ ptrGetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, &err) }) else {
            throw JSONPointerError(err)
        }
        return UnsafeJSONValue(value)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The UTF-8 bytes of the JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>) -> UnsafeJSONValue? {
        ptrGetx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, nil).map(UnsafeJSONValue.init)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The UTF-8 bytes of the JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(utf8Pointer pointer: UnsafeBufferPointer<UInt8>) throws(JSONPointerError) -> UnsafeJSONValue {
        var err = RawPtrErr()
        guard let value = ptrGetx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, &err) else {
            throw JSONPointerError(err)
        }
        return UnsafeJSONValue(value)
    }

    /// Returns the boolean that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`.
    /// - Returns: The content of the value, or `nil` if the pointer does not refer to a boolean.
    public func bool(atPointer pointer: String) -> Bool? {
        value(atPointer: pointer)?.bool
    }

    /// Returns the integer that a JSON Pointer (RFC 6901) refers to, relative to this value, as a
    /// `UInt64`.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`.
    /// - Returns: The content of the value, or `nil` if the pointer does not refer to an integer
    ///   that fits.
    public func uint64(atPointer pointer: String) -> UInt64? {
        value(atPointer: pointer)?.uint64
    }

    /// Returns the integer that a JSON Pointer (RFC 6901) refers to, relative to this value, as an
    /// `Int64`.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`.
    /// - Returns: The content of the value, or `nil` if the pointer does not refer to an integer
    ///   that fits.
    public func int64(atPointer pointer: String) -> Int64? {
        value(atPointer: pointer)?.int64
    }

    /// Returns the real number that a JSON Pointer (RFC 6901) refers to, relative to this value.
    ///
    /// Integers are not converted. Use ``double(atPointer:)`` to read any number as a `Double`.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`.
    /// - Returns: The content of the value, or `nil` if the pointer does not refer to a real
    ///   number.
    public func real(atPointer pointer: String) -> Double? {
        value(atPointer: pointer)?.real
    }

    /// Returns the number that a JSON Pointer (RFC 6901) refers to, relative to this value,
    /// converted to a `Double`.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`.
    /// - Returns: The content of the value, or `nil` if the pointer does not refer to a number.
    public func double(atPointer pointer: String) -> Double? {
        value(atPointer: pointer)?.double
    }

    /// Returns the string that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`.
    /// - Returns: The content of the value, or `nil` if the pointer does not refer to a string.
    public func string(atPointer pointer: String) -> String? {
        value(atPointer: pointer)?.string
    }

    /// Returns the UTF-8 bytes of the string that a JSON Pointer (RFC 6901) refers to, relative to
    /// this value.
    ///
    /// The bytes belong to the document and are only valid until it is freed.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`.
    /// - Returns: The content of the value, or `nil` if the pointer does not refer to a string.
    public func utf8(atPointer pointer: String) -> UnsafeBufferPointer<UInt8>? {
        value(atPointer: pointer)?.utf8
    }
}

extension UnsafeJSONDocument {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String) -> UnsafeJSONValue? {
        root.value(atPointer: pointer)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(pointer: String) throws(JSONPointerError) -> UnsafeJSONValue {
        try root.resolve(pointer: pointer)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The UTF-8 bytes of the JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>) -> UnsafeJSONValue? {
        root.value(atUTF8Pointer: pointer)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The UTF-8 bytes of the JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(utf8Pointer pointer: UnsafeBufferPointer<UInt8>) throws(JSONPointerError) -> UnsafeJSONValue {
        try root.resolve(utf8Pointer: pointer)
    }
}

extension UnsafeMutableJSONValue {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   this value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String) -> UnsafeMutableJSONValue? {
        var pointer = pointer
        return pointer.withUTF8 { mutPtrGetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, nil, nil) }.map(UnsafeMutableJSONValue.init)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameters:
    ///   - pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///     this value.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it. It is
    ///     filled in even if only the last component of the pointer is missing.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(
        pointer: String,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        var pointer = pointer
        guard let value = pointer.withUTF8({ mutPtrGetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, rawContext(context), &err) }) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(value)
    }

    /// Insert a value at the location that a JSON Pointer refers to, relative to this value.
    ///
    /// If the location is an array index, the value is inserted before the element at that index;
    /// the index `-` appends to the array. If the location is an object key, a new pair is added.
    /// - Parameters:
    ///   - value: The value to insert. It must belong to `document` and must not already be in a
    ///     container.
    ///   - pointer: The JSON Pointer. It must not be empty.
    ///   - document: The document that this value belongs to, used to create missing parents.
    ///   - createParents: Whether to create the objects that are missing along the path.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Throws: ``JSONPointerError`` if the value cannot be inserted.
    public func add(
        _ value: UnsafeMutableJSONValue,
        atPointer pointer: String,
        in document: UnsafeMutableJSONDocument,
        createParents: Bool = true,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) {
        var err = RawPtrErr()
        var pointer = pointer
        let ok = pointer.withUTF8 {
            mutPtrAddx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, value.ptr, document.ptr, createParents, rawContext(context), &err)
        }
        if !ok {
            throw JSONPointerError(err)
        }
    }

    /// Set the value at the location that a JSON Pointer refers to, relative to this value.
    ///
    /// Unlike ``add(_:atPointer:in:createParents:context:)``, an existing array element or
    /// object pair at the location is replaced.
    /// - Parameters:
    ///   - value: The new value, or `nil` to remove the existing value. It must belong to
    ///     `document` and must not already be in a container.
    ///   - pointer: The JSON Pointer. It must not be empty.
    ///   - document: The document that this value belongs to, used to create missing parents.
    ///   - createParents: Whether to create the objects that are missing along the path.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Throws: ``JSONPointerError`` if the value cannot be set.
    public func set(
        _ value: UnsafeMutableJSONValue?,
        atPointer pointer: String,
        in document: UnsafeMutableJSONDocument,
        createParents: Bool = true,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) {
        var err = RawPtrErr()
        var pointer = pointer
        let ok = pointer.withUTF8 {
            mutPtrSetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, value?.ptr, document.ptr, createParents, rawContext(context), &err)
        }
        if !ok {
            throw JSONPointerError(err)
        }
    }

    /// Replace the existing value at the location that a JSON Pointer refers to, relative to this value.
    /// - Parameters:
    ///   - pointer: The JSON Pointer. It must not be empty.
    ///   - value: The new value. It must belong to the same document and must not already be in a
    ///     container.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Returns: The replaced value.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func replace(
        atPointer pointer: String,
        with value: UnsafeMutableJSONValue,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        var pointer = pointer
        guard let old = pointer.withUTF8({ mutPtrReplacex(ptr, $0.baseAddress ?? emptyUTF8, $0.count, value.ptr, rawContext(context), &err) }) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(old)
    }

    /// Remove the value at the location that a JSON Pointer refers to, relative to this value.
    /// - Parameters:
    ///   - pointer: The JSON Pointer. It must not be empty.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Returns: The removed value.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func remove(
        atPointer pointer: String,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        var pointer = pointer
        guard let old = pointer.withUTF8({ mutPtrRemovex(ptr, $0.baseAddress ?? emptyUTF8, $0.count, rawContext(context), &err) }) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(old)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameters:
    ///   - pointer: The UTF-8 bytes of the JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///     this value.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it. It is
    ///     filled in even if only the last component of the pointer is missing.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) -> UnsafeMutableJSONValue? {
        mutPtrGetx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, rawContext(context), nil).map(UnsafeMutableJSONValue.init)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to, relative to this value.
    /// - Parameters:
    ///   - pointer: The UTF-8 bytes of the JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///     this value.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it. It is
    ///     filled in even if only the last component of the pointer is missing.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(
        utf8Pointer pointer: UnsafeBufferPointer<UInt8>,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        guard let value = mutPtrGetx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, rawContext(context), &err) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(value)
    }

    /// Insert a value at the location that a JSON Pointer refers to, relative to this value.
    ///
    /// If the location is an array index, the value is inserted before the element at that index;
    /// the index `-` appends to the array. If the location is an object key, a new pair is added.
    /// - Parameters:
    ///   - value: The value to insert. It must belong to `document` and must not already be in a
    ///     container.
    ///   - pointer: The UTF-8 bytes of the JSON Pointer. It must not be empty.
    ///   - document: The document that this value belongs to, used to create missing parents.
    ///   - createParents: Whether to create the objects that are missing along the path.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Throws: ``JSONPointerError`` if the value cannot be inserted.
    public func add(
        _ value: UnsafeMutableJSONValue,
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        in document: UnsafeMutableJSONDocument,
        createParents: Bool = true,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) {
        var err = RawPtrErr()
        if !mutPtrAddx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, value.ptr, document.ptr, createParents, rawContext(context), &err) {
            throw JSONPointerError(err)
        }
    }

    /// Set the value at the location that a JSON Pointer refers to, relative to this value.
    ///
    /// Unlike ``add(_:atUTF8Pointer:in:createParents:context:)``, an existing array element or
    /// object pair at the location is replaced.
    /// - Parameters:
    ///   - value: The new value, or `nil` to remove the existing value. It must belong to
    ///     `document` and must not already be in a container.
    ///   - pointer: The UTF-8 bytes of the JSON Pointer. It must not be empty.
    ///   - document: The document that this value belongs to, used to create missing parents.
    ///   - createParents: Whether to create the objects that are missing along the path.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Throws: ``JSONPointerError`` if the value cannot be set.
    public func set(
        _ value: UnsafeMutableJSONValue?,
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        in document: UnsafeMutableJSONDocument,
        createParents: Bool = true,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) {
        var err = RawPtrErr()
        if !mutPtrSetx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, value?.ptr, document.ptr, createParents, rawContext(context), &err) {
            throw JSONPointerError(err)
        }
    }

    /// Replace the existing value at the location that a JSON Pointer refers to, relative to this value.
    /// - Parameters:
    ///   - pointer: The UTF-8 bytes of the JSON Pointer. It must not be empty.
    ///   - value: The new value. It must belong to the same document and must not already be in a
    ///     container.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Returns: The replaced value.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func replace(
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        with value: UnsafeMutableJSONValue,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        guard let old = mutPtrReplacex(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, value.ptr, rawContext(context), &err) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(old)
    }

    /// Remove the value at the location that a JSON Pointer refers to, relative to this value.
    /// - Parameters:
    ///   - pointer: The UTF-8 bytes of the JSON Pointer. It must not be empty.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Returns: The removed value.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func remove(
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        guard let old = mutPtrRemovex(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, rawContext(context), &err) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(old)
    }
}

extension UnsafeMutableJSONDocument {

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameter pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///   the root value.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(atPointer pointer: String) -> UnsafeMutableJSONValue? {
        var pointer = pointer
        return pointer.withUTF8 { mutDocPtrGetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, nil, nil) }.map(UnsafeMutableJSONValue.init)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameters:
    ///   - pointer: The JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///     the root value.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it. It is
    ///     filled in even if only the last component of the pointer is missing.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(
        pointer: String,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        var pointer = pointer
        guard let value = pointer.withUTF8({ mutDocPtrGetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, rawContext(context), &err) }) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(value)
    }

    /// Insert a value at the location that a JSON Pointer refers to.
    ///
    /// If the location is an array index, the value is inserted before the element at that index;
    /// the index `-` appends to the array. If the location is an object key, a new pair is added.
    /// An empty pointer sets the root of the document, if the document is empty.
    /// - Parameters:
    ///   - value: The value to insert. It must belong to this document and must not already be in
    ///     a container.
    ///   - pointer: The JSON Pointer.
    ///   - createParents: Whether to create the objects that are missing along the path.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Throws: ``JSONPointerError`` if the value cannot be inserted.
    public func add(
        _ value: UnsafeMutableJSONValue,
        atPointer pointer: String,
        createParents: Bool = true,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) {
        var err = RawPtrErr()
        var pointer = pointer
        let ok = pointer.withUTF8 {
            mutDocPtrAddx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, value.ptr, createParents, rawContext(context), &err)
        }
        if !ok {
            throw JSONPointerError(err)
        }
    }

    /// Set the value at the location that a JSON Pointer refers to.
    ///
    /// Unlike ``add(_:atPointer:createParents:context:)``, an existing array element or
    /// object pair at the location is replaced. An empty pointer sets the root of the document.
    /// - Parameters:
    ///   - value: The new value, or `nil` to remove the existing value. It must belong to this
    ///     document and must not already be in a container.
    ///   - pointer: The JSON Pointer.
    ///   - createParents: Whether to create the objects that are missing along the path.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Throws: ``JSONPointerError`` if the value cannot be set.
    public func set(
        _ value: UnsafeMutableJSONValue?,
        atPointer pointer: String,
        createParents: Bool = true,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) {
        var err = RawPtrErr()
        var pointer = pointer
        let ok = pointer.withUTF8 {
            mutDocPtrSetx(ptr, $0.baseAddress ?? emptyUTF8, $0.count, value?.ptr, createParents, rawContext(context), &err)
        }
        if !ok {
            throw JSONPointerError(err)
        }
    }

    /// Replace the existing value at the location that a JSON Pointer refers to.
    /// - Parameters:
    ///   - pointer: The JSON Pointer. An empty pointer replaces the root of the document.
    ///   - value: The new value. It must belong to this document and must not already be in a
    ///     container.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Returns: The replaced value.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func replace(
        atPointer pointer: String,
        with value: UnsafeMutableJSONValue,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        var pointer = pointer
        let replaced = pointer.withUTF8 {
            mutDocPtrReplacex(ptr, $0.baseAddress ?? emptyUTF8, $0.count, value.ptr, rawContext(context), &err)
        }
        guard let old = replaced else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(old)
    }

    /// Remove the value at the location that a JSON Pointer refers to.
    /// - Parameters:
    ///   - pointer: The JSON Pointer. An empty pointer removes the root of the document.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Returns: The removed value.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func remove(
        atPointer pointer: String,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        var pointer = pointer
        guard let old = pointer.withUTF8({ mutDocPtrRemovex(ptr, $0.baseAddress ?? emptyUTF8, $0.count, rawContext(context), &err) }) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(old)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameters:
    ///   - pointer: The UTF-8 bytes of the JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///     the root value.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it. It is
    ///     filled in even if only the last component of the pointer is missing.
    /// - Returns: The value, or `nil` if the pointer is invalid or does not refer to a value.
    public func value(
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) -> UnsafeMutableJSONValue? {
        mutDocPtrGetx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, rawContext(context), nil).map(UnsafeMutableJSONValue.init)
    }

    /// Returns the value that a JSON Pointer (RFC 6901) refers to.
    /// - Parameters:
    ///   - pointer: The UTF-8 bytes of the JSON Pointer, such as `"/users/0/name"`. An empty pointer refers to
    ///     the root value.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it. It is
    ///     filled in even if only the last component of the pointer is missing.
    /// - Returns: The value.
    /// - Throws: ``JSONPointerError`` if the pointer is invalid or does not refer to a value.
    public func resolve(
        utf8Pointer pointer: UnsafeBufferPointer<UInt8>,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        guard let value = mutDocPtrGetx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, rawContext(context), &err) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(value)
    }

    /// Insert a value at the location that a JSON Pointer refers to.
    ///
    /// If the location is an array index, the value is inserted before the element at that index;
    /// the index `-` appends to the array. If the location is an object key, a new pair is added.
    /// An empty pointer sets the root of the document, if the document is empty.
    /// - Parameters:
    ///   - value: The value to insert. It must belong to this document and must not already be in
    ///     a container.
    ///   - pointer: The UTF-8 bytes of the JSON Pointer.
    ///   - createParents: Whether to create the objects that are missing along the path.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Throws: ``JSONPointerError`` if the value cannot be inserted.
    public func add(
        _ value: UnsafeMutableJSONValue,
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        createParents: Bool = true,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) {
        var err = RawPtrErr()
        if !mutDocPtrAddx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, value.ptr, createParents, rawContext(context), &err) {
            throw JSONPointerError(err)
        }
    }

    /// Set the value at the location that a JSON Pointer refers to.
    ///
    /// Unlike ``add(_:atUTF8Pointer:createParents:context:)``, an existing array element or
    /// object pair at the location is replaced. An empty pointer sets the root of the document.
    /// - Parameters:
    ///   - value: The new value, or `nil` to remove the existing value. It must belong to this
    ///     document and must not already be in a container.
    ///   - pointer: The UTF-8 bytes of the JSON Pointer.
    ///   - createParents: Whether to create the objects that are missing along the path.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Throws: ``JSONPointerError`` if the value cannot be set.
    public func set(
        _ value: UnsafeMutableJSONValue?,
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        createParents: Bool = true,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) {
        var err = RawPtrErr()
        if !mutDocPtrSetx(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, value?.ptr, createParents, rawContext(context), &err) {
            throw JSONPointerError(err)
        }
    }

    /// Replace the existing value at the location that a JSON Pointer refers to.
    /// - Parameters:
    ///   - pointer: The UTF-8 bytes of the JSON Pointer. An empty pointer replaces the root of the document.
    ///   - value: The new value. It must belong to this document and must not already be in a
    ///     container.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Returns: The replaced value.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func replace(
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        with value: UnsafeMutableJSONValue,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        guard let old = mutDocPtrReplacex(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, value.ptr, rawContext(context), &err) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(old)
    }

    /// Remove the value at the location that a JSON Pointer refers to.
    /// - Parameters:
    ///   - pointer: The UTF-8 bytes of the JSON Pointer. An empty pointer removes the root of the document.
    ///   - context: On return, the position of the target. Pass `nil` if you do not need it.
    /// - Returns: The removed value.
    /// - Throws: ``JSONPointerError`` if the pointer does not refer to an existing value.
    @discardableResult
    public func remove(
        atUTF8Pointer pointer: UnsafeBufferPointer<UInt8>,
        context: UnsafeMutablePointer<UnsafeJSONPointerContext>? = nil
    ) throws(JSONPointerError) -> UnsafeMutableJSONValue {
        var err = RawPtrErr()
        guard let old = mutDocPtrRemovex(ptr, pointer.baseAddress ?? emptyUTF8, pointer.count, rawContext(context), &err) else {
            throw JSONPointerError(err)
        }
        return UnsafeMutableJSONValue(old)
    }
}
