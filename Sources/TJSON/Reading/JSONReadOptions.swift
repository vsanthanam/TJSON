/// Options that control how JSON text is read.
///
/// The default behavior, with no options, is strict RFC 8259 conformance: numbers are read as
/// 64-bit unsigned integers, 64-bit signed integers or double-precision floating-point numbers,
/// the input must be valid UTF-8, and nothing may follow the document other than whitespace.
@frozen
public struct JSONReadOptions: OptionSet, Sendable, Hashable {

    /// Create a set of read options from a raw value.
    /// - Parameter rawValue: The raw bit pattern of the options.
    @inlinable
    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// The raw bit pattern of the options.
    public let rawValue: UInt32

    /// Stop when the document is complete instead of raising an error if content follows it.
    ///
    /// This option is useful for reading a small JSON document embedded in larger data, such as
    /// newline-delimited JSON. Use the document's read size to find where the document ended.
    public static let stopWhenDone = JSONReadOptions(rawValue: 1 << 1)

    /// Allow a single trailing comma at the end of an object or array, such as `[1,2,3,]`.
    public static let allowTrailingCommas = JSONReadOptions(rawValue: 1 << 2)

    /// Allow C-style single-line and multi-line comments.
    public static let allowComments = JSONReadOptions(rawValue: 1 << 3)

    /// Allow `inf`, `infinity` and `nan` literals in any letter case, with an optional sign.
    public static let allowInfAndNaN = JSONReadOptions(rawValue: 1 << 4)

    /// Read every number as a raw string without parsing it.
    ///
    /// Numbers read this way have the type ``JSONType/raw``. The text is still validated against
    /// the JSON number grammar.
    public static let numberAsRaw = JSONReadOptions(rawValue: 1 << 5)

    /// Allow invalid Unicode when reading string values.
    ///
    /// Invalid characters inside a string are passed through unchanged, though escape sequences are
    /// still validated. Strings read with this option may not be valid UTF-8, so handle them with care.
    public static let allowInvalidUnicode = JSONReadOptions(rawValue: 1 << 6)

    /// Read big numbers as raw strings.
    ///
    /// This applies to integers that cannot be represented by `UInt64` or `Int64`, and to
    /// floating-point numbers that cannot be represented by a finite `Double`. This option is
    /// overridden by ``numberAsRaw``.
    public static let bignumAsRaw = JSONReadOptions(rawValue: 1 << 7)

    /// Allow a UTF-8 byte order mark at the start of the input, and skip it.
    public static let allowBOM = JSONReadOptions(rawValue: 1 << 8)

    /// Allow extended number formats: hexadecimal numbers such as `0x7B`, numbers with a leading or
    /// trailing decimal point such as `.123` and `123.`, and numbers with a leading plus sign.
    public static let allowExtendedNumbers = JSONReadOptions(rawValue: 1 << 9)

    /// Allow extended escape sequences in strings: `\a`, `\e`, `\v`, `\'`, `\?`, `\0`, `\xNN`,
    /// escaped line continuations, and unknown escapes that stand for the escaped character.
    public static let allowExtendedEscapes = JSONReadOptions(rawValue: 1 << 10)

    /// Allow extended whitespace characters, including vertical tab, form feed, no-break space and
    /// the Unicode space separators, line separator and paragraph separator.
    public static let allowExtendedWhitespace = JSONReadOptions(rawValue: 1 << 11)

    /// Allow strings enclosed in single quotes, such as `'ab'`.
    public static let allowSingleQuotedStrings = JSONReadOptions(rawValue: 1 << 12)

    /// Allow object keys without quotes, such as `{a:1}`.
    ///
    /// An unquoted key is an ECMAScript identifier name, though the reader does not verify that every
    /// non-ASCII character is a valid identifier character.
    public static let allowUnquotedKeys = JSONReadOptions(rawValue: 1 << 13)

    /// Allow unescaped control characters, other than line terminators, inside strings.
    public static let allowUnescapedControlCharacters = JSONReadOptions(rawValue: 1 << 14)

    /// Allow the JSON5 format.
    ///
    /// This option combines ``allowTrailingCommas``, ``allowComments``, ``allowInfAndNaN``,
    /// ``allowExtendedNumbers``, ``allowExtendedEscapes``, ``allowExtendedWhitespace``,
    /// ``allowSingleQuotedStrings``, ``allowUnquotedKeys`` and ``allowUnescapedControlCharacters``.
    public static let json5: JSONReadOptions = [
        .allowTrailingCommas,
        .allowComments,
        .allowInfAndNaN,
        .allowExtendedNumbers,
        .allowExtendedEscapes,
        .allowExtendedWhitespace,
        .allowSingleQuotedStrings,
        .allowUnquotedKeys,
        .allowUnescapedControlCharacters
    ]
}
