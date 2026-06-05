import SwiftUI

struct SuggestionBarView: View {
  @ObservedObject var model: SuggestionModel
  var onSelect: ((String) -> Void)?
  var onDismissKeyboard: (() -> Void)?

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 3) {
        Button(action: { onDismissKeyboard?() }) {
          Image(systemName: "keyboard.chevron.compact.down")
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(.secondary)
            .frame(height: 26).padding(.horizontal, 6)
        }
        ForEach(model.items.prefix(16), id: \.label) { item in
          Button {
            onSelect?(item.text)
          } label: {
            HStack(spacing: 3) {
              Image(systemName: item.icon).font(.system(size: 10, weight: .medium))
              Text(item.label).font(.system(size: 12, weight: .medium)).lineLimit(1)
            }
            .padding(.horizontal, 8).frame(height: 22)
            .background(Capsule().fill(Color(.tertiarySystemFill)))
            .foregroundColor(.primary)
          }
        }
      }
      .padding(.horizontal, 10).padding(.vertical, 2)
    }
    .frame(height: 30)
    .background(Color(.systemBackground).opacity(0.03))
  }
}

struct SuggestionItem { let label: String; let icon: String; let text: String }

class SuggestionModel: ObservableObject {
  @Published var items: [SuggestionItem] = []

  init() { refresh() }

  func refresh() {
    var result: [SuggestionItem] = [
      SuggestionItem(label: "Esc", icon: "escape", text: "\u{1B}"),
      SuggestionItem(label: "Tab", icon: "arrow.right.to.line", text: "\t"),
      SuggestionItem(label: "ssh", icon: "terminal", text: "ssh "),
      SuggestionItem(label: "mosh", icon: "antenna.radiowaves.left.and.right", text: "mosh "),
      SuggestionItem(label: "config", icon: "gearshape", text: "config "),
      SuggestionItem(label: "ls", icon: "folder", text: "ls "),
      SuggestionItem(label: "cd", icon: "folder", text: "cd "),
      SuggestionItem(label: "vim", icon: "doc.text", text: "vim "),
      SuggestionItem(label: "cat", icon: "doc.text", text: "cat "),
      SuggestionItem(label: "cp", icon: "folder", text: "cp "),
      SuggestionItem(label: "mv", icon: "folder", text: "mv "),
      SuggestionItem(label: "rm", icon: "folder", text: "rm "),
      SuggestionItem(label: "scp", icon: "arrow.up.arrow.down", text: "scp "),
      SuggestionItem(label: "curl", icon: "globe", text: "curl "),
      SuggestionItem(label: "grep", icon: "magnifyingglass", text: "grep "),
      SuggestionItem(label: "clear", icon: "eraser", text: "clear"),
    ]
    let hosts = (BKHosts.all() as? [BKHosts] ?? []).compactMap { $0.host }
    for h in hosts {
      result.append(SuggestionItem(label: h, icon: "server.rack", text: "ssh \(h)\r"))
    }
    items = result
  }
}
