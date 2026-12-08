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

let wcSuccess: UInt32 = 0
let wcInvalidParameter: UInt32 = 1
let wcMemoryAllocation: UInt32 = 2
let wcInvalidValueType: UInt32 = 3
let wcNanOrInf: UInt32 = 4
let wcFileOpen: UInt32 = 5
let wcFileWrite: UInt32 = 6
let wcInvalidString: UInt32 = 7
let wcDepth: UInt32 = 8

let writerEstimatedPrettyRatio = 32
let writerEstimatedMinifyRatio = 18

enum WriteMsg: UInt8 {
    case none
    case malloc
    case errType
    case nanInf
    case errUTF8
    case fopen
    case fwrite
    case fclose
    case depth
    case inputJSONNull
    case inputPathInvalid
    case inputFPInvalid
    case inputBufInvalid
    case fileWritingFailed

    var text: String {
        switch self {
        case .none: ""
        case .malloc: "failed to allocate memory"
        case .errType: "invalid JSON value type"
        case .nanInf: "nan or inf number is not allowed"
        case .errUTF8: "invalid utf-8 encoding in string"
        case .fopen: "failed to open file"
        case .fwrite: "failed to write file"
        case .fclose: "failed to close file"
        case .depth: "depth limit exceeded"
        case .inputJSONNull: "input JSON is NULL"
        case .inputPathInvalid: "input path is invalid"
        case .inputFPInvalid: "input fp is invalid"
        case .inputBufInvalid: "input buf or buf_len is invalid"
        case .fileWritingFailed: "file writing failed"
        }
    }
}

struct RawWriteError {
    var code: UInt32
    var msg: WriteMsg
}

private struct WriteBuffer {
    var hdr: BytePtr?
    var cur: BytePtr
    var end: BytePtr
    var ctx: UnsafeMutableRawPointer
}

@inline(never)
private func writeFail(
    _ hdr: BytePtr?,
    _ alc: JSONAllocator,
    _ datLen: UnsafeMutablePointer<Int>,
    _ err: UnsafeMutablePointer<RawWriteError>,
    _ code: UInt32,
    _ msg: WriteMsg
) -> BytePtr? {
    datLen.pointee = 0
    err.pointee = RawWriteError(code: code, msg: msg)
    if let hdr { alc.free(alc.context, hdr) }
    return nil
}

@inline(__always)
private func strLenOverflows(_ len: Int) -> Bool {
    MemoryLayout<Int>.size < 8 && UInt(bitPattern: len) >= (UInt.max &- 16) / 6
}

@inline(never)
private func writeGrow(
    _ alc: JSONAllocator,
    _ hdr: BytePtr,
    _ cur: BytePtr,
    _ end: BytePtr,
    _ ctx: UnsafeMutableRawPointer,
    _ extLen: Int,
    _ ctxSize: Int
) -> WriteBuffer {
    let ctxPos = ctx - UnsafeMutableRawPointer(hdr)
    let curPos = cur - hdr
    let ctxLen = UnsafeMutableRawPointer(end) - ctx
    var alcLen = end - hdr
    let half = Int(bitPattern: UInt(bitPattern: alcLen) / 2)
    var alcInc = UInt(bitPattern: half) < UInt(bitPattern: extLen) ? extLen : half
    alcInc = sizeAlignUp(alcInc, ctxSize)
    if MemoryLayout<Int>.size < 8,
       UInt(bitPattern: alcInc) < UInt(bitPattern: extLen) || UInt(bitPattern: alcLen) > UInt(bitPattern: alcLen &+ alcInc) {
        return WriteBuffer(hdr: nil, cur: cur, end: end, ctx: ctx)
    }
    alcLen &+= alcInc
    guard let tmp = alc.realloc(alc.context, hdr, alcLen &- alcInc, alcLen) else {
        return WriteBuffer(hdr: nil, cur: cur, end: end, ctx: ctx)
    }
    let base = tmp.assumingMemoryBound(to: UInt8.self)
    let ctxTmp = tmp + (alcLen &- ctxLen)
    memmove(ctxTmp, tmp + ctxPos, ctxLen)
    return WriteBuffer(hdr: base, cur: base + curPos, end: base + alcLen, ctx: ctxTmp)
}

@inline(__always)
func mutNext(_ val: ValPtr) -> ValPtr {
    UnsafeMutableRawPointer(val).load(fromByteOffset: 16, as: ValPtr.self)
}

@inline(__always)
func mutTail(_ val: ValPtr) -> ValPtr {
    ValPtr(bitPattern: UInt(truncatingIfNeeded: val.pointee.uni)).unsafelyUnwrapped
}

@inline(never)
private func writeRootSingle(
    _ t: Tables,
    _ val: ValPtr,
    _ flg: UInt32,
    _ alc: JSONAllocator,
    _ buf: BytePtr?,
    _ datLen: UnsafeMutablePointer<Int>,
    _ err: UnsafeMutablePointer<RawWriteError>
) -> BytePtr? {
    let encTable = encTableWithFlag(t, flg)
    let hexTable = hexTableWithFlag(t, flg)
    let cpy = encTable == t.encCpy
    let esc = flg & wfEscapeUnicode != 0
    let inv = flg & wfAllowInvalidUnicode != 0
    let newline = flg & wfNewlineAtEnd != 0
    let endLen = 2

    var hdr: BytePtr? = nil
    var cur: BytePtr

    @inline(__always)
    func allocate(_ len: Int) -> BytePtr? {
        if let buf {
            return UInt(bitPattern: datLen.pointee) >= UInt(bitPattern: len) ? buf : nil
        }
        return alc.malloc(alc.context, len)?.assumingMemoryBound(to: UInt8.self)
    }

    switch val.typeBits {
    case typeRaw:
        let strLen = val.len
        let strPtr = val.str.unsafelyUnwrapped
        if strLenOverflows(strLen) { return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc) }
        hdr = allocate(strLen &+ endLen)
        guard let hdr else { return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc) }
        cur = writeRaw(hdr, strPtr, strLen)
    case typeStr:
        let strLen = val.len
        let strPtr = val.str.unsafelyUnwrapped
        if strLenOverflows(strLen) { return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc) }
        hdr = allocate(strLen &* 6 &+ 2 &+ endLen)
        guard let hdr else { return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc) }
        if _fastPath(cpy) && val.subtypeBits != 0 {
            cur = writeStrNoEsc(hdr, strPtr, strLen)
        } else {
            guard let end = writeStr(hdr, esc, inv, strPtr, strLen, encTable, hexTable, t.escSingleChar, false) else {
                return writeFail(hdr, alc, datLen, err, wcInvalidString, .errUTF8)
            }
            cur = end
        }
    case typeNum:
        hdr = allocate(fpBufLen &+ endLen)
        guard let hdr else { return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc) }
        guard let end = writeNum(t, hdr, val, flg) else {
            return writeFail(hdr, alc, datLen, err, wcNanOrInf, .nanInf)
        }
        cur = end
    case typeBool:
        hdr = allocate(8)
        guard let hdr else { return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc) }
        cur = writeBool(hdr, val.subtypeBits != 0)
    case typeNull:
        hdr = allocate(8)
        guard let hdr else { return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc) }
        cur = writeNull(hdr)
    case typeArr:
        hdr = allocate(2 &+ endLen)
        guard let hdr else { return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc) }
        store16(hdr, pat16(0x5B, 0x5D))
        cur = hdr + 2
    case typeObj:
        hdr = allocate(2 &+ endLen)
        guard let hdr else { return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc) }
        store16(hdr, pat16(0x7B, 0x7D))
        cur = hdr + 2
    default:
        return writeFail(nil, alc, datLen, err, wcInvalidValueType, .errType)
    }

    if newline {
        cur.pointee = 0x0A
        cur += 1
    }
    cur.pointee = 0
    datLen.pointee = cur - hdr.unsafelyUnwrapped
    err.pointee = RawWriteError(code: wcSuccess, msg: .none)
    return hdr
}

@inline(__always)
private func writeNumbers(pretty: Bool, mutable: Bool, formatted: Bool = false, deep: Bool = false, _ t: Tables, _ start: BytePtr, _ ctx: UnsafeMutableRawPointer, _ first: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    // The numbers an array starts with are written here, in a loop of its own, where yyjson
    // writes every number from its main loop. Without a floating-point format in the flags the
    // code that writes a floating-point number is inside the loop; with one (`formatted`) the
    // loop calls it as yyjson's main loop does. `first` is the first of `len` values, a number
    // that the caller has made room for. The loop ends after the last of them, before a value
    // that is not a number, or where the buffer has no room for another number, and returns the
    // last value written and how many of the `len` are left counting it. With `deep` the
    // indentation is sixteen bytes or more and is written by `writeIndentExact`. That is a
    // second copy of the loop and not a test inside one: with the test inside, numbers under
    // shallow indentation lost three points on Zen 4 wherever the code was placed.
    let tabs = flg & wfPrettyTabs != 0
    let spaces = tabs ? 1 : (flg & wfPrettyTwoSpaces != 0 ? 2 : 4)
    let extLen = fpBufLen &+ (pretty ? indent &* 4 : 0)
    var cur = start
    var val = first
    var left = len
    while true {
        if pretty { cur = deep ? writeIndentExact(cur, indent &* spaces) : writeIndent(cur, indent, spaces, tabs) }
        guard let next = writeNum(inline: !formatted, t, cur, val, flg) else { return (nil, val, left) }
        cur = next
        if pretty {
            store16(cur, pat16(0x2C, 0x0A))
            cur += 2
        } else {
            cur.pointee = 0x2C
            cur += 1
        }
        if left == 1 { break }
        let following = mutable ? mutNext(val) : val + 1
        if following.typeBits != typeNum { break }
        if UInt(bitPattern: extLen) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur)) { break }
        val = following
        left &-= 1
    }
    return (cur, val, left)
}

@inline(never)
private func writeNumbersMinify(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: false, mutable: false, t, cur, ctx, val, len, flg, 0)
}

@inline(never)
private func writeNumbersPretty(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: true, mutable: false, t, cur, ctx, val, len, flg, indent)
}

@inline(never)
private func mutWriteNumbersMinify(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: false, mutable: true, t, cur, ctx, val, len, flg, 0)
}

@inline(never)
private func mutWriteNumbersPretty(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: true, mutable: true, t, cur, ctx, val, len, flg, indent)
}

@inline(never)
private func writeFormattedNumbersMinify(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: false, mutable: false, formatted: true, t, cur, ctx, val, len, flg, 0)
}

@inline(never)
private func writeFormattedNumbersPretty(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: true, mutable: false, formatted: true, t, cur, ctx, val, len, flg, indent)
}

@inline(never)
private func mutWriteFormattedNumbersMinify(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: false, mutable: true, formatted: true, t, cur, ctx, val, len, flg, 0)
}

@inline(never)
private func mutWriteFormattedNumbersPretty(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: true, mutable: true, formatted: true, t, cur, ctx, val, len, flg, indent)
}

@inline(never)
private func writeDeepNumbersPretty(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: true, mutable: false, deep: true, t, cur, ctx, val, len, flg, indent)
}

@inline(never)
private func mutWriteDeepNumbersPretty(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    writeNumbers(pretty: true, mutable: true, deep: true, t, cur, ctx, val, len, flg, indent)
}

@inline(__always)
private func indentIsDeep(_ flg: UInt32, _ indent: Int) -> Bool {
    flg & wfPrettyTabs == 0 && indent &* (flg & wfPrettyTwoSpaces != 0 ? 2 : 4) >= 16
}

@inline(never)
private func writeLeadingNumbersMinify(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    if _slowPath(flg >> (32 - writeFPFlagBits) != 0) { return writeFormattedNumbersMinify(t, cur, ctx, val, len, flg) }
    return writeNumbersMinify(t, cur, ctx, val, len, flg)
}

@inline(never)
private func writeLeadingNumbersPretty(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    if _slowPath(flg >> (32 - writeFPFlagBits) != 0) { return writeFormattedNumbersPretty(t, cur, ctx, val, len, flg, indent) }
    if indentIsDeep(flg, indent) { return writeDeepNumbersPretty(t, cur, ctx, val, len, flg, indent) }
    return writeNumbersPretty(t, cur, ctx, val, len, flg, indent)
}

@inline(never)
private func mutWriteLeadingNumbersMinify(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    if _slowPath(flg >> (32 - writeFPFlagBits) != 0) { return mutWriteFormattedNumbersMinify(t, cur, ctx, val, len, flg) }
    return mutWriteNumbersMinify(t, cur, ctx, val, len, flg)
}

@inline(never)
private func mutWriteLeadingNumbersPretty(_ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    if _slowPath(flg >> (32 - writeFPFlagBits) != 0) { return mutWriteFormattedNumbersPretty(t, cur, ctx, val, len, flg, indent) }
    if indentIsDeep(flg, indent) { return mutWriteDeepNumbersPretty(t, cur, ctx, val, len, flg, indent) }
    return mutWriteNumbersPretty(t, cur, ctx, val, len, flg, indent)
}

@inline(__always)
private func writeLeadingNumbers(pretty: Bool, mutable: Bool, _ t: Tables, _ cur: BytePtr, _ ctx: UnsafeMutableRawPointer, _ val: ValPtr, _ len: Int, _ flg: UInt32, _ indent: Int) -> (cur: BytePtr?, val: ValPtr, left: Int) {
    // Each of the four is a function of two jumps that picks the loop with or without a
    // floating-point format in the flags. With that test here the main loop was compiled
    // differently on AArch64, and at the top of the loops themselves it changed which of their
    // values are kept in registers; this way both stay as they are without it.
    pretty
        ? (mutable ? mutWriteLeadingNumbersPretty(t, cur, ctx, val, len, flg, indent) : writeLeadingNumbersPretty(t, cur, ctx, val, len, flg, indent))
        : (mutable ? mutWriteLeadingNumbersMinify(t, cur, ctx, val, len, flg) : writeLeadingNumbersMinify(t, cur, ctx, val, len, flg))
}

@inline(__always)
private func writeRootContainer(
    pretty: Bool,
    mutable: Bool,
    escapes: Bool,
    longStrings: Bool,
    _ t: Tables,
    _ root: ValPtr,
    _ estimatedValNum: Int,
    _ flg: UInt32,
    _ alc: JSONAllocator,
    _ buf: BytePtr?,
    _ datLen: UnsafeMutablePointer<Int>,
    _ err: UnsafeMutablePointer<RawWriteError>
) -> BytePtr? {
    let wordSize = MemoryLayout<UInt>.size
    let ctxSize = mutable ? 2 &* wordSize : wordSize
    let encTable = encTableWithFlag(t, flg)
    let hexTable = hexTableWithFlag(t, flg)
    let single = t.escSingleChar
    let cpy = !escapes
    let esc = flg & wfEscapeUnicode != 0
    let inv = flg & wfAllowInvalidUnicode != 0
    let tabs = flg & wfPrettyTabs != 0
    let spaces = tabs ? 1 : (flg & wfPrettyTwoSpaces != 0 ? 2 : 4)
    let newline = flg & wfNewlineAtEnd != 0
    let trailing = flg & wfTrailingCommas != 0

    var hdr: BytePtr
    var cur: BytePtr
    var end: BytePtr
    var ctx: UnsafeMutableRawPointer

    if let buf {
        hdr = buf
        var alcLen = datLen.pointee
        if alcLen <= ctxSize { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
        end = BytePtr(bitPattern: UInt(bitPattern: sizeAlignDown(Int(bitPattern: hdr + alcLen), ctxSize))).unsafelyUnwrapped
        alcLen = end - hdr
        if alcLen <= ctxSize { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
    } else {
        var alcLen = mutable ? estimatedValNum : Int(truncatingIfNeeded: root.pointee.uni / UInt64(valSize))
        alcLen = alcLen &* (pretty ? writerEstimatedPrettyRatio : writerEstimatedMinifyRatio) &+ 64
        alcLen = sizeAlignUp(alcLen, ctxSize)
        guard let mem = alc.malloc(alc.context, alcLen) else {
            return writeFail(nil, alc, datLen, err, wcMemoryAllocation, .malloc)
        }
        hdr = mem.assumingMemoryBound(to: UInt8.self)
        end = hdr + alcLen
    }
    cur = hdr
    ctx = UnsafeMutableRawPointer(end)

    var val = root
    var valType = val.typeBits
    var ctnObj = valType == typeObj
    var ctnLen = val.len &<< (ctnObj ? 1 : 0)
    var ctn = val
    var level = 1
    cur.pointee = 0x5B | (ctnObj ? 0x20 : 0)
    cur += 1
    if pretty {
        cur.pointee = 0x0A
        cur += 1
    }
    if mutable {
        val = mutTail(val)
        val = ctnObj ? mutNext(mutNext(val)) : mutNext(val)
    } else {
        val += 1
    }
    // An array of at least this many values that starts with a number has its leading numbers
    // written by `writeNumbers`. The two lengths differ only to keep this from being a
    // constant: with a constant the loop below is laid out differently, and the mutable
    // minifying writer takes half again as many jumps on a document of strings. The root's
    // last value is kept back here so that the loop below has a value to start with; inside the
    // loop the same call leaves through the end of the loop's body like any other value.
    let numberRunThreshold = flg >> (32 - writeFPFlagBits) == 0 ? 4 : 5
    if !ctnObj && ctnLen >= numberRunThreshold && val.typeBits == typeNum {
        let runExt = fpBufLen &+ (pretty ? level &* 4 : 0)
        if _slowPath(UInt(bitPattern: runExt) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
            let grown = writeGrow(alc, hdr, cur, end, ctx, runExt, ctxSize)
            guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
            hdr = newHdr
            cur = grown.cur
            end = grown.end
            ctx = grown.ctx
        }
        let run = writeLeadingNumbers(pretty: pretty, mutable: mutable, t, cur, ctx, val, ctnLen &- 1, flg, level)
        guard let next = run.cur else {
            return writeFail(hdr, alc, datLen, err, wcNanOrInf, .nanInf)
        }
        cur = next
        val = mutable ? mutNext(run.val) : run.val + 1
        ctnLen = run.left
    }

    values: while true {
        valType = val.typeBits
        let noIndent = Int(truncatingIfNeeded: bit(ctnObj)) & ctnLen & 1
        let indent = pretty ? level & (noIndent &- 1) : 0
        let indentLen = pretty ? indent &* 4 : 0

        scalar: do {
            if valType == typeStr {
                let isKey = ctnObj && (ctnLen & 1) == 0
                let strLen = val.len
                let strPtr = val.str.unsafelyUnwrapped
                if strLenOverflows(strLen) { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                if MemoryLayout<Int>.size < 8, pretty, noIndent == 0,
                   UInt(bitPattern: level) > (UInt.max &- 16 &- UInt(bitPattern: strLen) &* 6) / 4 {
                    return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc)
                }
                let extLen = strLen &* 6 &+ 16 &+ indentLen
                if _slowPath(UInt(bitPattern: extLen) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                    let grown = writeGrow(alc, hdr, cur, end, ctx, extLen, ctxSize)
                    guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                    hdr = newHdr
                    cur = grown.cur
                    end = grown.end
                    ctx = grown.ctx
                }
                if pretty { cur = writeIndent(cur, indent, spaces, tabs) }
                if _fastPath(cpy) && val.subtypeBits != 0 {
                    cur = writeStrNoEsc(cur, strPtr, strLen)
                } else {
                    guard let next = writeStr(cur, esc, inv, strPtr, strLen, encTable, hexTable, single, longStrings) else {
                        return writeFail(hdr, alc, datLen, err, wcInvalidString, .errUTF8)
                    }
                    cur = next
                }
                if pretty {
                    store16(cur, isKey ? pat16(0x3A, 0x20) : pat16(0x2C, 0x0A))
                    cur += 2
                } else {
                    cur.pointee = isKey ? 0x3A : 0x2C
                    cur += 1
                }
                break scalar
            }
            if valType == typeNum {
                let extLen = fpBufLen &+ indentLen
                if _slowPath(UInt(bitPattern: extLen) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                    let grown = writeGrow(alc, hdr, cur, end, ctx, extLen, ctxSize)
                    guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                    hdr = newHdr
                    cur = grown.cur
                    end = grown.end
                    ctx = grown.ctx
                }
                if pretty {
                    // Sixteen bytes of indentation or more are written sixteen at a time and
                    // exactly as wide as they are, where yyjson stores four bytes for every
                    // level. Bytes stored past the indentation, where the number is written
                    // next, cost more than the wider stores save. The level is tested first
                    // and the rest is kept out of line so that shallow indentation runs the
                    // loop it ran before.
                    if _slowPath(indent >= 4) && !tabs && indent &* spaces >= 16 {
                        cur = writeIndentExact(cur, indent &* spaces)
                    } else {
                        cur = writeIndent(cur, indent, spaces, tabs)
                    }
                }
                #if arch(x86_64) && (os(Linux) || canImport(Darwin))
                // On x86-64 Linux and macOS the escaping minifying writer hands the value
                // pointer to the float writer and takes it back from it, and on Linux the
                // mutable minifying writer does too. Around a plain call the compiler keeps
                // that pointer on the stack, every number waits for it to be loaded again, and
                // an array of two numbers, too short for `writeNumbers`, read 97 to 99% of
                // yyjson on Zen 5 and on an Intel Mac. It changes how this loop is laid out,
                // which cost the mutable writer 15% on documents of strings on an Intel Mac,
                // so that one does it on Linux only; in all four writers it measured worse on
                // AArch64 and on Windows.
                #if os(Linux)
                let carries = !pretty && (mutable || escapes)
                #else
                let carries = !pretty && !mutable && escapes
                #endif
                let written = carries ? writeNumCarrying(t, cur, &val, flg) : writeNum(t, cur, val, flg)
                guard let next = written else {
                    return writeFail(hdr, alc, datLen, err, wcNanOrInf, .nanInf)
                }
                #else
                guard let next = writeNum(t, cur, val, flg) else {
                    return writeFail(hdr, alc, datLen, err, wcNanOrInf, .nanInf)
                }
                #endif
                cur = next
                if pretty {
                    store16(cur, pat16(0x2C, 0x0A))
                    cur += 2
                } else {
                    cur.pointee = 0x2C
                    cur += 1
                }
                break scalar
            }
            if (valType & (typeArr & typeObj)) == (typeArr & typeObj) {
                let ctnLenTmp = val.len
                let ctnObjTmp = valType == typeObj
                let extLen = 2 &* ctxSize &+ indentLen
                if _slowPath(UInt(bitPattern: extLen) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                    let grown = writeGrow(alc, hdr, cur, end, ctx, extLen, ctxSize)
                    guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                    hdr = newHdr
                    cur = grown.cur
                    end = grown.end
                    ctx = grown.ctx
                }
                if _slowPath(ctnLenTmp == 0) {
                    if pretty { cur = writeIndent(cur, indent, spaces, tabs) }
                    cur[0] = 0x5B | (ctnObjTmp ? 0x20 : 0)
                    cur[1] = 0x5D | (ctnObjTmp ? 0x20 : 0)
                    cur[2] = 0x2C
                    if pretty {
                        cur[3] = 0x0A
                        cur += 4
                    } else {
                        cur += 3
                    }
                    break scalar
                } else {
                    ctx -= ctxSize
                    ctx.storeBytes(of: UInt(bitPattern: ctnLen) &<< 1 | (ctnObj ? 1 : 0), as: UInt.self)
                    if mutable { ctx.storeBytes(of: ctn, toByteOffset: wordSize, as: ValPtr.self) }
                    ctnLen = ctnLenTmp &<< (ctnObjTmp ? 1 : 0)
                    ctnObj = ctnObjTmp
                    if pretty {
                        cur = writeIndent(cur, indent, spaces, tabs)
                        level &+= 1
                    }
                    cur.pointee = 0x5B | (ctnObj ? 0x20 : 0)
                    cur += 1
                    if pretty {
                        cur.pointee = 0x0A
                        cur += 1
                    }
                    if mutable {
                        ctn = val
                        val = mutTail(ctn)
                        val = ctnObj ? mutNext(mutNext(val)) : mutNext(val)
                    } else {
                        val += 1
                    }
                    if _slowPath(!ctnObj && ctnLen >= numberRunThreshold) && val.typeBits == typeNum {
                        let runExt = fpBufLen &+ (pretty ? level &* 4 : 0)
                        if _slowPath(UInt(bitPattern: runExt) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                            let grown = writeGrow(alc, hdr, cur, end, ctx, runExt, ctxSize)
                            guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                            hdr = newHdr
                            cur = grown.cur
                            end = grown.end
                            ctx = grown.ctx
                        }
                        let run = writeLeadingNumbers(pretty: pretty, mutable: mutable, t, cur, ctx, val, ctnLen, flg, level)
                        guard let next = run.cur else {
                            return writeFail(hdr, alc, datLen, err, wcNanOrInf, .nanInf)
                        }
                        cur = next
                        val = run.val
                        ctnLen = run.left
                        break scalar
                    }
                    continue values
                }
            }
            if valType == typeBool {
                let extLen = 16 &+ indentLen
                if _slowPath(UInt(bitPattern: extLen) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                    let grown = writeGrow(alc, hdr, cur, end, ctx, extLen, ctxSize)
                    guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                    hdr = newHdr
                    cur = grown.cur
                    end = grown.end
                    ctx = grown.ctx
                }
                if pretty { cur = writeIndent(cur, indent, spaces, tabs) }
                cur = writeBool(cur, val.subtypeBits != 0)
                cur += pretty ? 2 : 1
                break scalar
            }
            if valType == typeNull {
                let extLen = 16 &+ indentLen
                if _slowPath(UInt(bitPattern: extLen) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                    let grown = writeGrow(alc, hdr, cur, end, ctx, extLen, ctxSize)
                    guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                    hdr = newHdr
                    cur = grown.cur
                    end = grown.end
                    ctx = grown.ctx
                }
                if pretty { cur = writeIndent(cur, indent, spaces, tabs) }
                cur = writeNull(cur)
                cur += pretty ? 2 : 1
                break scalar
            }
            if valType == typeRaw {
                let strLen = val.len
                let strPtr = val.str.unsafelyUnwrapped
                if strLenOverflows(strLen) { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                let extLen = strLen &+ (pretty ? 3 : 2) &+ indentLen
                if _slowPath(UInt(bitPattern: extLen) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                    let grown = writeGrow(alc, hdr, cur, end, ctx, extLen, ctxSize)
                    guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                    hdr = newHdr
                    cur = grown.cur
                    end = grown.end
                    ctx = grown.ctx
                }
                if pretty { cur = writeIndent(cur, indent, spaces, tabs) }
                cur = writeRaw(cur, strPtr, strLen)
                if pretty {
                    store16(cur, pat16(0x2C, 0x0A))
                    cur += 2
                } else {
                    cur.pointee = 0x2C
                    cur += 1
                }
                break scalar
            }
            return writeFail(hdr, alc, datLen, err, wcInvalidValueType, .errType)
        }

        if !mutable { val += 1 }
        ctnLen &-= 1
        if _fastPath(ctnLen != 0) {
            if mutable { val = mutNext(val) }
            continue values
        }

        while true {
            if pretty {
                if _fastPath(!trailing) {
                    cur -= 2
                    cur.pointee = 0x0A
                    cur += 1
                }
                let extLen = level &* 4
                if _slowPath(UInt(bitPattern: extLen) >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                    let grown = writeGrow(alc, hdr, cur, end, ctx, extLen, ctxSize)
                    guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                    hdr = newHdr
                    cur = grown.cur
                    end = grown.end
                    ctx = grown.ctx
                }
                level &-= 1
                cur = writeIndent(cur, level, spaces, tabs)
                cur.pointee = 0x5D | (ctnObj ? 0x20 : 0)
                cur += 1
            } else {
                if _fastPath(!trailing) { cur -= 1 }
                cur[0] = 0x5D | (ctnObj ? 0x20 : 0)
                cur[1] = 0x2C
                cur += 2
            }
            if _slowPath(UInt(bitPattern: ctx) >= UInt(bitPattern: end)) { break values }
            if mutable { val = mutNext(ctn) }
            let tag = ctx.load(as: UInt.self)
            if mutable { ctn = ctx.load(fromByteOffset: wordSize, as: ValPtr.self) }
            ctx += ctxSize
            ctnLen = Int(bitPattern: tag >> 1)
            ctnObj = tag & 1 != 0
            ctnLen &-= 1
            if pretty {
                store16(cur, pat16(0x2C, 0x0A))
                cur += 2
            }
            if _fastPath(ctnLen > 0) { continue values }
        }
    }

    if pretty {
        if newline {
            if _slowPath(2 >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                let grown = writeGrow(alc, hdr, cur, end, ctx, 2, ctxSize)
                guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                hdr = newHdr
                cur = grown.cur
            }
            cur.pointee = 0x0A
            cur += 1
        }
        cur.pointee = 0
    } else {
        if newline {
            if _slowPath(2 >= UInt(bitPattern: ctx - UnsafeMutableRawPointer(cur))) {
                let grown = writeGrow(alc, hdr, cur, end, ctx, 2, ctxSize)
                guard let newHdr = grown.hdr else { return writeFail(hdr, alc, datLen, err, wcMemoryAllocation, .malloc) }
                hdr = newHdr
                cur = grown.cur
            }
            (cur - 1).pointee = 0x0A
            cur += 1
        }
        cur -= 1
        cur.pointee = 0
    }
    datLen.pointee = cur - hdr
    err.pointee = RawWriteError(code: wcSuccess, msg: .none)
    return hdr
}

@inline(never)
private func writeRootMinify(_ t: Tables, _ root: ValPtr, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: false, mutable: false, escapes: false, longStrings: false, t, root, 0, flg, alc, buf, datLen, err)
}

@inline(never)
private func writeRootPretty(_ t: Tables, _ root: ValPtr, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: true, mutable: false, escapes: false, longStrings: false, t, root, 0, flg, alc, buf, datLen, err)
}

@inline(never)
private func mutWriteRootMinify(_ t: Tables, _ root: ValPtr, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: false, mutable: true, escapes: false, longStrings: false, t, root, estimatedValNum, flg, alc, buf, datLen, err)
}

@inline(never)
private func mutWriteRootPretty(_ t: Tables, _ root: ValPtr, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: true, mutable: true, escapes: false, longStrings: false, t, root, estimatedValNum, flg, alc, buf, datLen, err)
}

@inline(never)
private func writeRootMinifyEscaping(_ t: Tables, _ root: ValPtr, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: false, mutable: false, escapes: true, longStrings: false, t, root, 0, flg, alc, buf, datLen, err)
}

@inline(never)
private func writeRootPrettyEscaping(_ t: Tables, _ root: ValPtr, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: true, mutable: false, escapes: true, longStrings: false, t, root, 0, flg, alc, buf, datLen, err)
}

@inline(never)
private func mutWriteRootMinifyEscaping(_ t: Tables, _ root: ValPtr, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: false, mutable: true, escapes: true, longStrings: false, t, root, estimatedValNum, flg, alc, buf, datLen, err)
}

@inline(never)
private func mutWriteRootPrettyEscaping(_ t: Tables, _ root: ValPtr, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: true, mutable: true, escapes: true, longStrings: false, t, root, estimatedValNum, flg, alc, buf, datLen, err)
}

@inline(never)
private func writeRootMinifyLongStrings(_ t: Tables, _ root: ValPtr, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: false, mutable: false, escapes: false, longStrings: true, t, root, 0, flg, alc, buf, datLen, err)
}

@inline(never)
private func writeRootPrettyLongStrings(_ t: Tables, _ root: ValPtr, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: true, mutable: false, escapes: false, longStrings: true, t, root, 0, flg, alc, buf, datLen, err)
}

@inline(never)
private func mutWriteRootMinifyLongStrings(_ t: Tables, _ root: ValPtr, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: false, mutable: true, escapes: false, longStrings: true, t, root, estimatedValNum, flg, alc, buf, datLen, err)
}

@inline(never)
private func mutWriteRootPrettyLongStrings(_ t: Tables, _ root: ValPtr, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: true, mutable: true, escapes: false, longStrings: true, t, root, estimatedValNum, flg, alc, buf, datLen, err)
}

@inline(never)
private func writeRootMinifyEscapingLongStrings(_ t: Tables, _ root: ValPtr, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: false, mutable: false, escapes: true, longStrings: true, t, root, 0, flg, alc, buf, datLen, err)
}

@inline(never)
private func writeRootPrettyEscapingLongStrings(_ t: Tables, _ root: ValPtr, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: true, mutable: false, escapes: true, longStrings: true, t, root, 0, flg, alc, buf, datLen, err)
}

@inline(never)
private func mutWriteRootMinifyEscapingLongStrings(_ t: Tables, _ root: ValPtr, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: false, mutable: true, escapes: true, longStrings: true, t, root, estimatedValNum, flg, alc, buf, datLen, err)
}

@inline(never)
private func mutWriteRootPrettyEscapingLongStrings(_ t: Tables, _ root: ValPtr, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    writeRootContainer(pretty: true, mutable: true, escapes: true, longStrings: true, t, root, estimatedValNum, flg, alc, buf, datLen, err)
}

@inline(never)
private func writeValueLongStrings(_ t: Tables, _ root: ValPtr, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    if flg & (wfEscapeUnicode | wfEscapeSlashes) != 0 {
        if flg & (wfPretty | wfPrettyTwoSpaces | wfPrettyTabs) != 0 {
            return writeRootPrettyEscapingLongStrings(t, root, flg, alc, buf, datLen, err)
        } else {
            return writeRootMinifyEscapingLongStrings(t, root, flg, alc, buf, datLen, err)
        }
    }
    if flg & (wfPretty | wfPrettyTwoSpaces | wfPrettyTabs) != 0 {
        return writeRootPrettyLongStrings(t, root, flg, alc, buf, datLen, err)
    } else {
        return writeRootMinifyLongStrings(t, root, flg, alc, buf, datLen, err)
    }
}

@inline(never)
private func mutWriteValueLongStrings(_ t: Tables, _ val: ValPtr, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ buf: BytePtr?, _ datLen: UnsafeMutablePointer<Int>, _ err: UnsafeMutablePointer<RawWriteError>) -> BytePtr? {
    if flg & (wfEscapeUnicode | wfEscapeSlashes) != 0 {
        if flg & (wfPretty | wfPrettyTwoSpaces | wfPrettyTabs) != 0 {
            return mutWriteRootPrettyEscapingLongStrings(t, val, estimatedValNum, flg, alc, buf, datLen, err)
        } else {
            return mutWriteRootMinifyEscapingLongStrings(t, val, estimatedValNum, flg, alc, buf, datLen, err)
        }
    }
    if flg & (wfPretty | wfPrettyTwoSpaces | wfPrettyTabs) != 0 {
        return mutWriteRootPrettyLongStrings(t, val, estimatedValNum, flg, alc, buf, datLen, err)
    } else {
        return mutWriteRootMinifyLongStrings(t, val, estimatedValNum, flg, alc, buf, datLen, err)
    }
}

func writeValue(
    _ root: ValPtr?,
    _ flg: UInt32,
    _ alc: JSONAllocator,
    _ buf: BytePtr?,
    _ datLen: UnsafeMutablePointer<Int>,
    _ err: UnsafeMutablePointer<RawWriteError>
) -> BytePtr? {
    guard let root else {
        datLen.pointee = 0
        err.pointee = RawWriteError(code: wcInvalidParameter, msg: .inputJSONNull)
        return nil
    }
    let t = tables
    if !root.isContainer || root.len == 0 {
        return writeRootSingle(t, root, flg, alc, buf, datLen, err)
    }
    // A document of more than 1,024 values whose first 128 hold at least sixteen strings of
    // 48 bytes or more on average goes to a second set of writers, the same code except
    // that a string's plain bytes after the first sixteen are copied eight at once. That
    // loop is not in the first set: with a call to it there, or a branch to a writer that
    // has it, the compiler keeps less of a writer's state in registers and documents of
    // short strings are written more slowly.
    var longStrings = valuesStartWithLongStrings(root)
    #if DifferentialTesting
    longStrings = longStrings || spiWritesWithLongStringWriters
    #endif
    if _slowPath(longStrings) {
        return writeValueLongStrings(t, root, flg, alc, buf, datLen, err)
    }
    if flg & (wfEscapeUnicode | wfEscapeSlashes) != 0 {
        if flg & (wfPretty | wfPrettyTwoSpaces | wfPrettyTabs) != 0 {
            return writeRootPrettyEscaping(t, root, flg, alc, buf, datLen, err)
        } else {
            return writeRootMinifyEscaping(t, root, flg, alc, buf, datLen, err)
        }
    }
    if flg & (wfPretty | wfPrettyTwoSpaces | wfPrettyTabs) != 0 {
        return writeRootPretty(t, root, flg, alc, buf, datLen, err)
    } else {
        return writeRootMinify(t, root, flg, alc, buf, datLen, err)
    }
}

func mutWriteValue(
    _ root: MutValPtr?,
    _ estimatedValNum: Int,
    _ flg: UInt32,
    _ alc: JSONAllocator,
    _ buf: BytePtr?,
    _ datLen: UnsafeMutablePointer<Int>,
    _ err: UnsafeMutablePointer<RawWriteError>
) -> BytePtr? {
    guard let root else {
        datLen.pointee = 0
        err.pointee = RawWriteError(code: wcInvalidParameter, msg: .inputJSONNull)
        return nil
    }
    let t = tables
    let val = root.asVal
    if !val.isContainer || val.len == 0 {
        return writeRootSingle(t, val, flg, alc, buf, datLen, err)
    }
    var longStrings = mutValuesStartWithLongStrings(val, estimatedValNum)
    #if DifferentialTesting
    longStrings = longStrings || spiWritesWithLongStringWriters
    #endif
    if _slowPath(longStrings) {
        return mutWriteValueLongStrings(t, val, estimatedValNum, flg, alc, buf, datLen, err)
    }
    if flg & (wfEscapeUnicode | wfEscapeSlashes) != 0 {
        if flg & (wfPretty | wfPrettyTwoSpaces | wfPrettyTabs) != 0 {
            return mutWriteRootPrettyEscaping(t, val, estimatedValNum, flg, alc, buf, datLen, err)
        } else {
            return mutWriteRootMinifyEscaping(t, val, estimatedValNum, flg, alc, buf, datLen, err)
        }
    }
    if flg & (wfPretty | wfPrettyTwoSpaces | wfPrettyTabs) != 0 {
        return mutWriteRootPretty(t, val, estimatedValNum, flg, alc, buf, datLen, err)
    } else {
        return mutWriteRootMinify(t, val, estimatedValNum, flg, alc, buf, datLen, err)
    }
}

func mutDocEstimatedValNum(_ doc: MutDocPtr) -> Int {
    var sum = 0
    let head = doc.pointee.valPool.chunks
    var chunk = head
    while let c = chunk {
        sum &+= c.pointee.chunkSize / mutValSize &- 1
        if c == head {
            sum &-= doc.pointee.valPool.end.unsafelyUnwrapped - doc.pointee.valPool.cur.unsafelyUnwrapped
        }
        chunk = c.pointee.next
    }
    return sum
}

func writeBuf(_ buf: BytePtr?, _ bufLen: Int, _ val: ValPtr?, _ flg: UInt32, _ err: UnsafeMutablePointer<RawWriteError>) -> Int {
    guard let buf, bufLen != 0 else {
        err.pointee = RawWriteError(code: wcInvalidParameter, msg: .inputBufInvalid)
        return 0
    }
    var len = bufLen
    _ = writeValue(val, flg, .null, buf, &len, err)
    return len
}

func mutWriteBuf(_ buf: BytePtr?, _ bufLen: Int, _ val: MutValPtr?, _ flg: UInt32, _ err: UnsafeMutablePointer<RawWriteError>) -> Int {
    guard let buf, bufLen != 0 else {
        err.pointee = RawWriteError(code: wcInvalidParameter, msg: .inputBufInvalid)
        return 0
    }
    var len = bufLen
    _ = mutWriteValue(val, 0, flg, .null, buf, &len, err)
    return len
}

private func writeDatToFP(_ fp: JSONFileStream, _ dat: BytePtr, _ len: Int, _ err: UnsafeMutablePointer<RawWriteError>) -> Bool {
    if fwrite(dat, 1, len, fp) != len {
        err.pointee = RawWriteError(code: wcFileWrite, msg: .fileWritingFailed)
        return false
    }
    return true
}

private func writeDatToFile(_ path: UnsafePointer<CChar>, _ dat: BytePtr, _ len: Int, _ err: UnsafeMutablePointer<RawWriteError>) -> Bool {
    guard let file = fopen(path, "wb") else {
        err.pointee = RawWriteError(code: wcFileOpen, msg: .fopen)
        return false
    }
    if fwrite(dat, 1, len, file) != len {
        err.pointee = RawWriteError(code: wcFileWrite, msg: .fwrite)
        fclose(file)
        return false
    }
    if fclose(file) != 0 {
        err.pointee = RawWriteError(code: wcFileWrite, msg: .fclose)
        return false
    }
    return true
}

func writeFile(_ path: UnsafePointer<CChar>?, _ val: ValPtr?, _ flg: UInt32, _ alc: JSONAllocator, _ err: UnsafeMutablePointer<RawWriteError>) -> Bool {
    guard let path, path.pointee != 0 else {
        err.pointee = RawWriteError(code: wcInvalidParameter, msg: .inputPathInvalid)
        return false
    }
    var len = 0
    guard let dat = writeValue(val, flg, alc, nil, &len, err) else { return false }
    let ok = writeDatToFile(path, dat, len, err)
    alc.free(alc.context, dat)
    return ok
}

func writeFP(_ fp: JSONFileStream?, _ val: ValPtr?, _ flg: UInt32, _ alc: JSONAllocator, _ err: UnsafeMutablePointer<RawWriteError>) -> Bool {
    guard let fp else {
        err.pointee = RawWriteError(code: wcInvalidParameter, msg: .inputFPInvalid)
        return false
    }
    var len = 0
    guard let dat = writeValue(val, flg, alc, nil, &len, err) else { return false }
    let ok = writeDatToFP(fp, dat, len, err)
    alc.free(alc.context, dat)
    return ok
}

func mutWriteFile(_ path: UnsafePointer<CChar>?, _ val: MutValPtr?, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ err: UnsafeMutablePointer<RawWriteError>) -> Bool {
    guard let path, path.pointee != 0 else {
        err.pointee = RawWriteError(code: wcInvalidParameter, msg: .inputPathInvalid)
        return false
    }
    var len = 0
    guard let dat = mutWriteValue(val, estimatedValNum, flg, alc, nil, &len, err) else { return false }
    let ok = writeDatToFile(path, dat, len, err)
    alc.free(alc.context, dat)
    return ok
}

func mutWriteFP(_ fp: JSONFileStream?, _ val: MutValPtr?, _ estimatedValNum: Int, _ flg: UInt32, _ alc: JSONAllocator, _ err: UnsafeMutablePointer<RawWriteError>) -> Bool {
    guard let fp else {
        err.pointee = RawWriteError(code: wcInvalidParameter, msg: .inputFPInvalid)
        return false
    }
    var len = 0
    guard let dat = mutWriteValue(val, estimatedValNum, flg, alc, nil, &len, err) else { return false }
    let ok = writeDatToFP(fp, dat, len, err)
    alc.free(alc.context, dat)
    return ok
}
