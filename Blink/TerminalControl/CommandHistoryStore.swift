import Foundation
import SwiftUI

struct HistoryEntry: Identifiable, Equatable {
  let id = UUID()
  let command: String
  let timestamp: Date
}

class CommandHistoryStore: ObservableObject {
  static let shared = CommandHistoryStore()

  @Published var entries: [HistoryEntry] = []
  private let maxEntries = 100
  private let storageKey = "blink_command_history"

  private init() {
    load()
  }

  func record(_ command: String) {
    let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    if let first = entries.first, first.command == trimmed { return }
    entries.insert(HistoryEntry(command: trimmed, timestamp: Date()), at: 0)
    if entries.count > maxEntries {
      entries = Array(entries.prefix(maxEntries))
    }
    save()
  }

  func clear() {
    entries.removeAll()
    save()
  }

  private func save() {
    let data = entries.map { ["cmd": $0.command, "ts": $0.timestamp.timeIntervalSince1970] }
    UserDefaults.standard.set(data, forKey: storageKey)
  }

  private func load() {
    guard let data = UserDefaults.standard.array(forKey: storageKey) as? [[String: Any]] else { return }
    entries = data.compactMap { dict in
      guard let cmd = dict["cmd"] as? String, let ts = dict["ts"] as? TimeInterval else { return nil }
      return HistoryEntry(command: cmd, timestamp: Date(timeIntervalSince1970: ts))
    }
  }
}
