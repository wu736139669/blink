import SwiftUI
import Combine
import BlinkSnippets

enum TerminalToolAction {
  case hex(String)
  case key(KeyCode, UIKeyModifierFlags)
  case text(String)
  case pasteClipboard
  case runCommand(String)
  case showPasteMode
}

enum TerminalToolTab: String, CaseIterable, Identifiable {
  case keys = "Keys"
  case symbols = "Symbols"
  case snippets = "Snippets"
  case history = "History"

  var id: String { rawValue }
}

struct TerminalToolItem: Identifiable {
  let id: String
  let title: String
  let icon: String?
  let action: TerminalToolAction
  let isProminent: Bool

  init(_ title: String, icon: String? = nil, action: TerminalToolAction, isProminent: Bool = false) {
    self.id = title
    self.title = title
    self.icon = icon
    self.action = action
    self.isProminent = isProminent
  }
}

// MARK: - Tool Drawer View

struct TerminalToolDrawerView: View {
  @State private var selectedTab: TerminalToolTab = .keys
  @StateObject private var snippetsVM = ToolSnippetsViewModel()
  @StateObject private var historyStore = CommandHistoryStore.shared
  @AppStorage(BlinkAppSkin.storageKey) private var appSkin = BlinkAppSkin.system.rawValue

  let onAction: (TerminalToolAction) -> Void
  let onClose: () -> Void
  let onKeyboard: () -> Void

  private var isPixel: Bool {
    BlinkAppSkin(rawValue: appSkin)?.isPixel == true
  }

  var body: some View {
    VStack(spacing: 0) {
      // Header
      HStack(spacing: 8) {
        Picker("Mode", selection: $selectedTab) {
          ForEach(TerminalToolTab.allCases) { tab in
            Text(tab.rawValue).tag(tab)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: .infinity)

        Spacer(minLength: 8)

        TerminalToolChromeButton(icon: "keyboard", accessibilityLabel: "Keyboard", action: onKeyboard)
        TerminalToolChromeButton(icon: "xmark", accessibilityLabel: "Close", action: onClose)
      }
      .padding(.horizontal, 12)
      .padding(.top, 10)
      .padding(.bottom, 6)

      // Content
      switch selectedTab {
      case .keys:
        keyGrid
      case .symbols:
        symbolGrid
      case .snippets:
        snippetsTab
      case .history:
        historyTab
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
      if isPixel {
        ZStack {
          PixelSkinCanvas()
          PixelSkin.panelColor.opacity(0.72)
        }
      } else {
        Color.clear.background(.regularMaterial)
      }
    }
    .overlay(alignment: .top) {
      Rectangle()
        .fill(isPixel ? PixelSkin.borderColor : Color(.separator))
        .frame(height: 1)
    }
    .foregroundColor(isPixel ? PixelSkin.textColor : Color.primary)
    .onAppear { snippetsVM.load() }
  }

  // MARK: Key Grid

  private var keyGrid: some View {
    ScrollView(.vertical, showsIndicators: false) {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 8)], spacing: 8) {
        ForEach(Self.keyItems) { item in
          TerminalToolItemButton(item: item) { onAction(item.action) }
        }
      }
      .padding(.horizontal, 12)
      .padding(.bottom, 12)
    }
  }

  // MARK: Symbol Grid

  private var symbolGrid: some View {
    ScrollView(.vertical, showsIndicators: false) {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 8)], spacing: 8) {
        ForEach(Self.symbolItems) { item in
          TerminalToolItemButton(item: item) { onAction(item.action) }
        }
      }
      .padding(.horizontal, 12)
      .padding(.bottom, 12)
    }
  }

  // MARK: Snippets Tab

  @State private var snippetSearch = ""

  private var snippetsTab: some View {
    VStack(spacing: 0) {
      HStack {
        Image(systemName: "magnifyingglass")
          .foregroundColor(.secondary)
        TextField("Search snippets...", text: $snippetSearch)
          .textFieldStyle(.plain)
        if !snippetSearch.isEmpty {
          Button { snippetSearch = "" } label: {
            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
          }
        }
      }
      .padding(8)
      .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
      .padding(.horizontal, 12)
      .padding(.bottom, 6)

      if snippetsVM.isLoading {
        Spacer()
        ProgressView().padding(.bottom, 20)
        Spacer()
      } else {
        let results = snippetsVM.filtered(query: snippetSearch)
        if results.isEmpty {
          Spacer()
          Text(snippetSearch.isEmpty ? "No snippets" : "No matches")
            .font(.subheadline).foregroundColor(.secondary)
            .padding(.bottom, 20)
          Spacer()
        } else {
          ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 2) {
              ForEach(results, id: \.id) { snippet in
                let content = (try? snippet.content) ?? ""
                let desc = ((try? snippet.description) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                Button {
                  onAction(.text(content))
                  CommandHistoryStore.shared.record(content)
                } label: {
                  HStack {
                    VStack(alignment: .leading, spacing: 2) {
                      Text(snippet.name)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                      Text(desc)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    }
                    Spacer()
                  }
                  .padding(.horizontal, 12)
                  .padding(.vertical, 6)
                  .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                  Button {
                    onAction(.text(content))
                  } label: {
                    Label("Insert", systemImage: "arrow.turn.down.left")
                  }
                  Button {
                    onAction(.runCommand(content))
                    CommandHistoryStore.shared.record(content)
                  } label: {
                    Label("Run", systemImage: "play")
                  }
                }
                Divider().padding(.leading, 12)
              }
            }
            .padding(.bottom, 12)
          }
        }
      }
    }
  }

  // MARK: History Tab

  @State private var historySearch = ""

  private var historyTab: some View {
    let filtered = historySearch.isEmpty
      ? historyStore.entries
      : historyStore.entries.filter { $0.command.localizedCaseInsensitiveContains(historySearch) }

    return VStack(spacing: 0) {
      HStack {
        Image(systemName: "magnifyingglass").foregroundColor(.secondary)
        TextField("Search history...", text: $historySearch).textFieldStyle(.plain)
        if !historySearch.isEmpty {
          Button { historySearch = "" } label: {
            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
          }
        }
      }
      .padding(8)
      .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
      .padding(.horizontal, 12)
      .padding(.bottom, 6)

      if historyStore.entries.isEmpty {
        Spacer()
        Text("No history yet").font(.subheadline).foregroundColor(.secondary).padding(.bottom, 20)
        Spacer()
      } else if filtered.isEmpty {
        Spacer()
        Text("No matches").font(.subheadline).foregroundColor(.secondary).padding(.bottom, 20)
        Spacer()
      } else {
        ScrollView(.vertical, showsIndicators: false) {
          LazyVStack(spacing: 2) {
            ForEach(filtered) { entry in
              Button {
                onAction(.text(entry.command))
              } label: {
                HStack {
                  VStack(alignment: .leading, spacing: 2) {
                    Text(entry.command)
                      .font(.system(size: 13, weight: .medium, design: .monospaced))
                      .foregroundColor(.primary)
                      .lineLimit(2)
                    Text(entry.timestamp, style: .relative)
                      .font(.system(size: 11))
                      .foregroundColor(.secondary)
                  }
                  Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .contextMenu {
                Button {
                  onAction(.text(entry.command))
                } label: {
                  Label("Insert", systemImage: "arrow.turn.down.left")
                }
                Button {
                  onAction(.runCommand(entry.command))
                } label: {
                  Label("Run", systemImage: "play")
                }
              }
              Divider().padding(.leading, 12)
            }
          }
          .padding(.bottom, 12)
        }
      }
    }
  }

  // MARK: Static Data

  private static let keyItems: [TerminalToolItem] = [
    TerminalToolItem("^C", action: .hex("03"), isProminent: true),
    TerminalToolItem("^D", action: .hex("04")),
    TerminalToolItem("^Z", action: .hex("1A")),
    TerminalToolItem("^L", action: .hex("0C")),
    TerminalToolItem("^A", action: .hex("01")),
    TerminalToolItem("^E", action: .hex("05")),
    TerminalToolItem("^U", action: .hex("15")),
    TerminalToolItem("^K", action: .hex("0B")),
    TerminalToolItem("^W", action: .hex("17")),
    TerminalToolItem("^R", action: .hex("12")),
    TerminalToolItem("Home", action: .key(.home, [])),
    TerminalToolItem("End", action: .key(.end, [])),
    TerminalToolItem("PgUp", action: .key(.pageUp, [])),
    TerminalToolItem("PgDn", action: .key(.pageDown, [])),
    TerminalToolItem("F1", action: .key(.f1, [])),
    TerminalToolItem("F2", action: .key(.f2, [])),
    TerminalToolItem("F3", action: .key(.f3, [])),
    TerminalToolItem("F4", action: .key(.f4, [])),
    TerminalToolItem("F5", action: .key(.f5, [])),
    TerminalToolItem("F6", action: .key(.f6, [])),
    TerminalToolItem("F7", action: .key(.f7, [])),
    TerminalToolItem("F8", action: .key(.f8, [])),
    TerminalToolItem("F9", action: .key(.f9, [])),
    TerminalToolItem("F10", action: .key(.f10, [])),
    TerminalToolItem("F11", action: .key(.f11, [])),
    TerminalToolItem("F12", action: .key(.f12, [])),
    TerminalToolItem("paste", icon: "doc.on.clipboard", action: .pasteClipboard),
    TerminalToolItem("Paste Mode", icon: "rectangle.and.pencil.and.ellipsis", action: .showPasteMode, isProminent: true)
  ]

  private static let symbolItems: [TerminalToolItem] = [
    TerminalToolItem("/", action: .text("/")),
    TerminalToolItem("\\", action: .text("\\")),
    TerminalToolItem("|", action: .text("|")),
    TerminalToolItem("~", action: .text("~")),
    TerminalToolItem("`", action: .text("`")),
    TerminalToolItem("-", action: .text("-")),
    TerminalToolItem("_", action: .text("_")),
    TerminalToolItem("=", action: .text("=")),
    TerminalToolItem("+", action: .text("+")),
    TerminalToolItem(":", action: .text(":")),
    TerminalToolItem(";", action: .text(";")),
    TerminalToolItem("'", action: .text("'")),
    TerminalToolItem("\"", action: .text("\"")),
    TerminalToolItem("!", action: .text("!")),
    TerminalToolItem("?", action: .text("?")),
    TerminalToolItem("*", action: .text("*")),
    TerminalToolItem("$", action: .text("$")),
    TerminalToolItem("#", action: .text("#")),
    TerminalToolItem("%", action: .text("%")),
    TerminalToolItem("^", action: .text("^")),
    TerminalToolItem("&", action: .text("&")),
    TerminalToolItem("<", action: .text("<")),
    TerminalToolItem(">", action: .text(">")),
    TerminalToolItem("(", action: .text("(")),
    TerminalToolItem(")", action: .text(")")),
    TerminalToolItem("[", action: .text("[")),
    TerminalToolItem("]", action: .text("]")),
    TerminalToolItem("{", action: .text("{")),
    TerminalToolItem("}", action: .text("}"))
  ]
}

// MARK: - Snippets View Model

class ToolSnippetsViewModel: ObservableObject {
  @Published var snippets: [Snippet] = []
  @Published var isLoading = true

  private var locations: SnippetsLocations?
  private var cancellables = Set<AnyCancellable>()

  func load() {
    guard locations == nil else { return }
    do {
      let locs = try SnippetsLocations()
      locations = locs
      locs.indexPublisher
        .receive(on: DispatchQueue.main)
        .sink { [weak self] index in
          self?.snippets = index
          self?.isLoading = false
        }
        .store(in: &cancellables)
      locs.refreshIndex()
    } catch {
      isLoading = false
    }
  }

  func filtered(query: String) -> [Snippet] {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if q.isEmpty { return snippets }
    return snippets.filter {
      $0.name.lowercased().contains(q) || ($0.folder + "/" + $0.name).lowercased().contains(q)
    }
  }
}

// MARK: - Subviews

struct TerminalToolChromeButton: View {
  let icon: String
  let accessibilityLabel: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 15, weight: .semibold))
        .frame(width: 36, height: 32)
    }
    .buttonStyle(TerminalToolButtonStyle())
    .accessibilityLabel(accessibilityLabel)
  }
}

struct TerminalToolItemButton: View {
  let item: TerminalToolItem
  let action: () -> Void
  @AppStorage(BlinkAppSkin.storageKey) private var appSkin = BlinkAppSkin.system.rawValue

  private var isPixel: Bool {
    BlinkAppSkin(rawValue: appSkin)?.isPixel == true
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 5) {
        if let icon = item.icon {
          Image(systemName: icon)
            .font(.system(size: 12, weight: .semibold))
        }
        Text(item.title)
          .font(.system(size: 13, weight: .semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.72)
      }
      .frame(maxWidth: .infinity)
      .frame(height: 36)
      .padding(.horizontal, 8)
    }
    .buttonStyle(TerminalToolButtonStyle(isProminent: item.isProminent, isPixel: isPixel))
    .accessibilityLabel(item.title)
  }
}

struct TerminalToolButtonStyle: ButtonStyle {
  var isProminent: Bool = false
  var isPixel: Bool = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundColor(_foregroundColor)
      .background(
        RoundedRectangle(cornerRadius: isPixel ? PixelSkin.cornerRadius : 8, style: .continuous)
          .fill(_backgroundColor(configuration.isPressed))
      )
      .overlay(
        RoundedRectangle(cornerRadius: isPixel ? PixelSkin.cornerRadius : 8, style: .continuous)
          .stroke(isPixel ? PixelSkin.borderColor : Color.clear, lineWidth: isPixel ? 1 : 0)
      )
      .opacity(configuration.isPressed ? 0.72 : 1)
  }

  private var _foregroundColor: Color {
    if isPixel {
      return isProminent ? PixelSkin.accentColor : PixelSkin.textColor
    }
    return isProminent ? Color(uiColor: UIColor.blinkTint) : Color(.label)
  }

  private func _backgroundColor(_ isPressed: Bool) -> Color {
    if isPixel {
      if isProminent {
        return PixelSkin.accentColor.opacity(isPressed ? 0.18 : 0.10)
      }
      return PixelSkin.elevatedColor.opacity(isPressed ? 0.86 : 0.62)
    }
    if isProminent {
      return Color(uiColor: UIColor.blinkTint).opacity(isPressed ? 0.24 : 0.16)
    }
    return Color(.secondarySystemFill).opacity(isPressed ? 0.82 : 1)
  }
}
