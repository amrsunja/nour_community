import SwiftUI

/// Colours of the app's design system (`UIColorsToken`).
enum WidgetTokens {
  /// `bgPrimary`
  static let bgPrimary = Color(hex: 0x101010)
  /// `bgSurface`
  static let bgSurface = Color(hex: 0x1A1A1A)
  /// `bgPremiumBanner`
  static let bgPremiumBanner = [Color(hex: 0x2C271C), Color(hex: 0x221E15)]
  /// `bgPriYellow`
  static let bgPriYellow = [Color(hex: 0xC59F54), Color(hex: 0xDCB770)]
  /// `textYellow`
  static let textYellow = Color(hex: 0xE8C570)
  /// `textParagraph`
  static let textParagraph = Color.white.opacity(0.6)

  /// Darkens the artwork down to `bgSurface`, as in the mockups.
  static let artworkOverlay = LinearGradient(
    stops: [
      .init(color: bgSurface.opacity(0.1), location: 0),
      .init(color: bgSurface, location: 0.88),
    ],
    startPoint: .top,
    endPoint: .bottom
  )
}

extension Color {
  fileprivate init(hex: UInt32) {
    self.init(
      .sRGB,
      red: Double(hex >> 16 & 0xFF) / 255,
      green: Double(hex >> 8 & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255
    )
  }
}
