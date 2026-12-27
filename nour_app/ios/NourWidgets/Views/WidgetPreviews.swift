#if DEBUG
  import SwiftUI
  import WidgetKit

  /// Xcode previews of the five prayers and of the two state views.
  struct PrayerWidgetPreviews: PreviewProvider {
    static let slots: [WidgetSnapshot.Prayer.Slot] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    static func entry(_ slot: WidgetSnapshot.Prayer.Slot) -> PrayerEntry {
      let now = Date()
      return PrayerEntry(
        date: now,
        state: .prayer(
          .init(
            slot: slot, name: slot.rawValue.capitalized,
            at: Int64((now.timeIntervalSince1970 + 1332) * 1000),
            label: "21:10", iqama: 10, utcOffsetMin: 0, source: .computed)),
        snapshot: nil)
    }

    static var previews: some View {
      Group {
        ForEach(slots, id: \.self) { slot in
          PrayerWidgetView(entry: entry(slot), size: .small).previewDisplayName(slot.rawValue)
        }
        PrayerWidgetView(entry: .init(date: Date(), state: .locked, snapshot: nil), size: .small)
          .previewDisplayName("Locked (Premium sizes only)")
        PrayerWidgetView(entry: .init(date: Date(), state: .refresh, snapshot: nil), size: .small)
          .previewDisplayName("Refresh")
      }
      .previewContext(WidgetPreviewContext(family: .systemSmall))
    }
  }
#endif
