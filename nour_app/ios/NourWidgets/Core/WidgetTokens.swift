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

  /// `bgPriYellow`, first colour: progress in the mockups, and the completed
  /// day of `UIStreakDay` followed by a skipped one.
  static let gold = Color(hex: 0xC59F54)
  /// `pastelGreen`
  static let pastelGreen = Color(hex: 0x00A280)
  /// Completed day of `UIStreakDay`.
  static let dayValidated = Color(hex: 0x135911)
  /// Missed day of `UIStreakDay`.
  static let dayMissed = Color(hex: 0xFF5454)
  /// Highlighted prayer row.
  static let goldRow = Color(hex: 0xE8C570).opacity(0.16)
  static let beadOff = Color(hex: 0x7A5D2A).opacity(0.35)

  /// Background of the Premium widgets, sampled on the mockups.
  static let premiumBackground = LinearGradient(
    stops: [
      .init(color: Color(hex: 0x465642), location: 0),
      .init(color: Color(hex: 0x404F3B), location: 0.15),
      .init(color: Color(hex: 0x2E352A), location: 0.37),
      .init(color: Color(hex: 0x1C1F1A), location: 0.52),
      .init(color: bgPrimary, location: 0.66),
    ],
    startPoint: .top,
    endPoint: .bottom
  )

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
