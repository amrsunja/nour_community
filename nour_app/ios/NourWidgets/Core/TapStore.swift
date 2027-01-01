import Foundation

/// Tasbih taps not yet known by the server (§6.4). Written only by native
/// code, in the App Group container: by the widget extension (taps) and by the
/// app (`WidgetsPlugin`, on behalf of Flutter). Two processes: every access
/// holds a file lock, `UserDefaults` can't make a read-then-write safe.
struct TapStore {
  struct Batch: Codable, Equatable {
    let id: String
    let session: String
    let dhikrId: Int
    let day: String
    var count: Int
    /// Being sent: later taps go into a new batch.
    var closed: Bool
  }

  struct Content: Codable, Equatable {
    var batches: [Batch] = []
    /// Dhikr chosen in the widget, for `selectedDay` only.
    var selected: Int?
    var selectedDay: String?
  }

  let folder: URL

  static var shared: TapStore? { WidgetSnapshot.sharedFolder.map(TapStore.init(folder:)) }

  private var file: URL { folder.appendingPathComponent("tasbih_taps.json") }

  func read() -> Content { (try? locked { load() }) ?? Content() }

  /// Reads, changes and writes under one lock. Nothing is written when `body`
  /// throws.
  @discardableResult
  func update<T>(_ body: (inout Content) throws -> T) throws -> T {
    try locked {
      var content = load()
      let result = try body(&content)
      try JSONEncoder().encode(content).write(to: file, options: .atomic)
      return result
    }
  }

  /// Adds one tap to the selected dhikr and moves on at the end of a round.
  /// False when nothing was counted.
  func tap(_ tasbih: WidgetSnapshot.Tasbih, today: LocalDay) throws -> Bool {
    try update { content in
      guard let state = TasbihState(tasbih, taps: content, today: today) else { return false }
      let id = state.selected.item.id
      let next = state.selectedAfterTap
      content.add(session: tasbih.session, dhikrId: id, day: today.text)
      content.selected = next
      content.selectedDay = today.text
      return true
    }
  }

  func selectNext(_ tasbih: WidgetSnapshot.Tasbih, today: LocalDay) throws {
    try update { content in
      guard let state = TasbihState(tasbih, taps: content, today: today) else { return }
      content.selected = state.nextDhikr
      content.selectedDay = today.text
    }
  }

  /// Closes the open batches of `session` and returns all of them, oldest
  /// first. Taps of another session can't be sent any more: erased.
  func close(session: String) throws -> [Batch] {
    try update { content in
      content.batches.removeAll { $0.session != session }
      for index in content.batches.indices { content.batches[index].closed = true }
      return content.batches
    }
  }

  func delete(ids: Set<String>) throws {
    try update { $0.batches.removeAll { ids.contains($0.id) } }
  }

  func clear() throws { try update { $0 = Content() } }

  private func load() -> Content {
    guard let data = try? Data(contentsOf: file) else { return Content() }
    return (try? JSONDecoder().decode(Content.self, from: data)) ?? Content()
  }

  private func locked<T>(_ body: () throws -> T) throws -> T {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    // A file of its own: an atomic write replaces the data file, and a lock on
    // the replaced file would protect nothing.
    let lock = open(folder.appendingPathComponent("tasbih_taps.lock").path, O_CREAT | O_RDWR, 0o600)
    guard lock >= 0 else { throw CocoaError(.fileWriteUnknown) }
    defer { Darwin.close(lock) }
    guard flock(lock, LOCK_EX) == 0 else { throw CocoaError(.fileLocking) }
    defer { flock(lock, LOCK_UN) }
    return try body()
  }
}

extension TapStore.Content {
  /// Batches keep the order of their first tap.
  mutating func add(session: String, dhikrId: Int, day: String) {
    if let index = batches.firstIndex(where: {
      !$0.closed && $0.session == session && $0.dhikrId == dhikrId && $0.day == day
    }) {
      batches[index].count += 1
    } else {
      batches.append(
        .init(
          id: UUID().uuidString.lowercased(), session: session, dhikrId: dhikrId, day: day,
          count: 1, closed: false))
    }
  }
}
