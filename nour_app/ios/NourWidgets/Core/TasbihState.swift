import Foundation

/// What the tasbih widget shows (§6). Same rules as `TasbihState.kt`, tested
/// with the same cases (`tasbih_cases.json`).
struct TasbihState: Equatable {
  static let maxBeads = 33
  static let visibleRows = 3

  struct Row: Equatable {
    let item: WidgetSnapshot.Tasbih.Item
    /// Taps of the day: server count + pending ones.
    let total: Int

    var completed: Bool { total >= item.target }

    /// Count inside the current round. Only for display, never saved.
    var round: Int { total == 0 ? 0 : (total - 1) % item.target + 1 }

    /// Beads drawn: one per count up to 33, in proportion above.
    var beadCount: Int { min(item.target, TasbihState.maxBeads) }

    /// Lit beads. The last one lights only when the round is full.
    var litBeads: Int {
      if item.target <= TasbihState.maxBeads { return round }
      return round == 0 ? 0 : max(1, round * TasbihState.maxBeads / item.target)
    }

    /// Progress of the first round, full once completed.
    var progress: Double { completed ? 1 : Double(total) / Double(item.target) }
  }

  let rows: [Row]
  let selectedIndex: Int

  var selected: Row { rows[selectedIndex] }

  /// Three rows, always including the selected one.
  var visible: ArraySlice<Row> {
    let count = min(Self.visibleRows, rows.count)
    let start = min(max(selectedIndex - 1, 0), rows.count - count)
    return rows[start..<(start + count)]
  }

  /// Nil without any dhikr.
  init?(_ tasbih: WidgetSnapshot.Tasbih, taps: TapStore.Content, today: LocalDay) {
    guard !tasbih.items.isEmpty else { return nil }
    let date = today.text
    // Counts of another day are over: only the taps of today are left.
    let known = tasbih.date == date
    let pending = taps.batches.filter {
      $0.session == tasbih.session && $0.day == date && !tasbih.appliedBatches.contains($0.id)
    }
    rows = tasbih.items.map { item in
      let extra = pending.reduce(0) { $1.dhikrId == item.id ? $0 + $1.count : $0 }
      return Row(item: item, total: (known ? item.count : 0) + extra)
    }
    let stored = taps.selectedDay == date ? taps.selected : nil
    selectedIndex =
      rows.firstIndex { $0.item.id == stored } ?? rows.firstIndex { !$0.completed } ?? 0
  }

  /// Dhikr selected after one more tap: the same one, or the next incomplete
  /// one when the tap ends a round. When all are complete it stays.
  var selectedAfterTap: Int {
    let total = selected.total + 1
    guard total % selected.item.target == 0 else { return selected.item.id }
    for step in 1..<max(rows.count, 1) {
      let row = rows[(selectedIndex + step) % rows.count]
      if !row.completed { return row.item.id }
    }
    return selected.item.id
  }

  /// The dots button.
  var nextDhikr: Int { rows[(selectedIndex + 1) % rows.count].item.id }
}
