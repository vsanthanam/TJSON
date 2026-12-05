/// Options that control how JSON text is written.
///
/// The default behavior, with no options, writes minified JSON, leaves non-ASCII characters
/// unescaped, and raises an error for `inf` or `nan` numbers and for strings that are not valid
/// UTF-8.
@frozen
public struct JSONWriteOptions: OptionSet, Sendable, Hashable {

    /// Create a set of write options from a raw value.
    /// - Parameter rawValue: The raw bit pattern of the options.
    @inlinable
    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// The raw bit pattern of the options.
    public let rawValue: UInt32

    /// Write pretty-printed JSON with an indent of four spaces.
    public static let pretty = JSONWriteOptions(rawValue: 1 << 0)

    /// Escape non-ASCII characters as `\uXXXX`, so that the output is ASCII only.
    public static let escapeUnicode = JSONWriteOptions(rawValue: 1 << 1)

    /// Escape `/` as `\/`.
    public static let escapeSlashes = JSONWriteOptions(rawValue: 1 << 2)

    /// Write `inf` and `nan` numbers as the `Infinity` and `NaN` literals instead of raising an error.
    ///
    /// The output is not standard JSON.
    public static let allowInfAndNaN = JSONWriteOptions(rawValue: 1 << 3)

    /// Write `inf` and `nan` numbers as `null` instead of raising an error.
    ///
    /// This option takes precedence over ``allowInfAndNaN``.
    public static let infAndNaNAsNull = JSONWriteOptions(rawValue: 1 << 4)

    /// Allow invalid Unicode when writing string values.
    ///
    /// Invalid bytes are copied unchanged, or written as the escaped replacement character `�`
    /// when ``escapeUnicode`` is also set. Without this option, invalid Unicode raises an error.
    public static let allowInvalidUnicode = JSONWriteOptions(rawValue: 1 << 5)

    /// Write pretty-printed JSON with an indent of two spaces.
    ///
    /// This option takes precedence over ``pretty``.
    public static let prettyTwoSpaces = JSONWriteOptions(rawValue: 1 << 6)

    /// Add a single newline character at the end of the output.
    public static let newlineAtEnd = JSONWriteOptions(rawValue: 1 << 7)

    /// Use lowercase hexadecimal digits in `\uXXXX` escapes.
    public static let lowercaseHex = JSONWriteOptions(rawValue: 1 << 8)

    /// Write pretty-printed JSON indented with tabs.
    ///
    /// This option takes precedence over ``pretty`` and ``prettyTwoSpaces``.
    public static let prettyTabs = JSONWriteOptions(rawValue: 1 << 9)

    /// Write a trailing comma after the last element of every non-empty object and array.
    ///
    /// The output is not standard JSON.
    public static let trailingCommas = JSONWriteOptions(rawValue: 1 << 10)

    /// Write real numbers with single precision, as the shortest text that reads back as the same
    /// `Float`.
    ///
    /// This option is ignored if ``fixedPrecision(_:)`` is also set.
    public static let singlePrecision = JSONWriteOptions(rawValue: 1 << 27)

    /// The number of the highest bits of ``rawValue`` that control how real numbers are written.
    public static let realNumberFormatBitCount = 8

    /// The number of the highest bits of ``rawValue`` that hold the precision of
    /// ``fixedPrecision(_:)``.
    public static let fixedPrecisionBitCount = 4

    /// Write real numbers in fixed-point notation with at most the given number of digits after the
    /// decimal point.
    ///
    /// This is similar to `%.Nf` in `printf`, with trailing zeros removed. Numbers too large to
    /// write in fixed-point notation are written in the shortest form instead.
    /// - Parameter digits: The maximum number of digits after the decimal point, from 1 to 15.
    /// - Returns: The write option.
    @inlinable
    public static func fixedPrecision(_ digits: Int) -> JSONWriteOptions {
        JSONWriteOptions(rawValue: UInt32(truncatingIfNeeded: digits & 0xF) << 28)
    }
}
