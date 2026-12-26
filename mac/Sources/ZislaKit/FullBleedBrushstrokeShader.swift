import Foundation
import SwiftUI

/// Loads the pre-compiled Monet oil-pastel brushstroke Metal shader from ZislaKit's resource bundle.
public enum FullBleedBrushstrokeShader {
    public static let library: ShaderLibrary? = {
        guard let url = Bundle.module.url(forResource: "FullBleedBrushstroke", withExtension: "metallib") else {
            return nil
        }
        return ShaderLibrary(url: url)
    }()

    public static var isAvailable: Bool {
        library != nil
    }
}
