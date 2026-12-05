import Testing
import TJSON

func unwrap<Value>(_ value: Value?, sourceLocation: SourceLocation = #_sourceLocation) throws -> Value {
    try #require(value, sourceLocation: sourceLocation)
}

func readUnmanaged(_ text: String) throws -> UnsafeJSONDocument {
    var text = text
    let result = text.withUTF8 { buffer in
        Result { () throws(JSONReadError) in
            try UnsafeJSONDocument.read(UnsafeRawBufferPointer(buffer))
        }
    }
    return try result.get()
}
