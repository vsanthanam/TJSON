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

enum PatchMsg: UInt8 {
    case none
    case parameterNull
    case patchNotArray
    case copyValue
    case operationNotObject
    case missingOp
    case missingPath
    case missingValue
    case missingFrom
    case invalidOp
    case invalidPath
    case invalidFrom
    case addPath
    case removePath
    case replacePath
    case moveIntoChild
    case removeFrom
    case getFrom
    case getPath
    case testEqual
    case unsupportedOp

    var text: String {
        switch self {
        case .none: ""
        case .parameterNull: "input parameter is NULL"
        case .patchNotArray: "input patch is not array"
        case .copyValue: "failed to copy value"
        case .operationNotObject: "JSON patch operation is not object"
        case .missingOp: "missing key `op`"
        case .missingPath: "missing key `path`"
        case .missingValue: "missing key `value`"
        case .missingFrom: "missing key `from`"
        case .invalidOp: "invalid member `op`"
        case .invalidPath: "invalid member `path`"
        case .invalidFrom: "invalid member `from`"
        case .addPath: "failed to add `path`"
        case .removePath: "failed to remove `path`"
        case .replacePath: "failed to replace `path`"
        case .moveIntoChild: "cannot move `from` into its child"
        case .removeFrom: "failed to remove `from`"
        case .getFrom: "failed to get `from`"
        case .getPath: "failed to get `path`"
        case .testEqual: "failed to test equal"
        case .unsupportedOp: "unsupported `op`"
        }
    }
}

struct RawPatchErr {
    var code: UInt32 = 0
    var idx: Int = 0
    var msg: PatchMsg = .none
    var ptr = RawPtrErr()
}

let patchSuccess: UInt32 = 0
let patchErrInvalidParameter: UInt32 = 1
let patchErrMemoryAllocation: UInt32 = 2
let patchErrInvalidOperation: UInt32 = 3
let patchErrMissingKey: UInt32 = 4
let patchErrInvalidMember: UInt32 = 5
let patchErrEqual: UInt32 = 6
let patchErrPointer: UInt32 = 7

private enum PatchOp {
    case add
    case remove
    case replace
    case move
    case copy
    case test
    case none
}

private enum PatchKey {
    case op
    case path
    case value
    case from
}

private struct PatchStep {
    var code: UInt32
    var msg: PatchMsg

    @inline(__always)
    static var ok: PatchStep {
        PatchStep(code: patchSuccess, msg: .none)
    }
}

@inline(__always)
private func patchOpGet(_ str: UnsafePointer<UInt8>?, _ len: Int) -> PatchOp {
    switch len {
    case 3:
        let str = str.unsafelyUnwrapped
        if load24(str) == pat32(0x61, 0x64, 0x64, 0) { return .add }
        return .none
    case 4:
        let str = str.unsafelyUnwrapped
        let word = load32(str)
        if word == pat32(0x6D, 0x6F, 0x76, 0x65) { return .move }
        if word == pat32(0x63, 0x6F, 0x70, 0x79) { return .copy }
        if word == pat32(0x74, 0x65, 0x73, 0x74) { return .test }
        return .none
    case 6:
        let str = str.unsafelyUnwrapped
        if load32(str) == pat32(0x72, 0x65, 0x6D, 0x6F) && load16(str + 4) == pat16(0x76, 0x65) { return .remove }
        return .none
    case 7:
        let str = str.unsafelyUnwrapped
        if load32(str) == pat32(0x72, 0x65, 0x70, 0x6C) && load32(str + 3) == pat32(0x6C, 0x61, 0x63, 0x65) { return .replace }
        return .none
    default:
        return .none
    }
}

@inline(__always)
private func patchKeyEq(_ str: UnsafePointer<UInt8>?, _ len: Int, _ key: PatchKey) -> Bool {
    switch key {
    case .op:
        return len == 2 && load16(str.unsafelyUnwrapped) == pat16(0x6F, 0x70)
    case .path:
        return len == 4 && load32(str.unsafelyUnwrapped) == pat32(0x70, 0x61, 0x74, 0x68)
    case .value:
        return len == 5 && load32(str.unsafelyUnwrapped) == pat32(0x76, 0x61, 0x6C, 0x75) &&
            str.unsafelyUnwrapped[4] == 0x65
    case .from:
        return len == 4 && load32(str.unsafelyUnwrapped) == pat32(0x66, 0x72, 0x6F, 0x6D)
    }
}

@inline(__always)
private func patchObjGet(_ obj: ValPtr, _ which: PatchKey) -> ValPtr? {
    var len = obj.len
    var key = obj.first
    while len > 0 {
        len &-= 1
        if patchKeyEq(key.str, key.len, which) { return key + 1 }
        key = (key + 1).nextSibling
    }
    return nil
}

@inline(__always)
private func patchMutObjGet(_ obj: MutValPtr, _ which: PatchKey) -> MutValPtr? {
    var len = obj.len
    if len != 0 {
        var key = obj.child.unsafelyUnwrapped.next.next
        while len > 0 {
            len &-= 1
            if patchKeyEq(key.str, key.len, which) { return key.pointee.next }
            key = key.next.next
        }
    }
    return nil
}

@inline(__always)
private func objGetn(_ obj: ValPtr?, _ key: UnsafePointer<UInt8>?, _ keyLen: Int) -> ValPtr? {
    if let obj, obj.isObj, let key {
        var len = obj.len
        var cur = obj.first
        while len > 0 {
            len &-= 1
            if cur.equalsBytes(key, keyLen) { return cur + 1 }
            cur = (cur + 1).nextSibling
        }
    }
    return nil
}

@inline(__always)
private func patchReturnErr(_ err: inout RawPatchErr, _ code: UInt32, _ msg: PatchMsg, _ iterIdx: Int) {
    if err.ptr.code == ptrErrMemoryAllocation {
        err.code = patchErrMemoryAllocation
        err.ptr = RawPtrErr()
    } else {
        err.code = code
    }
    err.msg = msg
    err.idx = iterIdx != 0 ? iterIdx &- 1 : 0
}

@inline(__always)
private func patchPtrAdd(
    _ root: MutValPtr,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ val: MutValPtr?,
    _ doc: MutDocPtr,
    _ err: UnsafeMutablePointer<RawPtrErr>
) -> Bool {
    var ctx = RawPtrCtx()
    if mutPtrGetx(root, ptr, len, &ctx, nil) != nil && mutIsObj(ctx.ctn) {
        return mutPtrReplacex(root, ptr, len, val, nil, err) != nil
    }
    return mutPtrAddx(root, ptr, len, val, doc, false, nil, err)
}

@inline(__always)
private func patchApply(
    _ op: PatchOp,
    _ root: inout MutValPtr,
    _ pathStr: UnsafePointer<UInt8>?,
    _ pathLen: Int,
    _ fromStr: UnsafePointer<UInt8>?,
    _ fromLen: Int,
    _ val: MutValPtr?,
    _ doc: MutDocPtr,
    _ err: UnsafeMutablePointer<RawPtrErr>
) -> PatchStep {
    switch op {
    case .add:
        if _slowPath(pathLen == 0) {
            root = val.unsafelyUnwrapped
            break
        }
        if _slowPath(!patchPtrAdd(root, pathStr, pathLen, val, doc, err)) {
            return PatchStep(code: patchErrPointer, msg: .addPath)
        }
    case .remove:
        if _slowPath(mutPtrRemovex(root, pathStr, pathLen, nil, err) == nil) {
            return PatchStep(code: patchErrPointer, msg: .removePath)
        }
    case .replace:
        if _slowPath(pathLen == 0) {
            root = val.unsafelyUnwrapped
            break
        }
        if _slowPath(mutPtrReplacex(root, pathStr, pathLen, val, nil, err) == nil) {
            return PatchStep(code: patchErrPointer, msg: .replacePath)
        }
    case .move:
        if _slowPath(fromLen == 0 && pathLen == 0) { break }
        if _slowPath(
            UInt(bitPattern: fromLen) < UInt(bitPattern: pathLen) &&
                pathStr.unsafelyUnwrapped[fromLen] == 0x2F &&
                memcmp(fromStr.unsafelyUnwrapped, pathStr.unsafelyUnwrapped, fromLen) == 0
        ) {
            return PatchStep(code: patchErrInvalidMember, msg: .moveIntoChild)
        }
        guard let moved = mutPtrRemovex(root, fromStr, fromLen, nil, err) else {
            return PatchStep(code: patchErrPointer, msg: .removeFrom)
        }
        if _slowPath(pathLen == 0) {
            root = moved
            break
        }
        if _slowPath(!patchPtrAdd(root, pathStr, pathLen, moved, doc, err)) {
            return PatchStep(code: patchErrPointer, msg: .addPath)
        }
    case .copy:
        guard let source = mutPtrGetx(root, fromStr, fromLen, nil, err) else {
            return PatchStep(code: patchErrPointer, msg: .getFrom)
        }
        if _slowPath(pathLen == 0) {
            root = source
            break
        }
        guard let copied = mutValMutCopy(doc, source) else {
            return PatchStep(code: patchErrMemoryAllocation, msg: .copyValue)
        }
        if _slowPath(!patchPtrAdd(root, pathStr, pathLen, copied, doc, err)) {
            return PatchStep(code: patchErrPointer, msg: .addPath)
        }
    case .test:
        guard let test = mutPtrGetx(root, pathStr, pathLen, nil, err) else {
            return PatchStep(code: patchErrPointer, msg: .getPath)
        }
        if _slowPath(!mutEqualsImpl(val.unsafelyUnwrapped, test, true)) {
            return PatchStep(code: patchErrEqual, msg: .testEqual)
        }
    case .none:
        return PatchStep(code: patchErrInvalidMember, msg: .unsupportedOp)
    }
    return .ok
}

func patch(
    _ doc: MutDocPtr?,
    _ orig: ValPtr?,
    _ patch: ValPtr?,
    _ err: UnsafeMutablePointer<RawPatchErr>?
) -> MutValPtr? {
    var e = RawPatchErr()
    var idx = 0
    defer {
        if let err { err.pointee = e }
    }

    guard let doc, let orig, let patch else {
        patchReturnErr(&e, patchErrInvalidParameter, .parameterNull, idx)
        return nil
    }
    if _slowPath(!patch.isArr) {
        patchReturnErr(&e, patchErrInvalidParameter, .patchNotArray, idx)
        return nil
    }
    guard var root = valMutCopy(doc, orig) else {
        patchReturnErr(&e, patchErrMemoryAllocation, .copyValue, idx)
        return nil
    }

    let max = patch.len
    var cur = patch.first
    while idx < max {
        let obj = cur
        cur = obj.nextSibling
        idx &+= 1

        var val: MutValPtr? = nil
        var fromStr: UnsafePointer<UInt8>? = nil
        var fromLen = 0
        if _slowPath(!obj.isObj) {
            patchReturnErr(&e, patchErrInvalidOperation, .operationNotObject, idx)
            return nil
        }

        guard let op = patchObjGet(obj, .op) else {
            patchReturnErr(&e, patchErrMissingKey, .missingOp, idx)
            return nil
        }
        if _slowPath(!op.isStr) {
            patchReturnErr(&e, patchErrInvalidMember, .invalidOp, idx)
            return nil
        }
        let opEnum = patchOpGet(op.str, op.len)

        guard let path = patchObjGet(obj, .path) else {
            patchReturnErr(&e, patchErrMissingKey, .missingPath, idx)
            return nil
        }
        if _slowPath(!path.isStr) {
            patchReturnErr(&e, patchErrInvalidMember, .invalidPath, idx)
            return nil
        }
        let pathLen = path.len

        switch opEnum {
        case .add, .replace, .test:
            guard let value = patchObjGet(obj, .value) else {
                patchReturnErr(&e, patchErrMissingKey, .missingValue, idx)
                return nil
            }
            val = valMutCopy(doc, value)
            if _slowPath(val == nil) {
                patchReturnErr(&e, patchErrMemoryAllocation, .copyValue, idx)
                return nil
            }
        case .move, .copy:
            guard let from = patchObjGet(obj, .from) else {
                patchReturnErr(&e, patchErrMissingKey, .missingFrom, idx)
                return nil
            }
            if _slowPath(!from.isStr) {
                patchReturnErr(&e, patchErrInvalidMember, .invalidFrom, idx)
                return nil
            }
            fromStr = from.str
            fromLen = from.len
        default:
            break
        }

        let step = patchApply(opEnum, &root, path.str, pathLen, fromStr, fromLen, val, doc, &e.ptr)
        if _slowPath(step.code != patchSuccess) {
            patchReturnErr(&e, step.code, step.msg, idx)
            return nil
        }
    }
    return root
}

func mutPatch(
    _ doc: MutDocPtr?,
    _ orig: MutValPtr?,
    _ patch: MutValPtr?,
    _ err: UnsafeMutablePointer<RawPatchErr>?
) -> MutValPtr? {
    var e = RawPatchErr()
    var iter = RawMutArrIter()
    defer {
        if let err { err.pointee = e }
    }

    guard let doc, let orig, let patch else {
        patchReturnErr(&e, patchErrInvalidParameter, .parameterNull, iter.idx)
        return nil
    }
    if _slowPath(!patch.isArr) {
        patchReturnErr(&e, patchErrInvalidParameter, .patchNotArray, iter.idx)
        return nil
    }
    guard var root = mutValMutCopy(doc, orig) else {
        patchReturnErr(&e, patchErrMemoryAllocation, .copyValue, iter.idx)
        return nil
    }

    mutArrIterInit(patch, &iter)
    while let obj = mutArrIterNext(&iter) {
        var val: MutValPtr? = nil
        var fromStr: UnsafePointer<UInt8>? = nil
        var fromLen = 0
        if !obj.isObj {
            patchReturnErr(&e, patchErrInvalidOperation, .operationNotObject, iter.idx)
            return nil
        }

        guard let op = patchMutObjGet(obj, .op) else {
            patchReturnErr(&e, patchErrMissingKey, .missingOp, iter.idx)
            return nil
        }
        if _slowPath(!op.isStr) {
            patchReturnErr(&e, patchErrInvalidMember, .invalidOp, iter.idx)
            return nil
        }
        let opEnum = patchOpGet(op.str, op.len)

        guard let path = patchMutObjGet(obj, .path) else {
            patchReturnErr(&e, patchErrMissingKey, .missingPath, iter.idx)
            return nil
        }
        if _slowPath(!path.isStr) {
            patchReturnErr(&e, patchErrInvalidMember, .invalidPath, iter.idx)
            return nil
        }
        let pathLen = path.len

        switch opEnum {
        case .add, .replace, .test:
            guard let value = patchMutObjGet(obj, .value) else {
                patchReturnErr(&e, patchErrMissingKey, .missingValue, iter.idx)
                return nil
            }
            val = mutValMutCopy(doc, value)
            if _slowPath(val == nil) {
                patchReturnErr(&e, patchErrMemoryAllocation, .copyValue, iter.idx)
                return nil
            }
        case .move, .copy:
            guard let from = patchMutObjGet(obj, .from) else {
                patchReturnErr(&e, patchErrMissingKey, .missingFrom, iter.idx)
                return nil
            }
            if _slowPath(!from.isStr) {
                patchReturnErr(&e, patchErrInvalidMember, .invalidFrom, iter.idx)
                return nil
            }
            fromStr = from.str
            fromLen = from.len
        default:
            break
        }

        let step = patchApply(opEnum, &root, path.str, pathLen, fromStr, fromLen, val, doc, &e.ptr)
        if _slowPath(step.code != patchSuccess) {
            patchReturnErr(&e, step.code, step.msg, iter.idx)
            return nil
        }
    }
    return root
}

func mergePatch(_ doc: MutDocPtr?, _ orig: ValPtr?, _ patch: ValPtr?) -> MutValPtr? {
    guard let patch, patch.isObj else {
        return valMutCopy(doc, patch)
    }

    guard let builder = mutObj(doc) else { return nil }

    var origObj: ValPtr? = nil
    if let orig, orig.isObj { origObj = orig }

    if let origObj {
        var idx = 0
        let max = origObj.len
        var key = origObj.first
        while idx < max {
            let origVal = key + 1
            if objGetn(patch, key.str, key.len) == nil {
                let mutKey = valMutCopy(doc, key)
                let mutVal = valMutCopy(doc, origVal)
                if !mutObjAdd(builder, mutKey, mutVal) { return nil }
            }
            idx &+= 1
            key = origVal.nextSibling
        }
    }

    var idx = 0
    let max = patch.len
    var key = patch.first
    while idx < max {
        let patchVal = key + 1
        if !patchVal.isNull {
            let mutKey = valMutCopy(doc, key)
            let origVal = objGetn(origObj, key.str, key.len)
            let mergedVal = mergePatch(doc, origVal, patchVal)
            if !mutObjAdd(builder, mutKey, mergedVal) { return nil }
        }
        idx &+= 1
        key = patchVal.nextSibling
    }

    return builder
}

func mutMergePatch(_ doc: MutDocPtr?, _ orig: MutValPtr?, _ patch: MutValPtr?) -> MutValPtr? {
    guard let patch, patch.isObj else {
        return mutValMutCopy(doc, patch)
    }

    guard let builder = mutObj(doc) else { return nil }

    var origObj: MutValPtr? = nil
    if let orig, orig.isObj { origObj = orig }

    if let origObj {
        var idx = 0
        let max = origObj.len
        if max != 0 {
            var key = origObj.child.unsafelyUnwrapped.next.next
            while idx < max {
                let origVal = key.next
                if mutObjGetn(patch, key.str, key.len) == nil {
                    let mutKey = mutValMutCopy(doc, key)
                    let mutVal = mutValMutCopy(doc, origVal)
                    if !mutObjAdd(builder, mutKey, mutVal) { return nil }
                }
                idx &+= 1
                key = origVal.next
            }
        }
    }

    var idx = 0
    let max = patch.len
    if max != 0 {
        var key = patch.child.unsafelyUnwrapped.next.next
        while idx < max {
            let patchVal = key.next
            if !patchVal.isNull {
                let mutKey = mutValMutCopy(doc, key)
                let origVal = mutObjGetn(origObj, key.str, key.len)
                let mergedVal = mutMergePatch(doc, origVal, patchVal)
                if !mutObjAdd(builder, mutKey, mergedVal) { return nil }
            }
            idx &+= 1
            key = patchVal.next
        }
    }

    return builder
}
