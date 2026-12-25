import AppKit
import SwiftUI
import EdgeHUDCore

extension Color {
    init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

enum AppAssetLoader {
    private static let resourceBundle: Bundle = {
        // When packaged inside .app/Contents/Resources/EdgeAISubHUD_EdgeAISubHUD.bundle
        if let resURL = Bundle.main.resourceURL {
            let nested = resURL.appendingPathComponent("EdgeAISubHUD_EdgeAISubHUD.bundle")
            if let b = Bundle(url: nested) {
                return b
            }
        }
        return Bundle.module
    }()

    static func providerImage(for provider: ProviderKind) -> NSImage? {
        let name: String?
        switch provider {
        case .antigravity: name = "antigravity"
        case .openai: name = "openai"
        case .anthropic: name = "anthropic"
        case .cursor: name = "cursor"
        case .gemini: name = "gemini"
        case .perplexity: name = "perplexity"
        case .copilot: name = "copilot"
        case .xai: name = "xai"
        case .openrouter: name = "openrouter"
        case .deepseek: name = "deepseek"
        case .custom: name = nil
        }
        guard let name else { return nil }

        if let url = resourceBundle.url(forResource: name, withExtension: "png", subdirectory: "logos")
            ?? resourceBundle.url(forResource: name, withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        return nil
    }

    static func appDockIcon() -> NSImage? {
        if let url = resourceBundle.url(forResource: "AppIcon", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        return nil
    }
}

/// Renders bundled authentic AI provider PNG logos (with dark circular badge support where needed).
struct ProviderGlyph: View {
    let provider: ProviderKind
    var size: CGFloat = 20

    var body: some View {
        if let nsImage = AppAssetLoader.providerImage(for: provider) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            Image(systemName: "cpu")
                .font(.system(size: size * 0.85, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
        }
    }
}
