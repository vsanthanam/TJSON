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

let incrLabelDocBegin: UInt32 = 0
let incrLabelArrValBegin: UInt32 = 1
let incrLabelArrValEnd: UInt32 = 2
let incrLabelObjKeyBegin: UInt32 = 3
let incrLabelObjKeyEnd: UInt32 = 4
let incrLabelObjValBegin: UInt32 = 5
let incrLabelObjValEnd: UInt32 = 6
let incrLabelDocEnd: UInt32 = 7

struct RawIncrState {
    var label: UInt32
    var flg: UInt32
    var alc: JSONAllocator
    var hdr: BytePtr?
    var cur: BytePtr
    var bufLen: Int
    var hdrLen: Int
    var alcLen: Int
    var ctnLen: Int
    var valHdr: ValPtr?
    var valEnd: ValPtr?
    var val: ValPtr?
    var ctn: ValPtr?
    var rawPtr: BytePtr
}

let incrStateSize = MemoryLayout<RawIncrState>.stride + 2 * MemoryLayout<BytePtr?>.stride + 2

private let incrStringsUnknown: UInt8 = 0
private let incrStringsShort: UInt8 = 1
private let incrStringsLong: UInt8 = 2

extension UnsafeMutablePointer where Pointee == RawIncrState {
    @inline(__always)
    var strCon: UnsafeMutablePointer<BytePtr?> {
        UnsafeMutableRawPointer(self + 1).assumingMemoryBound(to: BytePtr?.self)
    }

    @inline(__always)
    var rawEnd: BytePtr {
        UnsafeMutableRawPointer(self + 1).advanced(by: 2 * MemoryLayout<BytePtr?>.stride).assumingMemoryBound(to: UInt8.self)
    }

    @inline(__always)
    var strings: BytePtr {
        rawEnd + 1
    }
}

private enum IncrStep {
    case arrBegin
    case arrValBegin
    case arrValContinue
    case arrValMaybeEnd
    case arrValEnd
    case arrEnd
    case objBegin
    case objKeyBegin
    case objKeyOther
    case objKeyString
    case objKeyEnd
    case objValBegin
    case objValContinue
    case objValMaybeEnd
    case objValEnd
    case objEnd
    case docEnd
    case unexpectedEnd
    case failAlloc
    case fail
}

private struct IncrRootResult {
    var cur: BytePtr
    var pre: BytePtr
    var code: UInt32
    var msg: Msg
}

func incrNew(
    _ buf: UnsafeMutableRawPointer?,
    _ bufLen: Int,
    _ flg: UInt32,
    _ alc: JSONAllocator
) -> UnsafeMutablePointer<RawIncrState>? {
    var flg = flg
    flg &= ~rfJSON5
    flg &= ~rfAllowBOM
    flg &= ~rfAllowInvalidUnicode

    guard let buf else { return nil }
    if _slowPath(UInt(bitPattern: bufLen) >= UInt.max - UInt(paddingSize)) { return nil }
    guard let mem = alc.malloc(alc.context, incrStateSize) else { return nil }
    let state = mem.assumingMemoryBound(to: RawIncrState.self)

    let hdr: BytePtr
    if flg & rfInsitu != 0 {
        hdr = buf.assumingMemoryBound(to: UInt8.self)
    } else {
        guard let copy = alc.malloc(alc.context, bufLen &+ paddingSize) else {
            alc.free(alc.context, mem)
            return nil
        }
        hdr = copy.assumingMemoryBound(to: UInt8.self)
        memcpy(hdr, buf, bufLen)
    }
    store32(hdr + bufLen, 0)

    state.initialize(to: RawIncrState(
        label: incrLabelDocBegin,
        flg: flg,
        alc: alc,
        hdr: hdr,
        cur: hdr,
        bufLen: bufLen,
        hdrLen: 0,
        alcLen: 0,
        ctnLen: 0,
        valHdr: nil,
        valEnd: nil,
        val: nil,
        ctn: nil,
        rawPtr: state.rawEnd
    ))
    let con = state.strCon
    con[0] = nil
    con[1] = nil
    state.rawEnd.pointee = 0
    state.strings.pointee = incrStringsUnknown
    return state
}

func incrFree(_ state: UnsafeMutablePointer<RawIncrState>?) {
    guard let state else { return }
    let alc = state.pointee.alc
    if let valHdr = state.pointee.valHdr {
        alc.free(alc.context, valHdr)
    }
    if let hdr = state.pointee.hdr, state.pointee.flg & rfInsitu == 0 {
        alc.free(alc.context, hdr)
    }
    alc.free(alc.context, state)
}

@inline(__always)
private func incrSave(
    _ state: UnsafeMutablePointer<RawIncrState>,
    _ label: UInt32,
    _ cur: BytePtr,
    _ val: ValPtr,
    _ ctnLen: Int,
    _ rawPtr: BytePtr
) {
    state.pointee.label = label
    state.pointee.cur = cur
    state.pointee.val = val
    state.pointee.ctnLen = ctnLen
    state.pointee.rawPtr = rawPtr
}

@inline(__always)
private func incrStrPending(_ con: UnsafeMutablePointer<BytePtr?>) -> Bool {
    UnsafeMutableRawPointer(con).load(as: UInt.self) != 0
}

@inline(__always)
private func incrOffset(_ a: ValPtr, _ b: ValPtr) -> UInt64 {
    UInt64(truncatingIfNeeded: UInt(bitPattern: a) &- UInt(bitPattern: b))
}

private struct IncrStrResult {
    var cur: BytePtr
    var msg: Msg
    var ok: Bool
}

private struct IncrGrowResult {
    var val: ValPtr
    var ctn: ValPtr
    var ok: Bool
}

@inline(never)
private func incrGrowValues(_ state: UnsafeMutablePointer<RawIncrState>, _ val: ValPtr, _ ctn: ValPtr) -> IncrGrowResult {
    let valHdr = state.pointee.valHdr.unsafelyUnwrapped
    let alcOld = state.pointee.alcLen
    let alcLen = alcOld &+ alcOld / 2
    if MemoryLayout<Int>.size < 8 && alcLen >= Int(bitPattern: UInt.max / UInt(valSize)) {
        return IncrGrowResult(val: val, ctn: ctn, ok: false)
    }
    let alc = state.pointee.alc
    guard let tmp = alc.realloc(alc.context, valHdr, alcOld &* valSize, alcLen &* valSize)?
        .assumingMemoryBound(to: RawValue.self)
    else {
        return IncrGrowResult(val: val, ctn: ctn, ok: false)
    }
    if let saved = state.pointee.val {
        state.pointee.val = tmp + (saved - valHdr)
    }
    state.pointee.valHdr = tmp
    state.pointee.valEnd = tmp + (alcLen &- 2)
    state.pointee.alcLen = alcLen
    return IncrGrowResult(val: tmp + (val - valHdr), ctn: tmp + (ctn - valHdr), ok: true)
}

@inline(__always)
private func incrValIncr(_ state: UnsafeMutablePointer<RawIncrState>, _ val: inout ValPtr, _ ctn: inout ValPtr) -> Bool {
    val += 1
    if _slowPath(!(val < state.pointee.valEnd.unsafelyUnwrapped)) {
        let r = incrGrowValues(state, val, ctn)
        if !r.ok { return false }
        val = r.val
        ctn = r.ctn
    }
    return true
}

@inline(never)
private func incrMore(
    _ state: UnsafeMutablePointer<RawIncrState>,
    _ end: BytePtr,
    _ savedEnd: UInt8,
    _ ctn: ValPtr?,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    let len = end - state.pointee.hdr.unsafelyUnwrapped
    end.pointee = savedEnd
    state.pointee.ctn = ctn
    err.pointee.pos = len
    if _slowPath(UInt(bitPattern: len) >= UInt(bitPattern: state.pointee.bufLen)) {
        err.pointee.code = rcUnexpectedEnd
        err.pointee.msg = .notEnd
        return nil
    }
    err.pointee.code = rcMore
    err.pointee.msg = .incrNotFinished
    return nil
}

@inline(never)
private func incrFailAlloc(
    _ state: UnsafeMutablePointer<RawIncrState>,
    _ pos: BytePtr,
    _ end: BytePtr,
    _ savedEnd: UInt8,
    _ ctn: ValPtr?,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    state.pointee.ctn = ctn
    err.pointee.pos = pos - state.pointee.hdr.unsafelyUnwrapped
    err.pointee.code = rcMemoryAllocation
    err.pointee.msg = .malloc
    end.pointee = savedEnd
    return nil
}

@inline(never)
private func incrFail(
    _ state: UnsafeMutablePointer<RawIncrState>,
    _ pos: BytePtr,
    _ end: BytePtr,
    _ savedEnd: UInt8,
    _ code: UInt32,
    _ msg: Msg,
    _ ctn: ValPtr?,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    let hdr = state.pointee.hdr.unsafelyUnwrapped
    if isTruncatedEnd(tables, hdr, pos, end, code, state.pointee.flg) {
        return incrMore(state, end, savedEnd, ctn, err)
    }
    state.pointee.ctn = ctn
    err.pointee.pos = pos - hdr
    err.pointee.code = code
    err.pointee.msg = msg
    end.pointee = savedEnd
    return nil
}

@inline(never)
private func incrResumeStr(
    _ t: Tables,
    _ state: UnsafeMutablePointer<RawIncrState>,
    _ ptr: BytePtr,
    _ end: BytePtr,
    _ val: ValPtr
) -> IncrStrResult {
    var cur = ptr
    var msg = Msg.none
    let ok = readStrOpt(t, 0x22, &cur, end, state.pointee.flg, val, &msg, state.strCon, false)
    return IncrStrResult(cur: cur, msg: msg, ok: ok)
}

@inline(__always)
private func incrSkipIndentation(_ t: CharacterBaseTables, _ cur: inout BytePtr) {
    // yyjson's incremental reader takes white space one byte at a time. This does the same up
    // to the second byte of a run and takes the rest in pairs of spaces, as the indented
    // reader of whole documents does. A pair cannot pass the end of the input: the byte there
    // is zero, and the one after it is inside the buffer's padding.
    cur += 1
    if charIsSpace(t, cur.pointee) {
        let pair = pat16(0x20, 0x20)
        while load16(cur) == pair { cur += 2 }
        while charIsSpace(t, cur.pointee) { cur += 1 }
    }
}

@inline(never)
private func incrReadRootValue(
    _ t: Tables,
    _ state: UnsafeMutablePointer<RawIncrState>,
    _ ptr: BytePtr,
    _ end: BytePtr,
    _ val: ValPtr,
    _ rawPtr: BytePtr
) -> IncrRootResult {
    var cur = ptr
    var pre = rawPtr
    var msg = Msg.none
    let flg = state.pointee.flg
    let hdr = state.pointee.hdr.unsafelyUnwrapped
    let len = UInt(bitPattern: end - hdr)
    let c = cur.pointee

    if charIsNum(t, c) {
        if _fastPath(readNum(t, &cur, &pre, flg, val, &msg)) {
            if _slowPath(len < UInt(bitPattern: state.pointee.bufLen)) {
                if _slowPath(!(cur < end)) {
                    if _slowPath(state.pointee.cur + incrNumMaxLen < cur) {
                        return IncrRootResult(cur: cur, pre: pre, code: rcInvalidNumber, msg: .incrNumberTooLong)
                    }
                    return IncrRootResult(cur: cur, pre: pre, code: rcMore, msg: .none)
                }
            }
            return IncrRootResult(cur: cur, pre: pre, code: rcSuccess, msg: .none)
        }
        return IncrRootResult(cur: cur, pre: pre, code: rcInvalidNumber, msg: msg)
    }
    if c == 0x22 {
        if _fastPath(readStrOpt(t, 0x22, &cur, end, flg, val, &msg, state.strCon, false)) {
            return IncrRootResult(cur: cur, pre: pre, code: rcSuccess, msg: .none)
        }
        return IncrRootResult(cur: cur, pre: pre, code: rcInvalidString, msg: msg)
    }
    if c == 0x74 {
        if _fastPath(readTrue(&cur, val)) {
            return IncrRootResult(cur: cur, pre: pre, code: rcSuccess, msg: .none)
        }
        return IncrRootResult(cur: cur, pre: pre, code: rcLiteral, msg: .charT)
    }
    if c == 0x66 {
        if _fastPath(readFalse(&cur, val)) {
            return IncrRootResult(cur: cur, pre: pre, code: rcSuccess, msg: .none)
        }
        return IncrRootResult(cur: cur, pre: pre, code: rcLiteral, msg: .charF)
    }
    if c == 0x6E {
        if _fastPath(readNull(&cur, val)) {
            return IncrRootResult(cur: cur, pre: pre, code: rcSuccess, msg: .none)
        }
        return IncrRootResult(cur: cur, pre: pre, code: rcLiteral, msg: .charN)
    }

    msg = .incrRootValue
    if cur == hdr {
        if isUTF8BOM(hdr) {
            msg = .errBOM
        } else if len >= 4 && isUTF32BOM(hdr) {
            msg = .errUTF32
        } else if len >= 2 && isUTF16BOM(hdr) {
            msg = .errUTF16
        }
    }
    return IncrRootResult(cur: cur, pre: pre, code: rcUnexpectedCharacter, msg: msg)
}

@inline(never)
func incrRead(
    _ statePtr: UnsafeMutablePointer<RawIncrState>?,
    _ len: Int,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    guard let state = statePtr else {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrStateNull, pos: 0)
        return nil
    }
    if _slowPath(len == 0) {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .inputLengthZero, pos: 0)
        return nil
    }
    if _slowPath(UInt(bitPattern: len) > UInt(bitPattern: state.pointee.bufLen)) {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrLengthTooLarge, pos: 0)
        return nil
    }
    guard let hdr = state.pointee.hdr else {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrInvalidState, pos: 0)
        return nil
    }

    let t = CharacterBaseTables(tables: tables)
    let end = hdr + len
    let con = state.strCon
    var cur = state.pointee.cur
    var ctnLen = state.pointee.ctnLen
    var rawPtr = state.pointee.rawPtr
    var msg = Msg.none
    var code = rcSuccess
    var st: IncrStep
    var val: ValPtr
    var ctn: ValPtr

    let savedEnd = end.pointee
    end.pointee = 0

    let label = state.pointee.label
    if label == incrLabelDocBegin {
        if _slowPath(!charIsCtn(cur.pointee)) {
            while charIsSpace(t, cur.pointee) { cur += 1 }
            if _slowPath(!(cur < end)) {
                return incrMore(state, end, savedEnd, state.pointee.ctn, err)
            }
        }

        if state.pointee.valHdr != nil, let saved = state.pointee.val {
            val = saved
            ctn = val
        } else {
            let hdrLen = docHeaderLen
            let alcLen: Int
            if _fastPath(charIsCtn(cur.pointee)) {
                let alcMax = UInt.max / UInt(valSize)
                let datLen = state.pointee.flg & rfStopWhenDone != 0 ? 256 : UInt(bitPattern: state.pointee.bufLen)
                let count = UInt(bitPattern: hdrLen) &+ (datLen / UInt(bitPattern: readerEstimatedMinifyRatio)) &+ 4
                alcLen = Int(bitPattern: count < alcMax ? count : alcMax)
            } else {
                alcLen = hdrLen &+ 1
            }
            let alc = state.pointee.alc
            guard let mem = alc.malloc(alc.context, alcLen &* valSize) else {
                err.pointee.pos = cur - hdr
                err.pointee.code = rcMemoryAllocation
                err.pointee.msg = .malloc
                end.pointee = savedEnd
                return nil
            }
            let valHdr = mem.assumingMemoryBound(to: RawValue.self)
            val = valHdr + hdrLen
            ctn = val
            ctnLen = 0
            state.pointee.valHdr = valHdr
            state.pointee.valEnd = valHdr + (alcLen &- 2)
            state.pointee.alcLen = alcLen
            state.pointee.hdrLen = hdrLen
            incrSave(state, incrLabelDocBegin, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                return incrMore(state, end, savedEnd, ctn, err)
            }
        }

        let c = cur.pointee
        if c == 0x7B {
            cur += 1
            ctn.pointee.tag = UInt64(typeObj)
            ctn.pointee.uni = 0
            st = .objKeyBegin
        } else if c == 0x5B {
            cur += 1
            ctn.pointee.tag = UInt64(typeArr)
            ctn.pointee.uni = 0
            st = .arrValBegin
        } else {
            let r = incrReadRootValue(t.tables, state, cur, end, val, rawPtr)
            cur = r.cur
            rawPtr = r.pre
            if _fastPath(r.code == rcSuccess) {
                st = .docEnd
            } else if r.code == rcMore {
                st = .unexpectedEnd
            } else {
                code = r.code
                msg = r.msg
                st = .fail
            }
        }
    } else {
        switch label {
        case incrLabelArrValBegin: st = .arrValBegin
        case incrLabelArrValEnd: st = .arrValEnd
        case incrLabelObjKeyBegin: st = .objKeyBegin
        case incrLabelObjKeyEnd: st = .objKeyEnd
        case incrLabelObjValBegin: st = .objValBegin
        case incrLabelObjValEnd: st = .objValEnd
        case incrLabelDocEnd: st = .docEnd
        default:
            end.pointee = savedEnd
            err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrInvalidState, pos: 0)
            return nil
        }
        guard state.pointee.valHdr != nil,
              let savedVal = state.pointee.val,
              let savedCtn = state.pointee.ctn
        else {
            end.pointee = savedEnd
            err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrInvalidState, pos: 0)
            return nil
        }
        val = savedVal
        ctn = savedCtn
    }

    while true {
        switch st {
        case .arrBegin:
            ctn.pointee.tag = ((UInt64(truncatingIfNeeded: ctnLen) &+ 1) << tagBit) | (ctn.pointee.tag & UInt64(tagMask))
            if !incrValIncr(state, &val, &ctn) {
                st = .failAlloc
                continue
            }
            val.pointee.tag = UInt64(typeArr)
            val.pointee.uni = incrOffset(val, ctn)
            ctn = val
            ctnLen = 0
            fallthrough

        case .arrValBegin:
            incrSave(state, incrLabelArrValBegin, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            fallthrough

        case .arrValContinue:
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
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _fastPath(readNum(t.tables, &cur, &rawPtr, state.pointee.flg, val, &msg)) {
                    st = .arrValMaybeEnd
                    continue
                }
                code = rcInvalidNumber
                st = .fail
                continue
            }
            if c == 0x22 {
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _slowPath(incrStrPending(con)) {
                    let r = incrResumeStr(t.tables, state, cur, end, val)
                    cur = r.cur
                    msg = r.msg
                    if _fastPath(r.ok) {
                        st = .arrValEnd
                        continue
                    }
                    code = rcInvalidString
                    st = .fail
                    continue
                }
                if _fastPath(readStrOpt(t, 0x22, &cur, end, state.pointee.flg, val, &msg, con, false)) {
                    st = .arrValEnd
                    continue
                }
                code = rcInvalidString
                st = .fail
                continue
            }
            if c == 0x74 {
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _fastPath(readTrue(&cur, val)) {
                    st = .arrValEnd
                    continue
                }
                code = rcLiteral
                msg = .charT
                st = .fail
                continue
            }
            if c == 0x66 {
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _fastPath(readFalse(&cur, val)) {
                    st = .arrValEnd
                    continue
                }
                code = rcLiteral
                msg = .charF
                st = .fail
                continue
            }
            if c == 0x6E {
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _fastPath(readNull(&cur, val)) {
                    st = .arrValEnd
                    continue
                }
                code = rcLiteral
                msg = .charN
                st = .fail
                continue
            }
            if c == 0x5D {
                cur += 1
                if _fastPath(ctnLen == 0) {
                    st = .arrEnd
                    continue
                }
                repeat { cur -= 1 } while cur.pointee != 0x2C
                code = rcJSONStructure
                msg = .comma
                st = .fail
                continue
            }
            if charIsSpace(t, c) {
                incrSkipIndentation(t, &cur)
                st = .arrValContinue
                continue
            }
            code = rcUnexpectedCharacter
            msg = .char
            st = .fail
            continue

        case .arrValMaybeEnd:
            if _slowPath(!(cur < end)) {
                if _slowPath(state.pointee.cur + incrNumMaxLen < cur) {
                    code = rcInvalidNumber
                    msg = .incrNumberTooLong
                    st = .fail
                    continue
                }
                st = .unexpectedEnd
                continue
            }
            fallthrough

        case .arrValEnd:
            incrSave(state, incrLabelArrValEnd, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            let c = cur.pointee
            if c == 0x2C {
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
                incrSkipIndentation(t, &cur)
                st = .arrValEnd
                continue
            }
            code = rcUnexpectedCharacter
            msg = .arrEnd
            st = .fail
            continue

        case .arrEnd:
            let parent = UnsafeMutableRawPointer(ctn).advanced(by: 0 &- ctn.ofs).assumingMemoryBound(to: RawValue.self)
            ctn.pointee.uni = incrOffset(val, ctn) &+ UInt64(valSize)
            ctn.pointee.tag = (UInt64(truncatingIfNeeded: ctnLen) << tagBit) | UInt64(typeArr)
            if _slowPath(ctn == parent) {
                st = .docEnd
                continue
            }
            ctn = parent
            ctnLen = Int(truncatingIfNeeded: ctn.pointee.tag >> tagBit)
            if UInt8(truncatingIfNeeded: ctn.pointee.tag) & typeMask == typeObj {
                st = .objValEnd
            } else {
                st = .arrValEnd
            }
            continue

        case .objBegin:
            ctn.pointee.tag = ((UInt64(truncatingIfNeeded: ctnLen) &+ 1) << tagBit) | (ctn.pointee.tag & UInt64(tagMask))
            if !incrValIncr(state, &val, &ctn) {
                st = .failAlloc
                continue
            }
            val.pointee.tag = UInt64(typeObj)
            val.pointee.uni = incrOffset(val, ctn)
            ctn = val
            ctnLen = 0
            fallthrough

        case .objKeyBegin:
            incrSave(state, incrLabelObjKeyBegin, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            if _fastPath(cur.pointee == 0x22) {
                st = .objKeyString
                continue
            }
            fallthrough

        case .objKeyOther:
            var c = cur.pointee
            if charIsSpace(t, c) {
                incrSkipIndentation(t, &cur)
                c = cur.pointee
                if _fastPath(c == 0x22) {
                    st = .objKeyString
                    continue
                }
            }
            if _fastPath(c == 0x7D) {
                cur += 1
                if _fastPath(ctnLen == 0) {
                    st = .objEnd
                    continue
                }
                repeat { cur -= 1 } while cur.pointee != 0x2C
                code = rcJSONStructure
                msg = .comma
                st = .fail
                continue
            }
            code = rcUnexpectedCharacter
            msg = .objKey
            st = .fail
            continue

        case .objKeyString:
            if !incrValIncr(state, &val, &ctn) {
                st = .failAlloc
                continue
            }
            ctnLen &+= 1
            if _slowPath(incrStrPending(con)) {
                let r = incrResumeStr(t.tables, state, cur, end, val)
                cur = r.cur
                msg = r.msg
                if _fastPath(r.ok) {
                    st = .objKeyEnd
                    continue
                }
                code = rcInvalidString
                st = .fail
                continue
            }
            if _fastPath(readStrOpt(t, 0x22, &cur, end, state.pointee.flg, val, &msg, con, false)) {
                st = .objKeyEnd
                continue
            }
            code = rcInvalidString
            st = .fail
            continue

        case .objKeyEnd:
            incrSave(state, incrLabelObjKeyEnd, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            let c = cur.pointee
            if _fastPath(c == 0x3A) {
                cur += 1
                st = .objValBegin
                continue
            }
            if charIsSpace(t, c) {
                repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                st = .objKeyEnd
                continue
            }
            code = rcUnexpectedCharacter
            msg = .objSep
            st = .fail
            continue

        case .objValBegin:
            incrSave(state, incrLabelObjValBegin, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            fallthrough

        case .objValContinue:
            let c = cur.pointee
            if c == 0x22 {
                val += 1
                ctnLen &+= 1
                if _slowPath(incrStrPending(con)) {
                    let r = incrResumeStr(t.tables, state, cur, end, val)
                    cur = r.cur
                    msg = r.msg
                    if _fastPath(r.ok) {
                        st = .objValEnd
                        continue
                    }
                    code = rcInvalidString
                    st = .fail
                    continue
                }
                if _fastPath(readStrOpt(t, 0x22, &cur, end, state.pointee.flg, val, &msg, con, false)) {
                    st = .objValEnd
                    continue
                }
                code = rcInvalidString
                st = .fail
                continue
            }
            if charIsNum(t, c) {
                val += 1
                ctnLen &+= 1
                if _fastPath(readNum(t.tables, &cur, &rawPtr, state.pointee.flg, val, &msg)) {
                    st = .objValMaybeEnd
                    continue
                }
                code = rcInvalidNumber
                st = .fail
                continue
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
                code = rcLiteral
                msg = .charT
                st = .fail
                continue
            }
            if c == 0x66 {
                val += 1
                ctnLen &+= 1
                if _fastPath(readFalse(&cur, val)) {
                    st = .objValEnd
                    continue
                }
                code = rcLiteral
                msg = .charF
                st = .fail
                continue
            }
            if c == 0x6E {
                val += 1
                ctnLen &+= 1
                if _fastPath(readNull(&cur, val)) {
                    st = .objValEnd
                    continue
                }
                code = rcLiteral
                msg = .charN
                st = .fail
                continue
            }
            if charIsSpace(t, c) {
                repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                st = .objValContinue
                continue
            }
            code = rcUnexpectedCharacter
            msg = .char
            st = .fail
            continue

        case .objValMaybeEnd:
            if _slowPath(!(cur < end)) {
                if _slowPath(state.pointee.cur + incrNumMaxLen < cur) {
                    code = rcInvalidNumber
                    msg = .incrNumberTooLong
                    st = .fail
                    continue
                }
                st = .unexpectedEnd
                continue
            }
            fallthrough

        case .objValEnd:
            incrSave(state, incrLabelObjValEnd, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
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
                incrSkipIndentation(t, &cur)
                st = .objValEnd
                continue
            }
            code = rcUnexpectedCharacter
            msg = .objEnd
            st = .fail
            continue

        case .objEnd:
            let parent = UnsafeMutableRawPointer(ctn).advanced(by: 0 &- ctn.ofs).assumingMemoryBound(to: RawValue.self)
            ctn.pointee.uni = incrOffset(val, ctn) &+ UInt64(valSize)
            ctn.pointee.tag = (UInt64(truncatingIfNeeded: ctnLen) << (tagBit - 1)) | UInt64(typeObj)
            if _slowPath(ctn == parent) {
                st = .docEnd
                continue
            }
            ctn = parent
            ctnLen = Int(truncatingIfNeeded: ctn.pointee.tag >> tagBit)
            if UInt8(truncatingIfNeeded: ctn.pointee.tag) & typeMask == typeObj {
                st = .objValEnd
            } else {
                st = .arrValEnd
            }
            continue

        case .docEnd:
            let hdr = state.pointee.hdr.unsafelyUnwrapped
            let flg = state.pointee.flg
            let pending = UInt(bitPattern: end - hdr) < UInt(bitPattern: state.pointee.bufLen)
            if _slowPath(cur < end || pending) && flg & rfStopWhenDone == 0 {
                incrSave(state, incrLabelDocEnd, cur, val, ctnLen, rawPtr)
                if _slowPath(!(cur < end)) {
                    st = .unexpectedEnd
                    continue
                }
                while charIsSpace(t, cur.pointee) { cur += 1 }
                if _slowPath(cur < end) {
                    code = rcUnexpectedContent
                    msg = .garbage
                    st = .fail
                    continue
                }
                if _slowPath(pending) {
                    st = .unexpectedEnd
                    continue
                }
            }

            end.pointee = savedEnd
            rawPtr.pointee = 0
            let valHdr = state.pointee.valHdr.unsafelyUnwrapped
            let doc = UnsafeMutableRawPointer(valHdr).assumingMemoryBound(to: RawDocument.self)
            let root = valHdr + docHeaderLen
            doc.pointee.root = root
            doc.pointee.alc = state.pointee.alc
            doc.pointee.datRead = cur - hdr
            doc.pointee.valRead = (val - root) &+ 1
            doc.pointee.strPool = flg & rfInsitu != 0 ? nil : hdr
            state.pointee.hdr = nil
            state.pointee.valHdr = nil
            err.pointee = RawReadError()
            return doc

        case .unexpectedEnd:
            return incrMore(state, end, savedEnd, ctn, err)

        case .failAlloc:
            return incrFailAlloc(state, cur, end, savedEnd, ctn, err)

        case .fail:
            return incrFail(state, cur, end, savedEnd, code, msg, ctn, err)
        }
    }
}

@inline(never)
private func incrReadLongStrings(
    _ statePtr: UnsafeMutablePointer<RawIncrState>?,
    _ len: Int,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    // This is incrRead line for line, with the string reader's eight-byte loops on in the three
    // readStrOpt calls. It is a copy because every way of sharing one body between the two
    // changed the code of incrRead itself, and documents of short strings were read more slowly.
    // Benchmarks/Scratch/tools/incrsync.py checks that the two are still the same.
    guard let state = statePtr else {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrStateNull, pos: 0)
        return nil
    }
    if _slowPath(len == 0) {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .inputLengthZero, pos: 0)
        return nil
    }
    if _slowPath(UInt(bitPattern: len) > UInt(bitPattern: state.pointee.bufLen)) {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrLengthTooLarge, pos: 0)
        return nil
    }
    guard let hdr = state.pointee.hdr else {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrInvalidState, pos: 0)
        return nil
    }

    let t = CharacterBaseTables(tables: tables)
    let end = hdr + len
    let con = state.strCon
    var cur = state.pointee.cur
    var ctnLen = state.pointee.ctnLen
    var rawPtr = state.pointee.rawPtr
    var msg = Msg.none
    var code = rcSuccess
    var st: IncrStep
    var val: ValPtr
    var ctn: ValPtr

    let savedEnd = end.pointee
    end.pointee = 0

    let label = state.pointee.label
    if label == incrLabelDocBegin {
        if _slowPath(!charIsCtn(cur.pointee)) {
            while charIsSpace(t, cur.pointee) { cur += 1 }
            if _slowPath(!(cur < end)) {
                return incrMore(state, end, savedEnd, state.pointee.ctn, err)
            }
        }

        if state.pointee.valHdr != nil, let saved = state.pointee.val {
            val = saved
            ctn = val
        } else {
            let hdrLen = docHeaderLen
            let alcLen: Int
            if _fastPath(charIsCtn(cur.pointee)) {
                let alcMax = UInt.max / UInt(valSize)
                let datLen = state.pointee.flg & rfStopWhenDone != 0 ? 256 : UInt(bitPattern: state.pointee.bufLen)
                let count = UInt(bitPattern: hdrLen) &+ (datLen / UInt(bitPattern: readerEstimatedMinifyRatio)) &+ 4
                alcLen = Int(bitPattern: count < alcMax ? count : alcMax)
            } else {
                alcLen = hdrLen &+ 1
            }
            let alc = state.pointee.alc
            guard let mem = alc.malloc(alc.context, alcLen &* valSize) else {
                err.pointee.pos = cur - hdr
                err.pointee.code = rcMemoryAllocation
                err.pointee.msg = .malloc
                end.pointee = savedEnd
                return nil
            }
            let valHdr = mem.assumingMemoryBound(to: RawValue.self)
            val = valHdr + hdrLen
            ctn = val
            ctnLen = 0
            state.pointee.valHdr = valHdr
            state.pointee.valEnd = valHdr + (alcLen &- 2)
            state.pointee.alcLen = alcLen
            state.pointee.hdrLen = hdrLen
            incrSave(state, incrLabelDocBegin, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                return incrMore(state, end, savedEnd, ctn, err)
            }
        }

        let c = cur.pointee
        if c == 0x7B {
            cur += 1
            ctn.pointee.tag = UInt64(typeObj)
            ctn.pointee.uni = 0
            st = .objKeyBegin
        } else if c == 0x5B {
            cur += 1
            ctn.pointee.tag = UInt64(typeArr)
            ctn.pointee.uni = 0
            st = .arrValBegin
        } else {
            let r = incrReadRootValue(t.tables, state, cur, end, val, rawPtr)
            cur = r.cur
            rawPtr = r.pre
            if _fastPath(r.code == rcSuccess) {
                st = .docEnd
            } else if r.code == rcMore {
                st = .unexpectedEnd
            } else {
                code = r.code
                msg = r.msg
                st = .fail
            }
        }
    } else {
        switch label {
        case incrLabelArrValBegin: st = .arrValBegin
        case incrLabelArrValEnd: st = .arrValEnd
        case incrLabelObjKeyBegin: st = .objKeyBegin
        case incrLabelObjKeyEnd: st = .objKeyEnd
        case incrLabelObjValBegin: st = .objValBegin
        case incrLabelObjValEnd: st = .objValEnd
        case incrLabelDocEnd: st = .docEnd
        default:
            end.pointee = savedEnd
            err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrInvalidState, pos: 0)
            return nil
        }
        guard state.pointee.valHdr != nil,
              let savedVal = state.pointee.val,
              let savedCtn = state.pointee.ctn
        else {
            end.pointee = savedEnd
            err.pointee = RawReadError(code: rcInvalidParameter, msg: .incrInvalidState, pos: 0)
            return nil
        }
        val = savedVal
        ctn = savedCtn
    }

    while true {
        switch st {
        case .arrBegin:
            ctn.pointee.tag = ((UInt64(truncatingIfNeeded: ctnLen) &+ 1) << tagBit) | (ctn.pointee.tag & UInt64(tagMask))
            if !incrValIncr(state, &val, &ctn) {
                st = .failAlloc
                continue
            }
            val.pointee.tag = UInt64(typeArr)
            val.pointee.uni = incrOffset(val, ctn)
            ctn = val
            ctnLen = 0
            fallthrough

        case .arrValBegin:
            incrSave(state, incrLabelArrValBegin, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            fallthrough

        case .arrValContinue:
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
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _fastPath(readNum(t.tables, &cur, &rawPtr, state.pointee.flg, val, &msg)) {
                    st = .arrValMaybeEnd
                    continue
                }
                code = rcInvalidNumber
                st = .fail
                continue
            }
            if c == 0x22 {
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _slowPath(incrStrPending(con)) {
                    let r = incrResumeStr(t.tables, state, cur, end, val)
                    cur = r.cur
                    msg = r.msg
                    if _fastPath(r.ok) {
                        st = .arrValEnd
                        continue
                    }
                    code = rcInvalidString
                    st = .fail
                    continue
                }
                if _fastPath(readStrOpt(t, 0x22, &cur, end, state.pointee.flg, val, &msg, con, true)) {
                    st = .arrValEnd
                    continue
                }
                code = rcInvalidString
                st = .fail
                continue
            }
            if c == 0x74 {
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _fastPath(readTrue(&cur, val)) {
                    st = .arrValEnd
                    continue
                }
                code = rcLiteral
                msg = .charT
                st = .fail
                continue
            }
            if c == 0x66 {
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _fastPath(readFalse(&cur, val)) {
                    st = .arrValEnd
                    continue
                }
                code = rcLiteral
                msg = .charF
                st = .fail
                continue
            }
            if c == 0x6E {
                if !incrValIncr(state, &val, &ctn) {
                    st = .failAlloc
                    continue
                }
                ctnLen &+= 1
                if _fastPath(readNull(&cur, val)) {
                    st = .arrValEnd
                    continue
                }
                code = rcLiteral
                msg = .charN
                st = .fail
                continue
            }
            if c == 0x5D {
                cur += 1
                if _fastPath(ctnLen == 0) {
                    st = .arrEnd
                    continue
                }
                repeat { cur -= 1 } while cur.pointee != 0x2C
                code = rcJSONStructure
                msg = .comma
                st = .fail
                continue
            }
            if charIsSpace(t, c) {
                incrSkipIndentation(t, &cur)
                st = .arrValContinue
                continue
            }
            code = rcUnexpectedCharacter
            msg = .char
            st = .fail
            continue

        case .arrValMaybeEnd:
            if _slowPath(!(cur < end)) {
                if _slowPath(state.pointee.cur + incrNumMaxLen < cur) {
                    code = rcInvalidNumber
                    msg = .incrNumberTooLong
                    st = .fail
                    continue
                }
                st = .unexpectedEnd
                continue
            }
            fallthrough

        case .arrValEnd:
            incrSave(state, incrLabelArrValEnd, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            let c = cur.pointee
            if c == 0x2C {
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
                incrSkipIndentation(t, &cur)
                st = .arrValEnd
                continue
            }
            code = rcUnexpectedCharacter
            msg = .arrEnd
            st = .fail
            continue

        case .arrEnd:
            let parent = UnsafeMutableRawPointer(ctn).advanced(by: 0 &- ctn.ofs).assumingMemoryBound(to: RawValue.self)
            ctn.pointee.uni = incrOffset(val, ctn) &+ UInt64(valSize)
            ctn.pointee.tag = (UInt64(truncatingIfNeeded: ctnLen) << tagBit) | UInt64(typeArr)
            if _slowPath(ctn == parent) {
                st = .docEnd
                continue
            }
            ctn = parent
            ctnLen = Int(truncatingIfNeeded: ctn.pointee.tag >> tagBit)
            if UInt8(truncatingIfNeeded: ctn.pointee.tag) & typeMask == typeObj {
                st = .objValEnd
            } else {
                st = .arrValEnd
            }
            continue

        case .objBegin:
            ctn.pointee.tag = ((UInt64(truncatingIfNeeded: ctnLen) &+ 1) << tagBit) | (ctn.pointee.tag & UInt64(tagMask))
            if !incrValIncr(state, &val, &ctn) {
                st = .failAlloc
                continue
            }
            val.pointee.tag = UInt64(typeObj)
            val.pointee.uni = incrOffset(val, ctn)
            ctn = val
            ctnLen = 0
            fallthrough

        case .objKeyBegin:
            incrSave(state, incrLabelObjKeyBegin, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            if _fastPath(cur.pointee == 0x22) {
                st = .objKeyString
                continue
            }
            fallthrough

        case .objKeyOther:
            var c = cur.pointee
            if charIsSpace(t, c) {
                incrSkipIndentation(t, &cur)
                c = cur.pointee
                if _fastPath(c == 0x22) {
                    st = .objKeyString
                    continue
                }
            }
            if _fastPath(c == 0x7D) {
                cur += 1
                if _fastPath(ctnLen == 0) {
                    st = .objEnd
                    continue
                }
                repeat { cur -= 1 } while cur.pointee != 0x2C
                code = rcJSONStructure
                msg = .comma
                st = .fail
                continue
            }
            code = rcUnexpectedCharacter
            msg = .objKey
            st = .fail
            continue

        case .objKeyString:
            if !incrValIncr(state, &val, &ctn) {
                st = .failAlloc
                continue
            }
            ctnLen &+= 1
            if _slowPath(incrStrPending(con)) {
                let r = incrResumeStr(t.tables, state, cur, end, val)
                cur = r.cur
                msg = r.msg
                if _fastPath(r.ok) {
                    st = .objKeyEnd
                    continue
                }
                code = rcInvalidString
                st = .fail
                continue
            }
            if _fastPath(readStrOpt(t, 0x22, &cur, end, state.pointee.flg, val, &msg, con, true)) {
                st = .objKeyEnd
                continue
            }
            code = rcInvalidString
            st = .fail
            continue

        case .objKeyEnd:
            incrSave(state, incrLabelObjKeyEnd, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            let c = cur.pointee
            if _fastPath(c == 0x3A) {
                cur += 1
                st = .objValBegin
                continue
            }
            if charIsSpace(t, c) {
                repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                st = .objKeyEnd
                continue
            }
            code = rcUnexpectedCharacter
            msg = .objSep
            st = .fail
            continue

        case .objValBegin:
            incrSave(state, incrLabelObjValBegin, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
            }
            fallthrough

        case .objValContinue:
            let c = cur.pointee
            if c == 0x22 {
                val += 1
                ctnLen &+= 1
                if _slowPath(incrStrPending(con)) {
                    let r = incrResumeStr(t.tables, state, cur, end, val)
                    cur = r.cur
                    msg = r.msg
                    if _fastPath(r.ok) {
                        st = .objValEnd
                        continue
                    }
                    code = rcInvalidString
                    st = .fail
                    continue
                }
                if _fastPath(readStrOpt(t, 0x22, &cur, end, state.pointee.flg, val, &msg, con, true)) {
                    st = .objValEnd
                    continue
                }
                code = rcInvalidString
                st = .fail
                continue
            }
            if charIsNum(t, c) {
                val += 1
                ctnLen &+= 1
                if _fastPath(readNum(t.tables, &cur, &rawPtr, state.pointee.flg, val, &msg)) {
                    st = .objValMaybeEnd
                    continue
                }
                code = rcInvalidNumber
                st = .fail
                continue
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
                code = rcLiteral
                msg = .charT
                st = .fail
                continue
            }
            if c == 0x66 {
                val += 1
                ctnLen &+= 1
                if _fastPath(readFalse(&cur, val)) {
                    st = .objValEnd
                    continue
                }
                code = rcLiteral
                msg = .charF
                st = .fail
                continue
            }
            if c == 0x6E {
                val += 1
                ctnLen &+= 1
                if _fastPath(readNull(&cur, val)) {
                    st = .objValEnd
                    continue
                }
                code = rcLiteral
                msg = .charN
                st = .fail
                continue
            }
            if charIsSpace(t, c) {
                repeat { cur += 1 } while charIsSpace(t, cur.pointee)
                st = .objValContinue
                continue
            }
            code = rcUnexpectedCharacter
            msg = .char
            st = .fail
            continue

        case .objValMaybeEnd:
            if _slowPath(!(cur < end)) {
                if _slowPath(state.pointee.cur + incrNumMaxLen < cur) {
                    code = rcInvalidNumber
                    msg = .incrNumberTooLong
                    st = .fail
                    continue
                }
                st = .unexpectedEnd
                continue
            }
            fallthrough

        case .objValEnd:
            incrSave(state, incrLabelObjValEnd, cur, val, ctnLen, rawPtr)
            if _slowPath(!(cur < end)) {
                st = .unexpectedEnd
                continue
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
                incrSkipIndentation(t, &cur)
                st = .objValEnd
                continue
            }
            code = rcUnexpectedCharacter
            msg = .objEnd
            st = .fail
            continue

        case .objEnd:
            let parent = UnsafeMutableRawPointer(ctn).advanced(by: 0 &- ctn.ofs).assumingMemoryBound(to: RawValue.self)
            ctn.pointee.uni = incrOffset(val, ctn) &+ UInt64(valSize)
            ctn.pointee.tag = (UInt64(truncatingIfNeeded: ctnLen) << (tagBit - 1)) | UInt64(typeObj)
            if _slowPath(ctn == parent) {
                st = .docEnd
                continue
            }
            ctn = parent
            ctnLen = Int(truncatingIfNeeded: ctn.pointee.tag >> tagBit)
            if UInt8(truncatingIfNeeded: ctn.pointee.tag) & typeMask == typeObj {
                st = .objValEnd
            } else {
                st = .arrValEnd
            }
            continue

        case .docEnd:
            let hdr = state.pointee.hdr.unsafelyUnwrapped
            let flg = state.pointee.flg
            let pending = UInt(bitPattern: end - hdr) < UInt(bitPattern: state.pointee.bufLen)
            if _slowPath(cur < end || pending) && flg & rfStopWhenDone == 0 {
                incrSave(state, incrLabelDocEnd, cur, val, ctnLen, rawPtr)
                if _slowPath(!(cur < end)) {
                    st = .unexpectedEnd
                    continue
                }
                while charIsSpace(t, cur.pointee) { cur += 1 }
                if _slowPath(cur < end) {
                    code = rcUnexpectedContent
                    msg = .garbage
                    st = .fail
                    continue
                }
                if _slowPath(pending) {
                    st = .unexpectedEnd
                    continue
                }
            }

            end.pointee = savedEnd
            rawPtr.pointee = 0
            let valHdr = state.pointee.valHdr.unsafelyUnwrapped
            let doc = UnsafeMutableRawPointer(valHdr).assumingMemoryBound(to: RawDocument.self)
            let root = valHdr + docHeaderLen
            doc.pointee.root = root
            doc.pointee.alc = state.pointee.alc
            doc.pointee.datRead = cur - hdr
            doc.pointee.valRead = (val - root) &+ 1
            doc.pointee.strPool = flg & rfInsitu != 0 ? nil : hdr
            state.pointee.hdr = nil
            state.pointee.valHdr = nil
            err.pointee = RawReadError()
            return doc

        case .unexpectedEnd:
            return incrMore(state, end, savedEnd, ctn, err)

        case .failAlloc:
            return incrFailAlloc(state, cur, end, savedEnd, ctn, err)

        case .fail:
            return incrFail(state, cur, end, savedEnd, code, msg, ctn, err)
        }
    }
}

@inline(never)
private func incrChooseStrings(_ state: UnsafeMutablePointer<RawIncrState>, _ len: Int) {
    let strings = state.strings
    #if DifferentialTesting
    if spiReadsWithLongStringReaders {
        strings.pointee = incrStringsLong
        return
    }
    #endif
    let bufLen = state.pointee.bufLen
    if bufLen < 1 << 18 {
        strings.pointee = incrStringsShort
        return
    }
    guard let hdr = state.pointee.hdr else { return }
    if len < 4096 || len > bufLen { return }
    strings.pointee = startsWithLongStrings(hdr, hdr + 4096) ? incrStringsLong : incrStringsShort
}

func incrReadDocument(
    _ statePtr: UnsafeMutablePointer<RawIncrState>?,
    _ len: Int,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    guard let state = statePtr else { return incrRead(statePtr, len, err) }
    let strings = state.strings
    if _slowPath(strings.pointee == incrStringsUnknown) {
        incrChooseStrings(state, len)
    }
    if _slowPath(strings.pointee == incrStringsLong) {
        return incrReadLongStrings(statePtr, len, err)
    }
    return incrRead(statePtr, len, err)
}
