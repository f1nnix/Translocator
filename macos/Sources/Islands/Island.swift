// The look, for programs in Swift: SwiftUI, AppKit and UIKit.
// The numbers are in Tokens.swift; what they mean, in the guide.

public enum Island {
    /// A finger, not a pointer: the second value of a pair is taken.
    /// A Mac app made with Catalyst has a pointer.
    #if os(iOS) && !targetEnvironment(macCatalyst)
        public static let touch = true
    #else
        public static let touch = false
    #endif
}
