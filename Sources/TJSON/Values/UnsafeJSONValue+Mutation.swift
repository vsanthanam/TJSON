extension UnsafeJSONValue {

    /// Whether the value and another value have the same content.
    ///
    /// Containers are compared recursively. Objects are equal if they have the same key-value pairs
    /// in any order, and numbers are equal if they have the same type and value.
    /// - Parameter other: The value to compare with.
    /// - Returns: `true` if the values are equal.
    public func isEqual(to other: UnsafeJSONValue) -> Bool {
        valEquals(ptr, other.ptr)
    }

    /// Change the value to `null`, in place.
    ///
    /// An array or an object cannot be changed, because the values that follow it in the document
    /// are located through it.
    /// - Returns: `false` if the value is an array or an object.
    @inlinable
    @discardableResult
    public func setNull() -> Bool {
        guard !ptr.isContainer else { return false }
        ptr.pointee.tag = 2
        return true
    }

    /// Change the value to a boolean, in place.
    /// - Parameter value: The new content.
    /// - Returns: `false` if the value is an array or an object.
    @inlinable
    @discardableResult
    public func set(_ value: Bool) -> Bool {
        guard !ptr.isContainer else { return false }
        ptr.pointee.tag = value ? 3 | 8 : 3
        return true
    }

    /// Change the value to an unsigned integer, in place.
    /// - Parameter value: The new content.
    /// - Returns: `false` if the value is an array or an object.
    @inlinable
    @discardableResult
    public func set(_ value: UInt64) -> Bool {
        guard !ptr.isContainer else { return false }
        ptr.pointee.tag = 4
        ptr.pointee.uni = value
        return true
    }

    /// Change the value to a signed integer, in place.
    /// - Parameter value: The new content.
    /// - Returns: `false` if the value is an array or an object.
    @inlinable
    @discardableResult
    public func set(_ value: Int64) -> Bool {
        guard !ptr.isContainer else { return false }
        ptr.pointee.tag = 4 | 8
        ptr.pointee.uni = UInt64(bitPattern: value)
        return true
    }

    /// Change the value to a signed integer, in place.
    /// - Parameter value: The new content.
    /// - Returns: `false` if the value is an array or an object.
    @inlinable
    @discardableResult
    public func set(_ value: Int) -> Bool {
        set(Int64(value))
    }

    /// Change the value to a real number, in place.
    /// - Parameter value: The new content.
    /// - Returns: `false` if the value is an array or an object.
    @inlinable
    @discardableResult
    public func set(_ value: Double) -> Bool {
        guard !ptr.isContainer else { return false }
        ptr.pointee.tag = 4 | 16
        ptr.pointee.uni = value.bitPattern
        return true
    }

    /// Change the value to a real number that is written with single precision, in place.
    /// - Parameter value: The new content.
    /// - Returns: `false` if the value is an array or an object.
    @inlinable
    @discardableResult
    public func set(_ value: Float) -> Bool {
        guard !ptr.isContainer else { return false }
        ptr.pointee.tag = (4 | 16) | (1 << 59)
        ptr.pointee.uni = Double(value).bitPattern
        return true
    }

    /// Change the value to a string that refers to memory you manage, in place.
    ///
    /// The bytes are not copied, so they must stay valid and unchanged for as long as the value
    /// refers to them.
    /// - Parameter utf8: The UTF-8 bytes of the string.
    /// - Returns: `false` if the value is an array or an object.
    @inlinable
    @discardableResult
    public func set(utf8NoCopy utf8: UnsafeBufferPointer<UInt8>) -> Bool {
        guard !ptr.isContainer else { return false }
        ptr.pointee.tag = (UInt64(truncatingIfNeeded: utf8.count) << 8) | 5
        ptr.pointee.uni = UInt64(UInt(bitPattern: utf8.baseAddress ?? emptyUTF8))
        return true
    }

    /// Change the value to a raw string that refers to memory you manage, in place.
    ///
    /// A raw string is written to JSON text exactly as it is, without quotes or escaping. The bytes
    /// are not copied, so they must stay valid and unchanged for as long as the value refers to them.
    /// - Parameter utf8: The UTF-8 bytes of the raw string.
    /// - Returns: `false` if the value is an array or an object.
    @inlinable
    @discardableResult
    public func set(rawUTF8NoCopy utf8: UnsafeBufferPointer<UInt8>) -> Bool {
        guard !ptr.isContainer else { return false }
        ptr.pointee.tag = (UInt64(truncatingIfNeeded: utf8.count) << 8) | 1
        ptr.pointee.uni = UInt64(UInt(bitPattern: utf8.baseAddress ?? emptyUTF8))
        return true
    }

    /// Set whether the string can be written without checking it for characters that need escaping.
    ///
    /// Only mark a string this way if it consists solely of printable ASCII characters other than
    /// `"` and `\`.
    /// - Parameter noEscape: Whether the string needs no escaping.
    /// - Returns: `false` if the value is not a string.
    @inlinable
    @discardableResult
    public func setStringNeedsNoEscaping(_ noEscape: Bool) -> Bool {
        guard isString else { return false }
        ptr.pointee.tag &= ~0x18
        if noEscape { ptr.pointee.tag |= 8 }
        return true
    }

    /// Set the number of digits after the decimal point with which the real number is written.
    ///
    /// This overrides ``JSONWriteOptions/fixedPrecision(_:)`` for this value.
    /// - Parameter digits: The maximum number of digits after the decimal point, from 1 to 15, or
    ///   `0` to write the shortest text that reads back as the same number.
    /// - Returns: `false` if the value is not a real number.
    @inlinable
    @discardableResult
    public func setFixedPrecision(_ digits: Int) -> Bool {
        guard isReal else { return false }
        ptr.pointee.tag &= ~(0xF << 60)
        ptr.pointee.tag |= UInt64(truncatingIfNeeded: digits & 0xF) << 60
        return true
    }

    /// Set whether the real number is written with single precision.
    ///
    /// This overrides ``JSONWriteOptions/singlePrecision`` for this value.
    /// - Parameter singlePrecision: Whether to write the number as a `Float`.
    /// - Returns: `false` if the value is not a real number.
    @inlinable
    @discardableResult
    public func setSinglePrecision(_ singlePrecision: Bool) -> Bool {
        guard isReal else { return false }
        if singlePrecision {
            ptr.pointee.tag |= 1 << 59
        } else {
            ptr.pointee.tag &= ~(1 << 59)
        }
        return true
    }
}
