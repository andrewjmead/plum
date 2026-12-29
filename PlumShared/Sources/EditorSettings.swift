import PlumCore
import SwiftUI

// The settings and platform types the Mac app and the iPhone app share.

#if os(macOS)
import AppKit
public typealias PlatformFont = NSFont
public typealias PlatformFontDescriptor = NSFontDescriptor
public typealias PlatformColor = NSColor
#else
import UIKit
public typealias PlatformFont = UIFont
public typealias PlatformFontDescriptor = UIFontDescriptor
public typealias PlatformColor = UIColor
#endif

extension PlumColor {
    #if os(macOS)
    public var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    public var platformColor: PlatformColor { nsColor }
    #else
    public var platformColor: PlatformColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
    #endif

    public var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

public enum AppearanceMode: String, CaseIterable, Identifiable, Codable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// The size of the note bar and the "..." button.
public enum InterfaceSize: String, CaseIterable, Identifiable, Codable {
    case normal
    case small

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .normal: return "Normal"
        case .small: return "Small"
        }
    }

    /// How large the bar is drawn, as a share of its normal size.
    public var scale: CGFloat {
        switch self {
        case .normal: return 1
        case .small: return 0.85
        }
    }
}

public enum FontChoice: String, CaseIterable, Identifiable, Codable {
    case system
    case rounded
    case mono
    case serif

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System Sans"
        case .rounded: return "Rounded"
        case .mono: return "Monospace"
        case .serif: return "Serif"
        }
    }

    public func font(size: CGFloat, weight: PlatformFont.Weight = .regular, italic: Bool = false) -> PlatformFont {
        let system = PlatformFont.systemFont(ofSize: size, weight: weight)
        let base: PlatformFont
        switch self {
        case .system:
            base = system
        case .rounded:
            base = Self.font(system, in: .rounded) ?? system
        case .mono:
            base = PlatformFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .serif:
            base = Self.font(system, in: .serif) ?? PlatformFont(name: "Georgia", size: size) ?? system
        }

        guard italic else { return base }
        #if os(macOS)
        let italicDesc = base.fontDescriptor.withSymbolicTraits(
            base.fontDescriptor.symbolicTraits.union(.italic)
        )
        return NSFont(descriptor: italicDesc, size: size) ?? NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
        #else
        let traits = base.fontDescriptor.symbolicTraits.union(.traitItalic)
        guard let italicDesc = base.fontDescriptor.withSymbolicTraits(traits) else { return base }
        return UIFont(descriptor: italicDesc, size: size)
        #endif
    }

    /// The system font in another of its designs, at the same size and weight.
    private static func font(_ system: PlatformFont, in design: PlatformFontDescriptor.SystemDesign) -> PlatformFont? {
        guard let descriptor = system.fontDescriptor.withDesign(design) else { return nil }
        return PlatformFont(descriptor: descriptor, size: system.pointSize)
    }
}
