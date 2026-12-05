/// A description of JSON content, used to create values in a mutable document.
///
/// A `JSONElement` is not part of any document. When you hand one to a ``MutableJSONDocument`` or a
/// ``MutableJSONValue``, new values with the described content are created in that document. You can
/// write elements as literals:
///
/// ```swift
/// let document = MutableJSONDocument([
///     "name": "TJSON",
///     "tags": ["json", "swift"],
///     "stars": 5,
///     "archived": false,
///     "license": nil,
/// ])
/// ```
public enum JSONElement {

    /// A `null` value.
    case null

    /// A boolean.
    case bool(Bool)

    /// An unsigned integer.
    case unsignedInteger(UInt64)

    /// An integer. A non-negative integer is stored as an unsigned integer, as it is when read.
    case integer(Int64)

    /// A real number.
    case real(Double)

    /// A string.
    case string(String)

    /// Text that is written to JSON exactly as it is, without quotes or escaping.
    case raw(String)

    /// An array of elements.
    case array([JSONElement])

    /// An object with the given key-value pairs, in order. Duplicate keys are kept.
    case object([(key: String, value: JSONElement)])

    /// A deep copy of a value from an immutable document.
    case value(JSONValue)

    /// A deep copy of a value from a mutable document.
    case mutableValue(MutableJSONValue)
}

extension JSONElement: ExpressibleByNilLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByFloatLiteral, ExpressibleByStringLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {

    /// Creates a `null` element.
    public init(nilLiteral: ()) {
        self = .null
    }

    /// Creates a boolean element.
    public init(booleanLiteral value: Bool) {
        self = .bool(value)
    }

    /// Creates an integer element.
    public init(integerLiteral value: Int64) {
        self = .integer(value)
    }

    /// Creates a real number element.
    public init(floatLiteral value: Double) {
        self = .real(value)
    }

    /// Creates a string element.
    public init(stringLiteral value: String) {
        self = .string(value)
    }

    /// Creates an array element.
    public init(arrayLiteral elements: JSONElement...) {
        self = .array(elements)
    }

    /// Creates an object element.
    public init(dictionaryLiteral elements: (String, JSONElement)...) {
        self = .object(elements.map { (key: $0.0, value: $0.1) })
    }
}

func materialize(_ element: JSONElement, _ doc: MutDocPtr) -> MutValPtr? {
    switch element {
    case .null:
        return mutNull(doc)
    case let .bool(value):
        return mutBool(doc, value)
    case let .unsignedInteger(value):
        return mutUInt(doc, value)
    case let .integer(value):
        return value < 0 ? mutSInt(doc, value) : mutUInt(doc, UInt64(value))
    case let .real(value):
        return mutDouble(doc, value)
    case var .string(value):
        return value.withUTF8 { mutStrncpy(doc, $0.baseAddress ?? emptyUTF8, $0.count) }
    case var .raw(value):
        return value.withUTF8 { mutRawncpy(doc, $0.baseAddress ?? emptyUTF8, $0.count) }
    case let .array(elements):
        guard let arr = mutArr(doc) else { return nil }
        for element in elements {
            guard let val = materialize(element, doc) else { return nil }
            mutArrAppend(arr, val)
        }
        return arr
    case let .object(members):
        guard let obj = mutObj(doc) else { return nil }
        for member in members {
            var name = member.key
            guard let key = name.withUTF8({ mutStrncpy(doc, $0.baseAddress ?? emptyUTF8, $0.count) }),
                  let val = materialize(member.value, doc)
            else { return nil }
            _ = mutObjAdd(obj, key, val)
        }
        return obj
    case let .value(value):
        return valMutCopy(doc, value.ptr)
    case let .mutableValue(value):
        return mutValMutCopy(doc, value.ptr)
    }
}

func allocated<Pointee>(_ pointer: UnsafeMutablePointer<Pointee>?) -> UnsafeMutablePointer<Pointee> {
    guard let pointer else {
        fatalError("TJSON: memory allocation failed")
    }
    return pointer
}
