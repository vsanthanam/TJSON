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

private enum ReadState {
    case arrBegin
    case arrValBegin
    case arrValEnd
    case arrEnd
    case objBegin
    case objKeyBegin
    case objKeyEnd
    case objValBegin
    case objValEnd
    case objEnd
    case docEnd
}

@inline(never)
private func readFail(
    _ hdr: BytePtr,
    _ pos: BytePtr,
    _ eof: BytePtr,
    _ code: UInt32,
    _ msg: Msg,
    _ flg: UInt32,
    _ valHdr: ValPtr?,
    _ alc: JSONAllocator,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    if isTruncatedEnd(tables, hdr, pos, eof, code, flg) {
        err.pointee.pos = eof - hdr
        err.pointee.code = rcUnexpectedEnd
        err.pointee.msg = .notEnd
    } else {
        err.pointee.pos = pos - hdr
        err.pointee.code = code
        err.pointee.msg = msg
    }
    if let valHdr { alc.free(alc.context, valHdr) }
    return nil
}

@inline(never)
private func growValues(_ alc: JSONAllocator, _ valHdr: ValPtr, _ alcOld: Int, _ alcLen: Int) -> ValPtr? {
    if MemoryLayout<Int>.size < 8 && alcLen >= Int(bitPattern: UInt.max / UInt(valSize)) { return nil }
    return alc.realloc(alc.context, valHdr, alcOld &* valSize, alcLen &* valSize)?
        .assumingMemoryBound(to: RawValue.self)
}

@inline(__always)
private func valIncr(
    _ val: inout ValPtr,
    _ ctn: inout ValPtr,
    _ valHdr: inout ValPtr,
    _ valEnd: inout ValPtr,
    _ alcLen: inout Int,
    _ alc: JSONAllocator
) -> Bool {
    val += 1
    if _slowPath(val >= valEnd) {
        let alcOld = alcLen
        let valOfs = val - valHdr
        let ctnOfs = ctn - valHdr
        alcLen &+= alcLen / 2
        guard let tmp = growValues(alc, valHdr, alcOld, alcLen) else { return false }
        val = tmp + valOfs
        ctn = tmp + ctnOfs
        valHdr = tmp
        valEnd = tmp + (alcLen &- 2)
    }
    return true
}

@inline(__always)
private func skipSpacePairs(_ cur: inout BytePtr) {
    let pair = pat16(0x20, 0x20)
    while true {
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
        if _fastPath(load16(cur) == pair) { cur += 2 } else { break }
    }
}

@inline(__always)
private func byteOffset(_ a: ValPtr, _ b: ValPtr) -> UInt64 {
    UInt64(truncatingIfNeeded: UInt(bitPattern: a) &- UInt(bitPattern: b))
}

@inline(never)
func readRootSingle(
    _ t: Tables,
    _ hdr: BytePtr,
    _ start: BytePtr,
    _ eof: BytePtr,
    _ alc: JSONAllocator,
    _ flg: UInt32,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    var cur = start
    var msg = Msg.none
    var pre = eof
    let hdrLen = docHeaderLen
    let alcNum = hdrLen + 1

    guard let mem = alc.malloc(alc.context, alcNum &* valSize) else {
        return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, nil, alc, err)
    }
    let valHdr = mem.assumingMemoryBound(to: RawValue.self)
    let val = valHdr + hdrLen

    value: do {
        let c = cur.pointee
        if charIsNum(t, c) {
            if _fastPath(readNum(t, &cur, &pre, flg, val, &msg)) { break value }
            return readFail(hdr, cur, eof, rcInvalidNumber, msg, flg, valHdr, alc, err)
        }
        if c == 0x22 {
            if _fastPath(readStr(t, &cur, eof, flg, val, &msg, false)) { break value }
            return readFail(hdr, cur, eof, rcInvalidString, msg, flg, valHdr, alc, err)
        }
        if c == 0x74 {
            if _fastPath(readTrue(&cur, val)) { break value }
            return readFail(hdr, cur, eof, rcLiteral, .charT, flg, valHdr, alc, err)
        }
        if c == 0x66 {
            if _fastPath(readFalse(&cur, val)) { break value }
            return readFail(hdr, cur, eof, rcLiteral, .charF, flg, valHdr, alc, err)
        }
        if c == 0x6E {
            if _fastPath(readNull(&cur, val)) { break value }
            if flg & rfAllowInfAndNan != 0 {
                let r = readNan(t, cur, pre, flg, val)
                if r.ok {
                    cur = r.cur
                    pre = r.pre
                    break value
                }
            }
            return readFail(hdr, cur, eof, rcLiteral, .charN, flg, valHdr, alc, err)
        }
        if flg & rfAllowInfAndNan != 0 {
            let r = readInfOrNan(t, cur, pre, flg, val)
            if r.ok {
                cur = r.cur
                pre = r.pre
                break value
            }
        }
        if flg & rfAllowSingleQuotedStr != 0 && c == 0x27 {
            let r = readStrSQ(t, cur, eof, flg, val)
            cur = r.cur
            if _fastPath(r.ok) { break value }
            return readFail(hdr, cur, eof, rcInvalidString, r.msg, flg, valHdr, alc, err)
        }
        return readFail(hdr, cur, eof, rcUnexpectedCharacter, .char, flg, valHdr, alc, err)
    }

    if _slowPath(cur < eof) && flg & rfStopWhenDone == 0 {
        while charIsSpace(t, cur.pointee) { cur += 1 }
        if flg & rfAllowTrivia != 0 && charIsTrivia(t, cur.pointee) {
            let t = skipTrivia(t, cur, eof, flg)
            cur = t.cur
            if !t.skipped && cur == eof {
                return readFail(hdr, cur, eof, rcInvalidComment, .comment, flg, valHdr, alc, err)
            }
        }
        if _slowPath(cur < eof) {
            return readFail(hdr, cur, eof, rcUnexpectedContent, .garbage, flg, valHdr, alc, err)
        }
    }

    pre.pointee = 0
    let doc = UnsafeMutableRawPointer(valHdr).assumingMemoryBound(to: RawDocument.self)
    doc.pointee.root = valHdr + hdrLen
    doc.pointee.alc = alc
    doc.pointee.datRead = cur - hdr
    doc.pointee.valRead = 1
    doc.pointee.strPool = flg & rfInsitu != 0 ? nil : hdr
    return doc
}

@_transparent
private func readRoot(
    pretty: Bool,
    longStrings: Bool,
    _ t: Tables,
    _ hdr: BytePtr,
    _ start: BytePtr,
    _ eof: BytePtr,
    _ alc: JSONAllocator,
    _ flg: UInt32,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    // Transparent rather than always-inline, so that this body reaches each of the two readers
    // before any optimization, with `pretty` already a constant. As an always-inline function
    // it was optimized once with `pretty` unknown, and an edit to one reader's path changed
    // the code of the other.
    var cur = start
    var msg = Msg.none
    var pre = eof

    let datLen = flg & rfStopWhenDone != 0 ? 256 : eof - cur
    let hdrLen = docHeaderLen
    let alcMax = Int(bitPattern: UInt.max / UInt(valSize))
    var alcLen = hdrLen &+ (datLen / (pretty ? readerEstimatedPrettyRatio : readerEstimatedMinifyRatio)) &+ 4
    alcLen = alcLen < alcMax ? alcLen : alcMax

    guard let mem = alc.malloc(alc.context, alcLen &* valSize) else {
        return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, nil, alc, err)
    }
    var valHdr = mem.assumingMemoryBound(to: RawValue.self)
    var valEnd = valHdr + (alcLen &- 2)
    var val = valHdr + hdrLen
    var ctn = val
    var ctnLen = 0
    var st: ReadState

    if cur.pointee == 0x7B {
        ctn.pointee.tag = UInt64(typeObj)
        ctn.pointee.uni = 0
        st = .objKeyBegin
    } else {
        ctn.pointee.tag = UInt64(typeArr)
        ctn.pointee.uni = 0
        st = .arrValBegin
    }
    cur += 1
    if pretty {
        if cur.pointee == 0x0A { cur += 1 }
    }

    while true {
        switch st {
        case .arrBegin:
            ctn.pointee.tag = ((UInt64(truncatingIfNeeded: ctnLen) &+ 1) << tagBit) | (ctn.pointee.tag & UInt64(tagMask))
            if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
            }
            val.pointee.tag = UInt64(typeArr)
            val.pointee.uni = byteOffset(val, ctn)
            ctn = val
            ctnLen = 0
            if pretty {
                if cur.pointee == 0x0A { cur += 1 }
            }
            fallthrough

        case .arrValBegin:
            if pretty { skipSpacePairs(&cur) }
            let c = cur.pointee
            if c == 0x7B {
                cur += 1
                st = .objBegin
                continue
            }
            if c == 0x5B {
                cur += 1
                st = .arrBegin
                continue
            }
            if charIsNum(t, c) {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                if _fastPath(readNum(t, &cur, &pre, flg, val, &msg)) {
                    // The separator test of the next state, repeated where the value was read
                    // (here in the minified reader, and after a string value in an object in
                    // both). With it the step from one value to the next is one taken jump, as
                    // in yyjson's machine code; through the next state the compiler laid out two
                    // or three, and the reader fell behind C on processors where a taken jump
                    // costs a cycle. The same test after a number in the indented reader
                    // gained on arrays written one number to a line and lost more on arrays
                    // written on one line, where it added two taken jumps to every number.
                    if !pretty {
                        if cur.pointee == 0x2C {
                            cur += 1
                            st = .arrValBegin
                            continue
                        }
                    }
                    st = .arrValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcInvalidNumber, msg, flg, valHdr, alc, err)
            }
            if c == 0x22 {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                if _fastPath(readStr(t, &cur, eof, flg, val, &msg, longStrings)) {
                    st = .arrValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcInvalidString, msg, flg, valHdr, alc, err)
            }
            if c == 0x74 {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                if _fastPath(readTrue(&cur, val)) {
                    st = .arrValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcLiteral, .charT, flg, valHdr, alc, err)
            }
            if c == 0x66 {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                if _fastPath(readFalse(&cur, val)) {
                    st = .arrValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcLiteral, .charF, flg, valHdr, alc, err)
            }
            if c == 0x6E {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                if _fastPath(readNull(&cur, val)) {
                    st = .arrValEnd
                    continue
                }
                if _slowPath(flg & rfAllowInfAndNan != 0) {
                    let r = readNan(t, cur, pre, flg, val)
                    if r.ok {
                        cur = r.cur
                        pre = r.pre
                        st = .arrValEnd
                        continue
                    }
                }
                return readFail(hdr, cur, eof, rcLiteral, .charN, flg, valHdr, alc, err)
            }
            if c == 0x5D {
                cur += 1
                if _fastPath(ctnLen == 0) {
                    st = .arrEnd
                    continue
                }
                if _slowPath(flg & rfAllowTrailingCommas != 0) {
                    st = .arrEnd
                    continue
                }
                repeat { cur -= 1 } while cur.pointee != 0x2C
                return readFail(hdr, cur, eof, rcJSONStructure, .comma, flg, valHdr, alc, err)
            }
            if charIsSpace(t, c) {
                repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                st = .arrValBegin
                continue
            }
            if _slowPath(flg & rfAllowInfAndNan != 0) && (c == 0x69 || c == 0x49 || c == 0x4E) {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                let r = readInfOrNan(t, cur, pre, flg, val)
                if r.ok {
                    cur = r.cur
                    pre = r.pre
                    st = .arrValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcUnexpectedCharacter, .char, flg, valHdr, alc, err)
            }
            if _slowPath(flg & rfAllowSingleQuotedStr != 0) && c == 0x27 {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                let r = readStrSQ(t, cur, eof, flg, val)
                cur = r.cur
                if _fastPath(r.ok) {
                    st = .arrValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcInvalidString, r.msg, flg, valHdr, alc, err)
            }
            if _slowPath(flg & rfAllowTrivia != 0) && charIsTrivia(t, c) {
                let t = skipTrivia(t, cur, eof, flg)
                cur = t.cur
                if t.skipped {
                    st = .arrValBegin
                    continue
                }
                if cur == eof {
                    return readFail(hdr, cur, eof, rcInvalidComment, .comment, flg, valHdr, alc, err)
                }
            }
            return readFail(hdr, cur, eof, rcUnexpectedCharacter, .char, flg, valHdr, alc, err)

        case .arrValEnd:
            // Both separator tests are marked likely in the indented reader and
            // neither in the minified one. Without the marks the indented reader
            // takes one more jump for every number of an indented array, which
            // is two points on Zen 4. Marking the comma in the minified reader
            // as well moved rows of that reader six points in both directions.
            if pretty {
                if _fastPath(load16(cur) == pat16(0x2C, 0x0A)) {
                    cur += 2
                    st = .arrValBegin
                    continue
                }
            }
            let c = cur.pointee
            let single = pretty ? _fastPath(c == 0x2C) : c == 0x2C
            if single {
                cur += 1
                st = .arrValBegin
                continue
            }
            if c == 0x5D {
                cur += 1
                st = .arrEnd
                continue
            }
            if charIsSpace(t, c) {
                if pretty {
                    // yyjson steps over the line break and the indentation before a
                    // closing bracket one byte at a time. The indented reader takes
                    // the spaces in pairs here, as both do before a value.
                    cur += 1
                    skipSpacePairs(&cur)
                    while charIsSpace(t, cur.pointee) { cur += 1 }
                } else {
                    repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                }
                st = .arrValEnd
                continue
            }
            if _slowPath(flg & rfAllowTrivia != 0) && charIsTrivia(t, c) {
                let t = skipTrivia(t, cur, eof, flg)
                cur = t.cur
                if t.skipped {
                    st = .arrValEnd
                    continue
                }
                if cur == eof {
                    return readFail(hdr, cur, eof, rcInvalidComment, .comment, flg, valHdr, alc, err)
                }
            }
            return readFail(hdr, cur, eof, rcUnexpectedCharacter, .arrEnd, flg, valHdr, alc, err)

        case .arrEnd:
            let parent = UnsafeMutableRawPointer(ctn).advanced(by: 0 &- ctn.ofs).assumingMemoryBound(to: RawValue.self)
            ctn.pointee.uni = byteOffset(val, ctn) &+ UInt64(valSize)
            ctn.pointee.tag = (UInt64(truncatingIfNeeded: ctnLen) << tagBit) | UInt64(typeArr)
            if _slowPath(ctn == parent) {
                st = .docEnd
                continue
            }
            ctn = parent
            ctnLen = Int(truncatingIfNeeded: ctn.pointee.tag >> tagBit)
            if pretty {
                if cur.pointee == 0x0A { cur += 1 }
            }
            if UInt8(truncatingIfNeeded: ctn.pointee.tag) & typeMask == typeObj {
                st = .objValEnd
            } else {
                st = .arrValEnd
            }
            continue

        case .objBegin:
            ctn.pointee.tag = ((UInt64(truncatingIfNeeded: ctnLen) &+ 1) << tagBit) | (ctn.pointee.tag & UInt64(tagMask))
            if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
            }
            val.pointee.tag = UInt64(typeObj)
            val.pointee.uni = byteOffset(val, ctn)
            ctn = val
            ctnLen = 0
            if pretty {
                if cur.pointee == 0x0A { cur += 1 }
            }
            fallthrough

        case .objKeyBegin:
            if pretty { skipSpacePairs(&cur) }
            let c = cur.pointee
            if _fastPath(c == 0x22) {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                if _fastPath(readStr(t, &cur, eof, flg, val, &msg, longStrings)) {
                    st = .objKeyEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcInvalidString, msg, flg, valHdr, alc, err)
            }
            if c == 0x7D {
                cur += 1
                if _fastPath(ctnLen == 0) {
                    st = .objEnd
                    continue
                }
                if _slowPath(flg & rfAllowTrailingCommas != 0) {
                    st = .objEnd
                    continue
                }
                repeat { cur -= 1 } while cur.pointee != 0x2C
                return readFail(hdr, cur, eof, rcJSONStructure, .comma, flg, valHdr, alc, err)
            }
            if charIsSpace(t, c) {
                repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                st = .objKeyBegin
                continue
            }
            if _slowPath(flg & rfAllowSingleQuotedStr != 0) && c == 0x27 {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                let r = readStrSQ(t, cur, eof, flg, val)
                cur = r.cur
                if _fastPath(r.ok) {
                    st = .objKeyEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcInvalidString, r.msg, flg, valHdr, alc, err)
            }
            if _slowPath(flg & rfAllowTrivia != 0) && charIsTrivia(t, c) {
                let t = skipTrivia(t, cur, eof, flg)
                cur = t.cur
                if t.skipped {
                    st = .objKeyBegin
                    continue
                }
                if cur == eof {
                    return readFail(hdr, cur, eof, rcInvalidComment, .comment, flg, valHdr, alc, err)
                }
            }
            if _slowPath(flg & rfAllowUnquotedKey != 0) && charIsIDStart(t, c) {
                if !valIncr(&val, &ctn, &valHdr, &valEnd, &alcLen, alc) {
                    return readFail(hdr, cur, eof, rcMemoryAllocation, .malloc, flg, valHdr, alc, err)
                }
                ctnLen &+= 1
                let r = readStrID(t, cur, eof, flg, pre, val)
                cur = r.cur
                pre = r.pre
                if r.ok {
                    st = .objKeyEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcInvalidString, r.msg, flg, valHdr, alc, err)
            }
            return readFail(hdr, cur, eof, rcUnexpectedCharacter, .objKey, flg, valHdr, alc, err)

        case .objKeyEnd:
            if pretty {
                if _fastPath(load16(cur) == pat16(0x3A, 0x20)) {
                    cur += 2
                    st = .objValBegin
                    continue
                }
            }
            let c = cur.pointee
            if c == 0x3A {
                cur += 1
                st = .objValBegin
                continue
            }
            if charIsSpace(t, c) {
                repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                st = .objKeyEnd
                continue
            }
            if _slowPath(flg & rfAllowTrivia != 0) && charIsTrivia(t, c) {
                let t = skipTrivia(t, cur, eof, flg)
                cur = t.cur
                if t.skipped {
                    st = .objKeyEnd
                    continue
                }
                if cur == eof {
                    return readFail(hdr, cur, eof, rcInvalidComment, .comment, flg, valHdr, alc, err)
                }
            }
            return readFail(hdr, cur, eof, rcUnexpectedCharacter, .objSep, flg, valHdr, alc, err)

        case .objValBegin:
            let c = cur.pointee
            if c == 0x22 {
                val += 1
                ctnLen &+= 1
                if _fastPath(readStr(t, &cur, eof, flg, val, &msg, longStrings)) {
                    if pretty {
                        if load16(cur) == pat16(0x2C, 0x0A) {
                            cur += 2
                            st = .objKeyBegin
                            continue
                        }
                    } else {
                        if cur.pointee == 0x2C {
                            cur += 1
                            st = .objKeyBegin
                            continue
                        }
                    }
                    st = .objValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcInvalidString, msg, flg, valHdr, alc, err)
            }
            if charIsNum(t, c) {
                val += 1
                ctnLen &+= 1
                if _fastPath(readNum(t, &cur, &pre, flg, val, &msg)) {
                    st = .objValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcInvalidNumber, msg, flg, valHdr, alc, err)
            }
            if c == 0x7B {
                cur += 1
                st = .objBegin
                continue
            }
            if c == 0x5B {
                cur += 1
                st = .arrBegin
                continue
            }
            if c == 0x74 {
                val += 1
                ctnLen &+= 1
                if _fastPath(readTrue(&cur, val)) {
                    st = .objValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcLiteral, .charT, flg, valHdr, alc, err)
            }
            if c == 0x66 {
                val += 1
                ctnLen &+= 1
                if _fastPath(readFalse(&cur, val)) {
                    st = .objValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcLiteral, .charF, flg, valHdr, alc, err)
            }
            if c == 0x6E {
                val += 1
                ctnLen &+= 1
                if _fastPath(readNull(&cur, val)) {
                    st = .objValEnd
                    continue
                }
                if _slowPath(flg & rfAllowInfAndNan != 0) {
                    let r = readNan(t, cur, pre, flg, val)
                    if r.ok {
                        cur = r.cur
                        pre = r.pre
                        st = .objValEnd
                        continue
                    }
                }
                return readFail(hdr, cur, eof, rcLiteral, .charN, flg, valHdr, alc, err)
            }
            if charIsSpace(t, c) {
                repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                st = .objValBegin
                continue
            }
            if _slowPath(flg & rfAllowInfAndNan != 0) && (c == 0x69 || c == 0x49 || c == 0x4E) {
                val += 1
                ctnLen &+= 1
                let r = readInfOrNan(t, cur, pre, flg, val)
                if r.ok {
                    cur = r.cur
                    pre = r.pre
                    st = .objValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcUnexpectedCharacter, .char, flg, valHdr, alc, err)
            }
            if _slowPath(flg & rfAllowSingleQuotedStr != 0) && c == 0x27 {
                val += 1
                ctnLen &+= 1
                let r = readStrSQ(t, cur, eof, flg, val)
                cur = r.cur
                if _fastPath(r.ok) {
                    st = .objValEnd
                    continue
                }
                return readFail(hdr, cur, eof, rcInvalidString, r.msg, flg, valHdr, alc, err)
            }
            if _slowPath(flg & rfAllowTrivia != 0) && charIsTrivia(t, c) {
                let t = skipTrivia(t, cur, eof, flg)
                cur = t.cur
                if t.skipped {
                    st = .objValBegin
                    continue
                }
                if cur == eof {
                    return readFail(hdr, cur, eof, rcInvalidComment, .comment, flg, valHdr, alc, err)
                }
            }
            return readFail(hdr, cur, eof, rcUnexpectedCharacter, .char, flg, valHdr, alc, err)

        case .objValEnd:
            if pretty {
                if load16(cur) == pat16(0x2C, 0x0A) {
                    cur += 2
                    st = .objKeyBegin
                    continue
                }
            }
            let c = cur.pointee
            if _fastPath(c == 0x2C) {
                cur += 1
                st = .objKeyBegin
                continue
            }
            if _fastPath(c == 0x7D) {
                cur += 1
                st = .objEnd
                continue
            }
            if charIsSpace(t, c) {
                if pretty {
                    cur += 1
                    skipSpacePairs(&cur)
                    while charIsSpace(t, cur.pointee) { cur += 1 }
                } else {
                    repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                }
                st = .objValEnd
                continue
            }
            if _slowPath(flg & rfAllowTrivia != 0) && charIsTrivia(t, c) {
                let t = skipTrivia(t, cur, eof, flg)
                cur = t.cur
                if t.skipped {
                    st = .objValEnd
                    continue
                }
                if cur == eof {
                    return readFail(hdr, cur, eof, rcInvalidComment, .comment, flg, valHdr, alc, err)
                }
            }
            return readFail(hdr, cur, eof, rcUnexpectedCharacter, .objEnd, flg, valHdr, alc, err)

        case .objEnd:
            let parent = UnsafeMutableRawPointer(ctn).advanced(by: 0 &- ctn.ofs).assumingMemoryBound(to: RawValue.self)
            ctn.pointee.uni = byteOffset(val, ctn) &+ UInt64(valSize)
            ctn.pointee.tag = (UInt64(truncatingIfNeeded: ctnLen) << (tagBit - 1)) | UInt64(typeObj)
            if _slowPath(ctn == parent) {
                st = .docEnd
                continue
            }
            ctn = parent
            ctnLen = Int(truncatingIfNeeded: ctn.pointee.tag >> tagBit)
            if pretty {
                if cur.pointee == 0x0A { cur += 1 }
            }
            if UInt8(truncatingIfNeeded: ctn.pointee.tag) & typeMask == typeObj {
                st = .objValEnd
            } else {
                st = .arrValEnd
            }
            continue

        case .docEnd:
            if _slowPath(cur < eof) && flg & rfStopWhenDone == 0 {
                while charIsSpace(t, cur.pointee) { cur += 1 }
                if flg & rfAllowTrivia != 0 && charIsTrivia(t, cur.pointee) {
                    let t = skipTrivia(t, cur, eof, flg)
                    cur = t.cur
                    if !t.skipped && cur == eof {
                        return readFail(hdr, cur, eof, rcInvalidComment, .comment, flg, valHdr, alc, err)
                    }
                }
                if _slowPath(cur < eof) {
                    return readFail(hdr, cur, eof, rcUnexpectedContent, .garbage, flg, valHdr, alc, err)
                }
            }

            pre.pointee = 0
            let doc = UnsafeMutableRawPointer(valHdr).assumingMemoryBound(to: RawDocument.self)
            let root = valHdr + hdrLen
            doc.pointee.root = root
            doc.pointee.alc = alc
            doc.pointee.datRead = cur - hdr
            doc.pointee.valRead = (val - root) &+ 1
            doc.pointee.strPool = flg & rfInsitu != 0 ? nil : hdr
            return doc
        }
    }
}

@inline(never)
func readRootMinify(
    _ t: Tables,
    _ hdr: BytePtr,
    _ cur: BytePtr,
    _ eof: BytePtr,
    _ alc: JSONAllocator,
    _ flg: UInt32,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    readRoot(pretty: false, longStrings: false, t, hdr, cur, eof, alc, flg, err)
}

@inline(never)
func readRootPretty(
    _ t: Tables,
    _ hdr: BytePtr,
    _ cur: BytePtr,
    _ eof: BytePtr,
    _ alc: JSONAllocator,
    _ flg: UInt32,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    readRoot(pretty: true, longStrings: false, t, hdr, cur, eof, alc, flg, err)
}

@inline(never)
func readRootMinifyLongStrings(
    _ t: Tables,
    _ hdr: BytePtr,
    _ cur: BytePtr,
    _ eof: BytePtr,
    _ alc: JSONAllocator,
    _ flg: UInt32,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    readRoot(pretty: false, longStrings: true, t, hdr, cur, eof, alc, flg, err)
}

@inline(never)
func readRootPrettyLongStrings(
    _ t: Tables,
    _ hdr: BytePtr,
    _ cur: BytePtr,
    _ eof: BytePtr,
    _ alc: JSONAllocator,
    _ flg: UInt32,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    readRoot(pretty: true, longStrings: true, t, hdr, cur, eof, alc, flg, err)
}

@inline(never)
func startsWithLongStrings(_ start: BytePtr, _ end: BytePtr) -> Bool {
    var src = start
    var strings = 0
    var bytes = 0
    scan: while strings < 64 {
        while true {
            if end - src < 8 { break scan }
            let stops = wordQuotesAndBackslashes(load64(src))
            if stops == 0 {
                src += 8
                continue
            }
            src += firstStop(stops) + 1
            if src[-1] == 0x22 { break }
        }
        let open = src
        while end - src >= 8 {
            let stops = wordQuotesAndBackslashes(load64(src))
            if stops == 0 {
                src += 8
                continue
            }
            src += firstStop(stops)
            if src.pointee == 0x22 { break }
            src += 2
        }
        strings += 1
        bytes += src - open
        src += 1
    }
    return strings != 0 && bytes >= strings * 48
}

func readDocument(
    _ dat: UnsafeRawPointer?,
    _ len: Int,
    _ flg: UInt32,
    _ alc: JSONAllocator,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    guard let dat else {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .inputDataNull, pos: 0)
        return nil
    }
    if _slowPath(len == 0) {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .inputLengthZero, pos: 0)
        return nil
    }

    let t = tables
    let hdr: BytePtr
    if flg & rfInsitu != 0 {
        hdr = UnsafeMutableRawPointer(mutating: dat).assumingMemoryBound(to: UInt8.self)
    } else {
        if _slowPath(UInt(bitPattern: len) >= UInt.max - UInt(paddingSize)) {
            err.pointee = RawReadError(code: rcMemoryAllocation, msg: .malloc, pos: 0)
            return nil
        }
        guard let mem = alc.malloc(alc.context, len &+ paddingSize) else {
            err.pointee = RawReadError(code: rcMemoryAllocation, msg: .malloc, pos: 0)
            return nil
        }
        hdr = mem.assumingMemoryBound(to: UInt8.self)
        memcpy(hdr, dat, len)
    }
    let eof = hdr + len
    var cur = hdr
    store32(eof, 0)

    @inline(__always)
    func fail(_ pos: Int, _ code: UInt32, _ msg: Msg) -> DocPtr? {
        err.pointee = RawReadError(code: code, msg: msg, pos: pos)
        if flg & rfInsitu == 0 { alc.free(alc.context, hdr) }
        return nil
    }

    if _slowPath(flg & rfAllowBOM != 0) {
        if len >= 3 && isUTF8BOM(cur) { cur += 3 }
    }

    if _slowPath(!charIsCtn(cur.pointee)) {
        while charIsSpace(t, cur.pointee) { cur += 1 }
        if _slowPath(!charIsCtn(cur.pointee)) {
            if flg & rfAllowTrivia != 0 && charIsTrivia(t, cur.pointee) {
                let t = skipTrivia(t, cur, eof, flg)
                cur = t.cur
                if !t.skipped && cur == eof {
                    return fail(cur - hdr, rcInvalidComment, .comment)
                }
            }
        }
        if _slowPath(cur >= eof) {
            return fail(0, rcEmptyContent, .inputDataEmpty)
        }
    }

    let doc: DocPtr?
    if _fastPath(charIsCtn(cur.pointee)) {
        // yyjson picks one of its two readers by the two bytes after the first bracket.
        // Here a document of 256 KB or more whose first 4 KB hold strings of 48 bytes or
        // more on average goes to a second pair of readers, the same code except that a
        // string's plain bytes after the first sixteen are tested eight at once. That loop
        // is not in the first pair: with it there, the compiler keeps less of the reader's
        // state in registers and documents of short strings are read more slowly.
        var longStrings = eof - cur >= 1 << 18 && startsWithLongStrings(cur, cur + 4096)
        #if DifferentialTesting
        longStrings = longStrings || spiReadsWithLongStringReaders
        #endif
        if charIsSpace(t, cur[1]) && charIsSpace(t, cur[2]) {
            if _slowPath(longStrings) {
                doc = readRootPrettyLongStrings(t, hdr, cur, eof, alc, flg, err)
            } else {
                doc = readRootPretty(t, hdr, cur, eof, alc, flg, err)
            }
        } else {
            if _slowPath(longStrings) {
                doc = readRootMinifyLongStrings(t, hdr, cur, eof, alc, flg, err)
            } else {
                doc = readRootMinify(t, hdr, cur, eof, alc, flg, err)
            }
        }
    } else {
        doc = readRootSingle(t, hdr, cur, eof, alc, flg, err)
    }

    if _fastPath(doc != nil) {
        err.pointee = RawReadError()
    } else {
        if err.pointee.pos == 0 && err.pointee.code != rcMemoryAllocation {
            if isUTF8BOM(hdr) {
                err.pointee.msg = .errBOM
            } else if len >= 4 && isUTF32BOM(hdr) {
                err.pointee.msg = .errUTF32
            } else if len >= 2 && isUTF16BOM(hdr) {
                err.pointee.msg = .errUTF16
            }
        }
        if flg & rfInsitu == 0 { alc.free(alc.context, hdr) }
    }
    return doc
}

@inline(__always)
func freeDocument(_ doc: DocPtr) {
    let alc = doc.pointee.alc
    if let pool = doc.pointee.strPool { alc.free(alc.context, pool) }
    alc.free(alc.context, doc)
}
