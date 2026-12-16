//
//  JsonUINumber.swift
//  SwiftJsonUI
//
//  A number written in a layout as a string. One reading for every path that
//  reads a number-typed attribute — the generated AttrCoerce, Dynamic's
//  decoders and the UIKit runtime's SwiftyJSON — and the same one jsonui-cli's
//  codegen and validator (shared/core/numeric_string.rb) and KotlinJsonUI's
//  com.kotlinjsonui.dynamic.JsonUINumber follow; the cases are jsonui-cli's
//  shared/core/numeric_string_vectors.json (copied into the test fixtures).
//
//  A string reads as a number only when the whole of it is a decimal:
//  ^-?[0-9]+(\.[0-9]+)?$. "2", "-3", "007", "1.5" read; " 2 ", "1e3", "NaN",
//  "Infinity", ".5", "1.", "+1", "1.5f", "0x10", "1,5" and "auto" do not (until
//  10.48.0 some of those read through Double(String) with the spaces trimmed).
//

import Foundation

public enum JsonUINumber {

    /// The one pattern a numeric string matches.
    public static let pattern = "^-?[0-9]+(\\.[0-9]+)?$"

    /// The number `string` spells, or nil when it is not a decimal.
    public static func parse(_ string: String) -> Double? {
        guard isDecimal(string) else { return nil }
        return Double(string)
    }

    /// The number `raw` is or spells: a number (not a Bool), or a decimal
    /// string. Anything else is nil.
    public static func of(_ raw: Any?) -> Double? {
        switch raw {
        case let s as String: return parse(s)
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return nil }
            return n.doubleValue
        case let d as Double: return d
        case let i as Int: return Double(i)
        case let f as CGFloat: return Double(f)
        default: return nil
        }
    }

    /// ASCII digits only, so a full-width or other script digit is not one.
    private static func isDecimal(_ s: String) -> Bool {
        var bytes = Array(s.utf8)[...]
        if bytes.first == UInt8(ascii: "-") { bytes = bytes.dropFirst() }
        let digit: (UInt8) -> Bool = { $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") }
        let whole = bytes.prefix(while: digit)
        guard !whole.isEmpty else { return false }
        bytes = bytes.dropFirst(whole.count)
        if bytes.isEmpty { return true }
        guard bytes.first == UInt8(ascii: ".") else { return false }
        bytes = bytes.dropFirst()
        return !bytes.isEmpty && bytes.allSatisfy(digit)
    }
}
