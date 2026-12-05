import CYYJSON
import CYYJSONControl
import Foundation

private func selected(_ group: String) -> Bool {
    !filter.isEmpty && group.hasPrefix(filter)
}

private func controlRead(_ name: String, _ bytes: [UInt8], budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let (c, s) = race(
            budget: budget,
            {
                let doc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)
                precondition(doc != nil)
                yyjson_doc_free(doc)
            },
            {
                let doc = control_yyjson_read_opts(cptr, raw.count, 0, nil, nil)
                precondition(doc != nil)
                yyjson_doc_free(doc?.assumingMemoryBound(to: yyjson_doc.self))
            }
        )
        line(group, name, raw.count, c, s)
    }
}

private func controlWrite(_ name: String, _ bytes: [UInt8], _ flags: UInt32, budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let first = yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        let second = control_yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        defer {
            yyjson_doc_free(first)
            yyjson_doc_free(second.assumingMemoryBound(to: yyjson_doc.self))
        }
        var outLen = 0
        let (c, s) = race(
            budget: budget,
            {
                var len = 0
                let out = yyjson_write_opts(first, flags, nil, &len, nil)
                precondition(out != nil)
                outLen = len
                free(out)
            },
            {
                var len = 0
                let out = control_yyjson_write_opts(second, flags, nil, &len, nil)
                precondition(out != nil)
                free(out)
            }
        )
        line(group, name, outLen, c, s)
    }
}

private func controlCopy(_ name: String, _ bytes: [UInt8], budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let first = yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        let second = control_yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        defer {
            yyjson_doc_free(first)
            yyjson_doc_free(second.assumingMemoryBound(to: yyjson_doc.self))
        }
        let (c, s) = race(
            budget: budget,
            {
                let copy = yyjson_doc_mut_copy(first, nil)
                precondition(copy != nil)
                yyjson_mut_doc_free(copy)
            },
            {
                let copy = control_yyjson_doc_mut_copy(second, nil)
                precondition(copy != nil)
                control_yyjson_mut_doc_free(copy)
            }
        )
        line(group, name, raw.count, c, s)
    }
}

func runControlBenchmarks(_ datasets: [(String, [UInt8])], budget: Double) {
    let numeric = ["canada.json", "mesh.json", "numbers.json", "marine_ik.json"]
    if selected("control-read") {
        for (name, bytes) in datasets {
            controlRead(name, bytes, budget: budget, group: "control-read")
        }
    }
    if selected("control-read-minified") {
        for (name, bytes) in datasets {
            controlRead(name, minifyWithC(bytes), budget: budget, group: "control-read-minified")
        }
    }
    if selected("control-read-pretty") {
        for (name, bytes) in datasets {
            controlRead(name, prettyWithC(bytes), budget: budget, group: "control-read-pretty")
        }
    }
    if selected("control-write-minify") {
        for (name, bytes) in datasets {
            controlWrite(name, bytes, 0, budget: budget, group: "control-write-minify")
        }
    }
    if selected("control-write-pretty") {
        for (name, bytes) in datasets {
            controlWrite(name, bytes, YYJSON_WRITE_PRETTY, budget: budget, group: "control-write-pretty")
        }
    }
    if selected("control-write-float") {
        for (name, bytes) in datasets where numeric.contains(name) {
            controlWrite(name, bytes, 1 << 27, budget: budget, group: "control-write-float")
        }
    }
    if selected("control-write-escape") {
        for (name, bytes) in datasets {
            controlWrite(name, bytes, YYJSON_WRITE_ESCAPE_UNICODE | YYJSON_WRITE_ESCAPE_SLASHES, budget: budget, group: "control-write-escape")
        }
    }
    if selected("control-imut-mut-copy") {
        for (name, bytes) in datasets {
            controlCopy(name, bytes, budget: budget, group: "control-imut-mut-copy")
        }
    }
}
