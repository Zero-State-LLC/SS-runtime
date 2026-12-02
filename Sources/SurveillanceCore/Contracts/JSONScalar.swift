import CoreFoundation
import Foundation

/// `JSONSerialization` bridges both JSON booleans and numbers to `NSNumber`,
/// so `as? Int` accepts `true` and `as? Bool` accepts `1` on Darwin. The
/// CoreFoundation type ID tells them apart on both Darwin and Linux.
enum JSONScalar {
    static func isBool(_ value: Any?) -> Bool {
        #if canImport(ObjectiveC)
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
        #else
        if let number = value as? NSNumber {
            return CFGetTypeID(unsafeBitCast(number, to: CFTypeRef.self)) == CFBooleanGetTypeID()
        }
        return value is Bool
        #endif
    }

    static func bool(_ value: Any?) -> Bool? {
        #if canImport(ObjectiveC)
        guard isBool(value), let number = value as? NSNumber else { return nil }
        return number.boolValue
        #else
        if let number = value as? NSNumber {
            guard CFGetTypeID(unsafeBitCast(number, to: CFTypeRef.self)) == CFBooleanGetTypeID() else { return nil }
            return number.boolValue
        }
        return value as? Bool
        #endif
    }

    /// Strict integer scalar: rejects JSON booleans, fractional numbers, and overflow.
    static func int(_ value: Any?) -> Int? {
        guard !isBool(value) else { return nil }
        if let exact = value as? Int { return exact }
        guard let number = value as? NSNumber else { return nil }
        return Int(number.stringValue)
    }

    /// Strict 64-bit signed integer scalar: rejects JSON booleans, fractional numbers, and overflow.
    static func int64(_ value: Any?) -> Int64? {
        guard !isBool(value) else { return nil }
        if let exact = value as? Int64 { return exact }
        if let signed = value as? Int { return Int64(signed) }
        guard let number = value as? NSNumber else { return nil }
        return Int64(number.stringValue)
    }

    /// Strict unsigned integer scalar: rejects JSON booleans, negatives, fractional numbers, and overflow.
    static func uint64(_ value: Any?) -> UInt64? {
        guard !isBool(value) else { return nil }
        if let exact = value as? UInt64 { return exact }
        if let signed = value as? Int, signed >= 0 { return UInt64(signed) }
        guard let number = value as? NSNumber else { return nil }
        return UInt64(number.stringValue)
    }

    /// Strict finite double scalar: rejects JSON booleans and NaN/infinite numbers.
    static func double(_ value: Any?) -> Double? {
        guard !isBool(value) else { return nil }
        if let exact = value as? Double, exact.isFinite { return exact }
        if let signed = value as? Int { return Double(signed) }
        guard let number = value as? NSNumber else { return nil }
        let d = number.doubleValue
        return d.isFinite ? d : nil
    }
}
