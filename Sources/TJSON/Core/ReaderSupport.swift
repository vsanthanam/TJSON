#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#elseif canImport(WASILibc)
import WASILibc
#elseif os(Windows)
import ucrt
#endif

let rfInsitu: UInt32 = 1 << 0
let rfStopWhenDone: UInt32 = 1 << 1
let rfAllowTrailingCommas: UInt32 = 1 << 2
let rfAllowComments: UInt32 = 1 << 3
let rfAllowInfAndNan: UInt32 = 1 << 4
let rfNumberAsRaw: UInt32 = 1 << 5
let rfAllowInvalidUnicode: UInt32 = 1 << 6
let rfBignumAsRaw: UInt32 = 1 << 7
let rfAllowBOM: UInt32 = 1 << 8
let rfAllowExtNumber: UInt32 = 1 << 9
let rfAllowExtEscape: UInt32 = 1 << 10
let rfAllowExtWhitespace: UInt32 = 1 << 11
let rfAllowSingleQuotedStr: UInt32 = 1 << 12
let rfAllowUnquotedKey: UInt32 = 1 << 13
let rfAllowUnescapedCtrl: UInt32 = 1 << 14
let rfAllowTrivia: UInt32 = rfAllowComments | rfAllowExtWhitespace
let rfJSON5: UInt32 = rfAllowTrailingCommas | rfAllowComments | rfAllowInfAndNan | rfAllowExtNumber |
    rfAllowExtEscape | rfAllowExtWhitespace | rfAllowSingleQuotedStr | rfAllowUnquotedKey | rfAllowUnescapedCtrl

let rcSuccess: UInt32 = 0
let rcInvalidParameter: UInt32 = 1
let rcMemoryAllocation: UInt32 = 2
let rcEmptyContent: UInt32 = 3
let rcUnexpectedContent: UInt32 = 4
let rcUnexpectedEnd: UInt32 = 5
let rcUnexpectedCharacter: UInt32 = 6
let rcJSONStructure: UInt32 = 7
let rcInvalidComment: UInt32 = 8
let rcInvalidNumber: UInt32 = 9
let rcInvalidString: UInt32 = 10
let rcLiteral: UInt32 = 11
let rcFileOpen: UInt32 = 12
let rcFileRead: UInt32 = 13
let rcMore: UInt32 = 14
let rcDepth: UInt32 = 15

let readerEstimatedPrettyRatio = 16
let readerEstimatedMinifyRatio = 6

enum Msg: UInt8 {
    case none
    case fopen
    case fread
    case fwrite
    case fclose
    case malloc
    case charT
    case charF
    case charN
    case char
    case arrEnd
    case objKey
    case objSep
    case objEnd
    case garbage
    case notEnd
    case comment
    case comma
    case nanInf
    case errType
    case errBOM
    case errUTF8
    case errUTF16
    case errUTF32
    case depth
    case inputDataNull
    case inputLengthZero
    case inputDataEmpty
    case inputFileNull
    case inputPathNull
    case inputParameterNull
    case outputValueNull
    case noDigitAfterSign
    case leadingZero
    case noDigitAfterDecimalPoint
    case noDigitAfterExponentSign
    case numberIsInfinity
    case invalidHexNumber
    case hexNumberOverflow
    case invalidEscapedSequence
    case invalidHighSurrogate
    case noLowSurrogate
    case invalidEscape
    case invalidLowSurrogate
    case invalidUTF8
    case octalEscape
    case invalidNumberEscape
    case invalidHexEscape
    case unexpectedControl
    case unclosedString
    case unexpectedCharacterInKey
    case invalidEscapedCharacter
    case incrNotFinished
    case incrInvalidState
    case incrStateNull
    case incrLengthTooLarge
    case incrRootValue
    case incrNumberTooLong

    var text: String {
        switch self {
        case .none: ""
        case .fopen: "failed to open file"
        case .fread: "failed to read file"
        case .fwrite: "failed to write file"
        case .fclose: "failed to close file"
        case .malloc: "failed to allocate memory"
        case .charT: "invalid literal, expected 'true'"
        case .charF: "invalid literal, expected 'false'"
        case .charN: "invalid literal, expected 'null'"
        case .char: "unexpected character, expected a JSON value"
        case .arrEnd: "unexpected character, expected ',' or ']'"
        case .objKey: "unexpected character, expected a string key"
        case .objSep: "unexpected character, expected ':' after key"
        case .objEnd: "unexpected character, expected ',' or '}'"
        case .garbage: "unexpected content after document"
        case .notEnd: "unexpected end of data"
        case .comment: "unclosed multiline comment"
        case .comma: "trailing comma is not allowed"
        case .nanInf: "nan or inf number is not allowed"
        case .errType: "invalid JSON value type"
        case .errBOM: "UTF-8 byte order mark (BOM) is not supported"
        case .errUTF8: "invalid utf-8 encoding in string"
        case .errUTF16: "UTF-16 encoding is not supported"
        case .errUTF32: "UTF-32 encoding is not supported"
        case .depth: "depth limit exceeded"
        case .inputDataNull: "input data is NULL"
        case .inputLengthZero: "input length is 0"
        case .inputDataEmpty: "input data is empty"
        case .inputFileNull: "input file is NULL"
        case .inputPathNull: "input path is NULL"
        case .inputParameterNull: "input parameter is NULL"
        case .outputValueNull: "output value is NULL"
        case .noDigitAfterSign: "no digit after sign"
        case .leadingZero: "number with leading zero is not allowed"
        case .noDigitAfterDecimalPoint: "no digit after decimal point"
        case .noDigitAfterExponentSign: "no digit after exponent sign"
        case .numberIsInfinity: "number is infinity when parsed as double"
        case .invalidHexNumber: "invalid hex number"
        case .hexNumberOverflow: "hex number overflow"
        case .invalidEscapedSequence: "invalid escaped sequence in string"
        case .invalidHighSurrogate: "invalid high surrogate in string"
        case .noLowSurrogate: "no low surrogate in string"
        case .invalidEscape: "invalid escape in string"
        case .invalidLowSurrogate: "invalid low surrogate in string"
        case .invalidUTF8: "invalid UTF-8 encoding in string"
        case .octalEscape: "octal escape is not allowed"
        case .invalidNumberEscape: "invalid number escape"
        case .invalidHexEscape: "invalid hex escape"
        case .unexpectedControl: "unexpected control character in string"
        case .unclosedString: "unclosed string"
        case .unexpectedCharacterInKey: "unexpected character in key"
        case .invalidEscapedCharacter: "invalid escaped character"
        case .incrNotFinished: "need more data"
        case .incrInvalidState: "invalid incremental state"
        case .incrStateNull: "input state is NULL"
        case .incrLengthTooLarge: "length is greater than total input length"
        case .incrRootValue: "unexpected character, expected a valid root value"
        case .incrNumberTooLong: "number too long"
        }
    }
}

struct RawReadError {
    var code: UInt32 = 0
    var msg: Msg = .none
    var pos: Int = 0
}

struct ScanResult {
    var cur: BytePtr
    var pre: BytePtr
    var msg: Msg

    @inline(__always)
    var ok: Bool {
        msg == .none
    }
}

@inline(__always)
func readTrue(_ cur: inout BytePtr, _ val: ValPtr) -> Bool {
    if _fastPath(load32(cur) == pat32(0x74, 0x72, 0x75, 0x65)) {
        val.pointee.tag = UInt64(typeBool | subtypeTrue)
        cur += 4
        return true
    }
    return false
}

@inline(__always)
func readFalse(_ cur: inout BytePtr, _ val: ValPtr) -> Bool {
    if _fastPath(load32(cur + 1) == pat32(0x61, 0x6C, 0x73, 0x65)) {
        val.pointee.tag = UInt64(typeBool | subtypeFalse)
        cur += 5
        return true
    }
    return false
}

@inline(__always)
func readNull(_ cur: inout BytePtr, _ val: ValPtr) -> Bool {
    if _fastPath(load32(cur) == pat32(0x6E, 0x75, 0x6C, 0x6C)) {
        val.pointee.tag = UInt64(typeNull)
        cur += 4
        return true
    }
    return false
}

@inline(__always)
private func finishInfNan(_ hdr: BytePtr, _ cur: BytePtr, _ pre: BytePtr, _ flg: UInt32, _ val: ValPtr, _ bits: UInt64) -> ScanResult {
    if flg & rfNumberAsRaw != 0 {
        pre.pointee = 0
        val.pointee.tag = (UInt64(truncatingIfNeeded: cur - hdr) << tagBit) | UInt64(typeRaw)
        val.str = UnsafePointer(hdr)
        return ScanResult(cur: cur, pre: cur, msg: .none)
    }
    val.pointee.tag = UInt64(typeNum | subtypeReal)
    val.pointee.uni = bits
    return ScanResult(cur: cur, pre: pre, msg: .none)
}

@inline(never)
func readInf(_ t: Tables, _ ptr: BytePtr, _ pre: BytePtr, _ flg: UInt32, _ val: ValPtr) -> ScanResult {
    let hdr = ptr
    var cur = ptr
    let sign = cur.pointee == 0x2D
    if cur.pointee == 0x2B && flg & rfAllowExtNumber == 0 {
        return ScanResult(cur: ptr, pre: pre, msg: .char)
    }
    cur += signLen(t, cur.pointee)
    if charToLower(cur[0]) == 0x69 && charToLower(cur[1]) == 0x6E && charToLower(cur[2]) == 0x66 {
        if charToLower(cur[3]) == 0x69 {
            if charToLower(cur[4]) == 0x6E && charToLower(cur[5]) == 0x69 &&
                charToLower(cur[6]) == 0x74 && charToLower(cur[7]) == 0x79 {
                cur += 8
            } else {
                return ScanResult(cur: ptr, pre: pre, msg: .char)
            }
        } else {
            cur += 3
        }
        return finishInfNan(hdr, cur, pre, flg, val, f64BitsInf | (sign ? 1 << 63 : 0))
    }
    return ScanResult(cur: ptr, pre: pre, msg: .char)
}

@inline(never)
func readNan(_ t: Tables, _ ptr: BytePtr, _ pre: BytePtr, _ flg: UInt32, _ val: ValPtr) -> ScanResult {
    let hdr = ptr
    var cur = ptr
    let sign = cur.pointee == 0x2D
    if cur.pointee == 0x2B && flg & rfAllowExtNumber == 0 {
        return ScanResult(cur: ptr, pre: pre, msg: .char)
    }
    cur += signLen(t, cur.pointee)
    if charToLower(cur[0]) == 0x6E && charToLower(cur[1]) == 0x61 && charToLower(cur[2]) == 0x6E {
        cur += 3
        return finishInfNan(hdr, cur, pre, flg, val, f64BitsNaN | (sign ? 1 << 63 : 0))
    }
    return ScanResult(cur: ptr, pre: pre, msg: .char)
}

@inline(never)
func readInfOrNan(_ t: Tables, _ ptr: BytePtr, _ pre: BytePtr, _ flg: UInt32, _ val: ValPtr) -> ScanResult {
    let r = readInf(t, ptr, pre, flg, val)
    if r.ok { return r }
    return readNan(t, ptr, pre, flg, val)
}

@inline(never)
func readNumRaw(_ t: Tables, _ ptr: BytePtr, _ pre: BytePtr, _ flg: UInt32, _ val: ValPtr) -> ScanResult {
    let hdr = ptr
    var cur = ptr

    @inline(__always)
    func raw(_ cur: BytePtr) -> ScanResult {
        val.pointee.tag = (UInt64(truncatingIfNeeded: cur - hdr) << tagBit) | UInt64(typeRaw)
        val.str = UnsafePointer(hdr)
        pre.pointee = 0
        return ScanResult(cur: cur, pre: cur, msg: .none)
    }

    cur += cur.pointee == 0x2D ? 1 : 0

    var readDouble = false
    while _slowPath(!charIsDigit(t, cur.pointee)) {
        if flg & rfAllowExtNumber != 0 {
            if cur.pointee == 0x2B && cur == hdr {
                cur += 1
                continue
            }
            if cur.pointee == 0x2E && charIsDigit(t, cur[1]) {
                readDouble = true
                break
            }
        }
        if flg & rfAllowInfAndNan != 0 {
            let r = readInfOrNan(t, ptr, pre, flg, val)
            if r.ok { return r }
        }
        return ScanResult(cur: cur, pre: pre, msg: .noDigitAfterSign)
    }

    if !readDouble {
        if cur.pointee == 0x30 {
            cur += 1
            if _slowPath(charIsDigit(t, cur.pointee)) {
                return ScanResult(cur: cur - 1, pre: pre, msg: .leadingZero)
            }
            if !charIsFP(t, cur.pointee) {
                if flg & rfAllowExtNumber != 0 && charToLower(cur.pointee) == 0x78 {
                    cur += 1
                    if !charIsHex(t, cur.pointee) {
                        return ScanResult(cur: cur, pre: pre, msg: .invalidHexNumber)
                    }
                    while charIsHex(t, cur.pointee) { cur += 1 }
                }
                return raw(cur)
            }
        } else {
            while charIsDigit(t, cur.pointee) { cur += 1 }
            if !charIsFP(t, cur.pointee) { return raw(cur) }
        }
    }

    if cur.pointee == 0x2E {
        cur += 1
        if !charIsDigit(t, cur.pointee) {
            if flg & rfAllowExtNumber != 0 {
                if !charIsExp(t, cur.pointee) { return raw(cur) }
            } else {
                return ScanResult(cur: cur, pre: pre, msg: .noDigitAfterDecimalPoint)
            }
        }
        while charIsDigit(t, cur.pointee) { cur += 1 }
    }

    if charIsExp(t, cur.pointee) {
        cur += 1 + signLen(t, cur[1])
        if !charIsDigit(t, cur.pointee) {
            return ScanResult(cur: cur, pre: pre, msg: .noDigitAfterExponentSign)
        }
        while charIsDigit(t, cur.pointee) { cur += 1 }
    }

    return raw(cur)
}

@inline(never)
func readNumHex(_ t: Tables, _ ptr: BytePtr, _ pre: BytePtr, _ flg: UInt32, _ val: ValPtr) -> ScanResult {
    let hdr = ptr
    var cur = ptr
    var sig: UInt64 = 0
    var i = 0

    let sign = cur.pointee == 0x2D
    cur += (cur.pointee == 0x2D || cur.pointee == 0x2B ? 1 : 0) + 2
    while cur.pointee == 0x30 && charIsHex(t, cur[1]) { cur += 1 }

    while i < 16 {
        let c = t.hexConv[Int(cur[i])]
        if c == 0xF0 { break }
        sig <<= 4
        sig |= UInt64(c)
        i += 1
    }

    if _slowPath(i == 0) {
        return ScanResult(cur: ptr, pre: pre, msg: .invalidHexNumber)
    }

    if _slowPath(i == 16) {
        if charIsHex(t, cur[16]) || (sign && sig > (1 << 63)) {
            if flg & rfBignumAsRaw == 0 {
                return ScanResult(cur: ptr, pre: pre, msg: .hexNumberOverflow)
            }
            cur += 16
            while charIsHex(t, cur.pointee) { cur += 1 }
            pre.pointee = 0
            val.pointee.tag = (UInt64(truncatingIfNeeded: cur - hdr) << tagBit) | UInt64(typeRaw)
            val.str = UnsafePointer(hdr)
            return ScanResult(cur: cur, pre: cur, msg: .none)
        }
    }

    val.pointee.tag = UInt64(typeNum) | (sign ? UInt64(subtypeSInt) : 0)
    val.pointee.uni = sign ? ~sig &+ 1 : sig
    return ScanResult(cur: cur + i, pre: pre, msg: .none)
}

struct TriviaResult {
    var cur: BytePtr
    var skipped: Bool
}

@inline(never)
func skipTrivia(_ t: Tables, _ ptr: BytePtr, _ eof: BytePtr, _ flg: UInt32) -> TriviaResult {
    let hdr = ptr
    var cur = ptr

    while cur < eof {
        let loopBegin = cur

        while charIsSpace(t, cur.pointee) { cur += 1 }

        if flg & rfAllowExtWhitespace != 0 {
            while charIsSpaceExt(t, cur.pointee) {
                let len = extSpaceLen(cur)
                cur += len
                if len == 0 { break }
            }
        }

        if flg & rfAllowComments != 0 && cur[0] == 0x2F {
            if cur[1] == 0x2F {
                cur += 2
                if flg & rfAllowExtWhitespace != 0 {
                    while cur < eof {
                        if charIsEOLExt(t, cur.pointee) {
                            let len = extEOLLen(cur)
                            cur += len
                            if len != 0 { break }
                        }
                        cur += 1
                    }
                } else {
                    while cur < eof && !charIsEOL(t, cur.pointee) { cur += 1 }
                }
            } else if cur[1] == 0x2A {
                cur += 2
                while load16(cur) != pat16(0x2A, 0x2F) && cur < eof { cur += 1 }
                if cur == eof {
                    return TriviaResult(cur: eof, skipped: false)
                }
                cur += 2
            }
        }
        if cur == loopBegin { break }
    }
    return TriviaResult(cur: cur, skipped: cur > hdr)
}

private func isTruncatedUTF8(_ cur: BytePtr, _ eof: BytePtr) -> Bool {
    let len = eof - cur
    if cur >= eof || len >= 4 { return false }
    let c0 = cur[0]
    let c1 = cur[1]
    let c2 = cur[2]
    if c0 < 0x80 { return false }
    if len == 1 {
        if (c0 & 0xE0) == 0xC0 && (c0 & 0x1E) != 0x00 { return true }
        if (c0 & 0xF0) == 0xE0 { return true }
        if (c0 & 0xF8) == 0xF0 && (c0 & 0x07) <= 0x04 { return true }
    } else if len == 2 {
        if (c0 & 0xF0) == 0xE0 && (c1 & 0xC0) == 0x80 {
            let t = ((c0 & 0x0F) << 1) | ((c1 & 0x20) >> 5)
            return 0x01 <= t && t != 0x1B
        }
        if (c0 & 0xF8) == 0xF0 && (c1 & 0xC0) == 0x80 {
            let t = ((c0 & 0x07) << 2) | ((c1 & 0x30) >> 4)
            return 0x01 <= t && t <= 0x10
        }
    } else if len == 3 {
        if (c0 & 0xF8) == 0xF0 && (c1 & 0xC0) == 0x80 && (c2 & 0xC0) == 0x80 {
            let t = ((c0 & 0x07) << 2) | ((c1 & 0x30) >> 4)
            return 0x01 <= t && t <= 0x10
        }
    }
    return false
}

private func isTruncatedStr(_ start: BytePtr, _ eof: BytePtr, _ str: StaticString, _ caseSensitive: Bool) -> Bool {
    var cur = start
    let len = str.utf8CodeUnitCount
    if cur + len <= eof || eof <= cur { return false }
    var s = str.utf8Start
    if caseSensitive {
        return memcmp(cur, s, eof - cur) == 0
    }
    while cur < eof {
        if charToLower(cur.pointee) != s.pointee { return false }
        cur += 1
        s += 1
    }
    return true
}

@inline(never)
func isTruncatedEnd(_ t: Tables, _ hdr: BytePtr, _ pos: BytePtr, _ eof: BytePtr, _ code: UInt32, _ flg: UInt32) -> Bool {
    var cur = pos
    if cur >= eof { return true }
    if code == rcLiteral {
        if isTruncatedStr(cur, eof, "true", true) ||
            isTruncatedStr(cur, eof, "false", true) ||
            isTruncatedStr(cur, eof, "null", true) {
            return true
        }
    }
    if code == rcUnexpectedCharacter || code == rcInvalidNumber || code == rcLiteral {
        if flg & rfAllowInfAndNan != 0 {
            if cur.pointee == 0x2D { cur += 1 }
            if isTruncatedStr(cur, eof, "infinity", false) ||
                isTruncatedStr(cur, eof, "nan", false) {
                return true
            }
        }
    }
    if code == rcUnexpectedContent {
        if flg & rfAllowInfAndNan != 0 {
            if hdr + 3 <= cur && isTruncatedStr(cur - 3, eof, "infinity", false) {
                return true
            }
        }
    }
    if code == rcInvalidString {
        let len = eof - cur

        if cur.pointee == 0x5C {
            if len == 1 { return true }
            if len <= 5 {
                cur += 1
                if cur.pointee != 0x75 { return false }
                cur += 1
                while cur < eof {
                    if !charIsHex(t, cur.pointee) { return false }
                    cur += 1
                }
                return true
            } else if len <= 11 {
                var hi: UInt16 = 0
                cur += 1
                if cur.pointee != 0x75 { return false }
                cur += 1
                if !hexLoad4(t, cur, &hi) { return false }
                if (hi & 0xF800) != 0xD800 { return false }
                cur += 4
                if cur >= eof { return true }
                if cur.pointee != 0x5C { return false }
                cur += 1
                if cur >= eof { return true }
                if cur.pointee != 0x75 { return false }
                cur += 1
                if cur >= eof { return true }
                if cur.pointee != 0x64 && cur.pointee != 0x44 { return false }
                cur += 1
                if cur >= eof { return true }
                if (cur.pointee < 0x63 || cur.pointee > 0x66) && (cur.pointee < 0x43 || cur.pointee > 0x46) {
                    return false
                }
                cur += 1
                if cur >= eof { return true }
                if !charIsHex(t, cur.pointee) { return false }
                return true
            }
            return false
        }

        if isTruncatedUTF8(cur, eof) {
            return true
        }
    }
    if flg & rfAllowComments != 0 {
        if code == rcInvalidComment {
            return true
        }
        if code == rcUnexpectedCharacter && cur.pointee == 0x2F && cur + 1 == eof {
            return true
        }
    }
    if code == rcUnexpectedCharacter && flg & rfAllowBOM != 0 {
        let len = eof - cur
        if cur == hdr && len < 3 {
            let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
            var match = true
            var i = 0
            while i < len {
                if hdr[i] != bom[i] { match = false }
                i += 1
            }
            if match { return true }
        }
    }
    return false
}
