extension UnsafeMutableJSONObject {

    /// Create a `null` value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addNull(forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addNull(forKey: key.description, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { _, val in
            val.setNull()
            return val
        }
    }

    /// Create a `null` value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addNull(forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { _, val in
                val.setNull()
                return val
            }
        }
    }

    /// Create a `null` value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addNull(forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { _, val in
            val.setNull()
            return val
        }
    }

    /// Create a boolean value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addBool(_ value: Bool, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addBool(value, forKey: key.description, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { _, val in
            val.setBool(value)
            return val
        }
    }

    /// Create a boolean value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addBool(_ value: Bool, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { _, val in
                val.setBool(value)
                return val
            }
        }
    }

    /// Create a boolean value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addBool(_ value: Bool, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { _, val in
            val.setBool(value)
            return val
        }
    }

    /// Create an unsigned integer value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addUnsignedInteger(_ value: UInt64, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addUnsignedInteger(value, forKey: key.description, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { _, val in
            val.setUInt(value)
            return val
        }
    }

    /// Create an unsigned integer value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addUnsignedInteger(_ value: UInt64, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { _, val in
                val.setUInt(value)
                return val
            }
        }
    }

    /// Create an unsigned integer value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addUnsignedInteger(_ value: UInt64, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { _, val in
            val.setUInt(value)
            return val
        }
    }

    /// Create a signed integer value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addInteger(_ value: Int64, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addInteger(value, forKey: key.description, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { _, val in
            val.setSInt(value)
            return val
        }
    }

    /// Create a signed integer value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addInteger(_ value: Int64, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { _, val in
                val.setSInt(value)
                return val
            }
        }
    }

    /// Create a signed integer value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addInteger(_ value: Int64, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { _, val in
            val.setSInt(value)
            return val
        }
    }

    /// Create a real number value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addReal(_ value: Double, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addReal(value, forKey: key.description, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { _, val in
            val.setDouble(value)
            return val
        }
    }

    /// Create a real number value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addReal(_ value: Double, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { _, val in
                val.setDouble(value)
                return val
            }
        }
    }

    /// Create a real number value and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addReal(_ value: Double, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { _, val in
            val.setDouble(value)
            return val
        }
    }

    /// Create a real number value that is written with single precision and add it at the end of
    /// the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addReal(_ value: Float, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addReal(value, forKey: key.description, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { _, val in
            val.setFloat(value)
            return val
        }
    }

    /// Create a real number value that is written with single precision and add it at the end of
    /// the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addReal(_ value: Float, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { _, val in
                val.setFloat(value)
                return val
            }
        }
    }

    /// Create a real number value that is written with single precision and add it at the end of
    /// the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The content of the new value.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addReal(_ value: Float, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { _, val in
            val.setFloat(value)
            return val
        }
    }

    /// Create a string value and add it at the end of the object under the given key. The string is
    /// copied into the document.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - string: The content of the new value.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addString(_ string: String, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addString(string, forKey: key.description, in: document) }
        var string = string
        return string.withUTF8 { string in
            mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { doc, val in
                guard let copied = unsafeMutStrncpy(doc, string.baseAddress ?? emptyUTF8, string.count) else { return nil }
                val.setStrn(copied, string.count)
                return val
            }
        }
    }

    /// Create a string value and add it at the end of the object under the given key. The string is
    /// copied into the document.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - string: The content of the new value.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addString(_ string: String, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var string = string
        var key = key
        return string.withUTF8 { string in
            key.withUTF8 {
                mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { doc, val in
                    guard let copied = unsafeMutStrncpy(doc, string.baseAddress ?? emptyUTF8, string.count) else { return nil }
                    val.setStrn(copied, string.count)
                    return val
                }
            }
        }
    }

    /// Create a string value and add it at the end of the object under the given key. The string is
    /// copied into the document.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - string: The content of the new value.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addString(_ string: String, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        var string = string
        return string.withUTF8 { string in
            mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { doc, val in
                guard let copied = unsafeMutStrncpy(doc, string.baseAddress ?? emptyUTF8, string.count) else { return nil }
                val.setStrn(copied, string.count)
                return val
            }
        }
    }

    /// Create a string value from a string literal, without copying it, and add it at the end of
    /// the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys. A string literal passed
    /// for `string` is inferred to be a `String`, which selects the method that copies it; write
    /// `"text" as StaticString` to select this one.
    /// - Parameters:
    ///   - string: The content of the new value.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addString(_ string: StaticString, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addString(string, forKey: key.description, in: document) }
        guard string.hasPointerRepresentation else { return addString(string.description, forKey: key, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { _, val in
            val.setStrn(string.utf8Start, string.utf8CodeUnitCount)
            if isStrNoEsc(string.utf8Start, string.utf8CodeUnitCount) { val.setStrNoEsc(true) }
            return val
        }
    }

    /// Create a string value from a string literal, without copying it, and add it at the end of
    /// the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys. A string literal passed
    /// for `string` is inferred to be a `String`, which selects the method that copies it; write
    /// `"text" as StaticString` to select this one.
    /// - Parameters:
    ///   - string: The content of the new value.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addString(_ string: StaticString, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        guard string.hasPointerRepresentation else { return addString(string.description, forKey: key, in: document) }
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { _, val in
                val.setStrn(string.utf8Start, string.utf8CodeUnitCount)
                if isStrNoEsc(string.utf8Start, string.utf8CodeUnitCount) { val.setStrNoEsc(true) }
                return val
            }
        }
    }

    /// Create a string value from a string literal, without copying it, and add it at the end of
    /// the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys. A string literal passed
    /// for `string` is inferred to be a `String`, which selects the method that copies it; write
    /// `"text" as StaticString` to select this one.
    /// - Parameters:
    ///   - string: The content of the new value.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addString(_ string: StaticString, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        guard string.hasPointerRepresentation else { return addString(string.description, forUTF8KeyNoCopy: key, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { _, val in
            val.setStrn(string.utf8Start, string.utf8CodeUnitCount)
            if isStrNoEsc(string.utf8Start, string.utf8CodeUnitCount) { val.setStrNoEsc(true) }
            return val
        }
    }

    /// Create a string value from UTF-8 bytes and add it at the end of the object under the given
    /// key. The bytes are copied into the document.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - utf8: The UTF-8 bytes of the string.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addString(utf8: UnsafeBufferPointer<UInt8>, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addString(utf8: utf8, forKey: key.description, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { doc, val in
            guard let copied = unsafeMutStrncpy(doc, utf8.baseAddress ?? emptyUTF8, utf8.count) else { return nil }
            val.setStrn(copied, utf8.count)
            return val
        }
    }

    /// Create a string value from UTF-8 bytes and add it at the end of the object under the given
    /// key. The bytes are copied into the document.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - utf8: The UTF-8 bytes of the string.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addString(utf8: UnsafeBufferPointer<UInt8>, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { doc, val in
                guard let copied = unsafeMutStrncpy(doc, utf8.baseAddress ?? emptyUTF8, utf8.count) else { return nil }
                val.setStrn(copied, utf8.count)
                return val
            }
        }
    }

    /// Create a string value from UTF-8 bytes and add it at the end of the object under the given
    /// key. The bytes are copied into the document.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - utf8: The UTF-8 bytes of the string.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addString(utf8: UnsafeBufferPointer<UInt8>, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { doc, val in
            guard let copied = unsafeMutStrncpy(doc, utf8.baseAddress ?? emptyUTF8, utf8.count) else { return nil }
            val.setStrn(copied, utf8.count)
            return val
        }
    }

    /// Create a string value that refers to memory you manage and add it at the end of the object
    /// under the given key.
    ///
    /// The bytes of the string are not copied, so they must stay valid and unchanged for as long as
    /// the document is in use. This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - utf8: The UTF-8 bytes of the string.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addString(utf8NoCopy utf8: UnsafeBufferPointer<UInt8>, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return addString(utf8NoCopy: utf8, forKey: key.description, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { _, val in
            val.setStrn(utf8.baseAddress ?? emptyUTF8, utf8.count)
            return val
        }
    }

    /// Create a string value that refers to memory you manage and add it at the end of the object
    /// under the given key.
    ///
    /// The bytes of the string are not copied, so they must stay valid and unchanged for as long as
    /// the document is in use. This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - utf8: The UTF-8 bytes of the string.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addString(utf8NoCopy utf8: UnsafeBufferPointer<UInt8>, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { _, val in
                val.setStrn(utf8.baseAddress ?? emptyUTF8, utf8.count)
                return val
            }
        }
    }

    /// Create a string value that refers to memory you manage and add it at the end of the object
    /// under the given key.
    ///
    /// The bytes of the string are not copied, so they must stay valid and unchanged for as long as
    /// the document is in use. This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - utf8: The UTF-8 bytes of the string.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addString(utf8NoCopy utf8: UnsafeBufferPointer<UInt8>, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { _, val in
            val.setStrn(utf8.baseAddress ?? emptyUTF8, utf8.count)
            return val
        }
    }

    /// Create an empty array and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: The new array, or `nil` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addArray(forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> UnsafeMutableJSONArray? {
        guard key.hasPointerRepresentation else { return addArray(forKey: key.description, in: document) }
        return mutObjAddContainer(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true, false).map(UnsafeMutableJSONArray.init)
    }

    /// Create an empty array and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: The new array, or `nil` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addArray(forKey key: String, in document: UnsafeMutableJSONDocument) -> UnsafeMutableJSONArray? {
        var key = key
        return key.withUTF8 {
            mutObjAddContainer(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false, false)
        }.map(UnsafeMutableJSONArray.init)
    }

    /// Create an empty array and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: The new array, or `nil` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addArray(forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> UnsafeMutableJSONArray? {
        mutObjAddContainer(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false, false).map(UnsafeMutableJSONArray.init)
    }

    /// Create an empty object and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: The new object, or `nil` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addObject(forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> UnsafeMutableJSONObject? {
        guard key.hasPointerRepresentation else { return addObject(forKey: key.description, in: document) }
        return mutObjAddContainer(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true, true).map(UnsafeMutableJSONObject.init)
    }

    /// Create an empty object and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: The new object, or `nil` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func addObject(forKey key: String, in document: UnsafeMutableJSONDocument) -> UnsafeMutableJSONObject? {
        var key = key
        return key.withUTF8 {
            mutObjAddContainer(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false, true)
        }.map(UnsafeMutableJSONObject.init)
    }

    /// Create an empty object and add it at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: The new object, or `nil` if memory allocation failed.
    @inlinable
    @discardableResult
    public func addObject(forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> UnsafeMutableJSONObject? {
        mutObjAddContainer(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false, true).map(UnsafeMutableJSONObject.init)
    }

    /// Add a value at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The value to add. It must belong to the same document and must not already be in
    ///     a container.
    ///   - key: The key, which is not copied.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func add(_ value: UnsafeMutableJSONValue, forKey key: StaticString, in document: UnsafeMutableJSONDocument) -> Bool {
        guard key.hasPointerRepresentation else { return add(value, forKey: key.description, in: document) }
        return mutObjAddWith(document.ptr, ptr, key.utf8Start, key.utf8CodeUnitCount, false, true) { _, _ in value.ptr }
    }

    /// Add a value at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The value to add. It must belong to the same document and must not already be in
    ///     a container.
    ///   - key: The key, which is copied into the document.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    @_disfavoredOverload
    public func add(_ value: UnsafeMutableJSONValue, forKey key: String, in document: UnsafeMutableJSONDocument) -> Bool {
        var key = key
        return key.withUTF8 {
            mutObjAddWith(document.ptr, ptr, $0.baseAddress ?? emptyUTF8, $0.count, true, false) { _, _ in value.ptr }
        }
    }

    /// Add a value at the end of the object under the given key.
    ///
    /// This is a constant time operation, and it can create duplicate keys.
    /// - Parameters:
    ///   - value: The value to add. It must belong to the same document and must not already be in
    ///     a container.
    ///   - key: The UTF-8 bytes of the key. They are not copied, so they must stay valid and
    ///     unchanged for as long as the document is in use.
    ///   - document: The document that the object belongs to.
    /// - Returns: `false` if memory allocation failed.
    @inlinable
    @discardableResult
    public func add(_ value: UnsafeMutableJSONValue, forUTF8KeyNoCopy key: UnsafeBufferPointer<UInt8>, in document: UnsafeMutableJSONDocument) -> Bool {
        mutObjAddWith(document.ptr, ptr, key.baseAddress ?? emptyUTF8, key.count, false, false) { _, _ in value.ptr }
    }
}
