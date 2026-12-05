/// The type of a JSON value.
@frozen
public enum JSONType: UInt8, Sendable, Hashable {

    /// No type. The value is invalid or uninitialized.
    case invalid = 0

    /// A raw string, written to JSON text exactly as it is stored.
    case raw = 1

    /// The `null` literal.
    case null = 2

    /// A boolean, with the subtype ``JSONSubtype/true`` or ``JSONSubtype/false``.
    case bool = 3

    /// A number, with the subtype ``JSONSubtype/unsignedInteger``, ``JSONSubtype/signedInteger`` or ``JSONSubtype/real``.
    case number = 4

    /// A string.
    case string = 5

    /// An array.
    case array = 6

    /// An object.
    case object = 7
}

/// The subtype of a JSON value, which refines its ``JSONType``.
@frozen
public struct JSONSubtype: RawRepresentable, Sendable, Hashable {

    /// Create a subtype from a raw value.
    /// - Parameter rawValue: The raw bit pattern of the subtype.
    @inlinable
    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    /// The raw bit pattern of the subtype.
    public let rawValue: UInt8

    /// No subtype.
    public static let none = JSONSubtype(rawValue: 0 << 3)

    /// The `false` subtype of a boolean.
    public static let `false` = JSONSubtype(rawValue: 0 << 3)

    /// The `true` subtype of a boolean.
    public static let `true` = JSONSubtype(rawValue: 1 << 3)

    /// The unsigned integer subtype of a number, stored as a `UInt64`.
    public static let unsignedInteger = JSONSubtype(rawValue: 0 << 3)

    /// The signed integer subtype of a number, stored as an `Int64`.
    public static let signedInteger = JSONSubtype(rawValue: 1 << 3)

    /// The real subtype of a number, stored as a `Double`.
    public static let real = JSONSubtype(rawValue: 2 << 3)

    /// The subtype of a string that needs no escaping when it is written.
    public static let noEscape = JSONSubtype(rawValue: 1 << 3)
}

/// The layout of the tag of a JSON value, which packs the value's type and subtype into one byte.
///
/// The lowest three bits of a tag are the ``JSONType`` and the next two bits are the
/// ``JSONSubtype``. The highest three bits are reserved.
public enum JSONTag {

    /// The bits of a tag that hold the type.
    public static let typeMask: UInt8 = 0x07

    /// The number of bits of a tag that hold the type.
    public static let typeBitCount = 3

    /// The bits of a tag that hold the subtype.
    public static let subtypeMask: UInt8 = 0x18

    /// The number of bits of a tag that hold the subtype.
    public static let subtypeBitCount = 2

    /// The bits of a tag that are reserved.
    public static let reservedMask: UInt8 = 0xE0

    /// The number of bits of a tag that are reserved.
    public static let reservedBitCount = 3

    /// The bits of a tag.
    public static let mask: UInt8 = 0xFF

    /// The number of bits of a tag.
    public static let bitCount = 8
}
