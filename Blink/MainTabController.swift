import UIKit
import SwiftUI
import Combine
import BlinkSnippets

enum BlinkAppSkin: String, CaseIterable, Identifiable {
  static let storageKey = "blink_app_skin"
  static let didChangeNotification = Notification.Name("BlinkAppSkinDidChange")

  case system
  case pixel

  var id: String { rawValue }

  static var current: BlinkAppSkin {
    BlinkAppSkin(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .system
  }

  var isPixel: Bool { self == .pixel }
}

enum PixelSkin {
  static let background = UIColor(red: 0.929, green: 0.976, blue: 0.973, alpha: 1)
  static let panel = UIColor(red: 0.988, green: 0.996, blue: 1.000, alpha: 1)
  static let elevated = UIColor(red: 0.878, green: 0.949, blue: 1.000, alpha: 1)
  static let text = UIColor(red: 0.067, green: 0.094, blue: 0.157, alpha: 1)
  static let secondaryText = UIColor(red: 0.282, green: 0.337, blue: 0.459, alpha: 1)
  static let accent = UIColor(red: 0.000, green: 0.482, blue: 0.761, alpha: 1)
  static let green = UIColor(red: 0.059, green: 0.537, blue: 0.353, alpha: 1)
  static let yellow = UIColor(red: 0.871, green: 0.541, blue: 0.000, alpha: 1)
  static let border = UIColor(red: 0.000, green: 0.482, blue: 0.761, alpha: 0.34)

  static var backgroundColor: Color { Color(uiColor: background) }
  static var panelColor: Color { Color(uiColor: panel) }
  static var elevatedColor: Color { Color(uiColor: elevated) }
  static var textColor: Color { Color(uiColor: text) }
  static var secondaryTextColor: Color { Color(uiColor: secondaryText) }
  static var accentColor: Color { Color(uiColor: accent) }
  static var borderColor: Color { Color(uiColor: border) }

  static let wallpaperAssetName = "pixel-skin-wallpaper"
  static let stickerAssets = [
    "pixel-sticker-terminal",
    "pixel-sticker-bolt",
    "pixel-sticker-server"
  ]

  static let cornerRadius: CGFloat = 3
}

struct PixelSkinCanvas: View {
  var body: some View {
    GeometryReader { proxy in
      ZStack {
        PixelSkin.backgroundColor
        Image(PixelSkin.wallpaperAssetName)
          .resizable()
          .scaledToFill()
          .frame(width: proxy.size.width, height: proxy.size.height)
          .clipped()
          .opacity(0.34)

        Image(PixelSkin.stickerAssets[0])
          .resizable()
          .scaledToFit()
          .frame(width: 88, height: 88)
          .rotationEffect(.degrees(-8))
          .opacity(0.18)
          .position(x: proxy.size.width - 42, y: 76)

        Image(PixelSkin.stickerAssets[1])
          .resizable()
          .scaledToFit()
          .frame(width: 72, height: 72)
          .rotationEffect(.degrees(10))
          .opacity(0.16)
          .position(x: 42, y: max(proxy.size.height - 104, 120))

        Image(PixelSkin.stickerAssets[2])
          .resizable()
          .scaledToFit()
          .frame(width: 78, height: 78)
          .rotationEffect(.degrees(5))
          .opacity(0.14)
          .position(x: proxy.size.width - 56, y: max(proxy.size.height - 70, 140))
      }
      .ignoresSafeArea()
    }
    .allowsHitTesting(false)
  }
}

private struct AppSkinListChrome: ViewModifier {
  @AppStorage(BlinkAppSkin.storageKey) private var appSkin = BlinkAppSkin.system.rawValue

  private var skin: BlinkAppSkin {
    BlinkAppSkin(rawValue: appSkin) ?? .system
  }

  @ViewBuilder
  func body(content: Content) -> some View {
    if skin.isPixel {
      content
        .scrollContentBackground(.hidden)
        .background(PixelSkinCanvas())
        .tint(PixelSkin.accentColor)
        .preferredColorScheme(.light)
    } else {
      content
    }
  }
}

extension View {
  func appSkinListChrome() -> some View {
    modifier(AppSkinListChrome())
  }

  func appSkinRowBackground() -> some View {
    modifier(AppSkinRowBackground())
  }
}

private struct AppSkinRowBackground: ViewModifier {
  @AppStorage(BlinkAppSkin.storageKey) private var appSkin = BlinkAppSkin.system.rawValue

  private var skin: BlinkAppSkin {
    BlinkAppSkin(rawValue: appSkin) ?? .system
  }

  func body(content: Content) -> some View {
    content
      .listRowBackground(skin.isPixel ? PixelSkin.panelColor : Color(.secondarySystemGroupedBackground))
      .foregroundColor(skin.isPixel ? PixelSkin.textColor : Color.primary)
  }
}

class MainTabController: UITabBarController {

  let spaceController: SpaceController
  private var _restoreTerminalOnForeground = false

  init(spaceController: SpaceController) {
    self.spaceController = spaceController
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    _setup()
    _registerLifecycleObservers()
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  private func _setup() {
    // Tab 0: Sessions (home — shows active connections list)
    let sessionsVC = UIHostingController(rootView: SessionsTabPage(
      sessions: { [weak self] in self?.spaceController._sessionList() ?? [] },
      onOpenSession: { [weak self] key in self?._openSession(key) },
      onDeleteSession: { [weak self] key in self?._deleteSession(key) },
      onNewSession: { [weak self] in self?._showNewSessionSheet() }
    ))
    let sessionsNav = UINavigationController(rootViewController: sessionsVC)
    sessionsNav.navigationBar.prefersLargeTitles = false
    sessionsNav.tabBarItem = UITabBarItem(title: L10n.sessionsTitle, image: UIImage(systemName: "terminal"), selectedImage: UIImage(systemName: "terminal.fill"))

    // Tab 1: Hosts
    let hostsVC = UIHostingController(rootView: HostsTabPage(
      onConnect: { [weak self] host in self?._connect(host) }
    ))
    let hostsNav = UINavigationController(rootViewController: hostsVC)
    hostsNav.navigationBar.prefersLargeTitles = false
    hostsNav.tabBarItem = UITabBarItem(title: L10n.hosts, image: UIImage(systemName: "server.rack"), selectedImage: UIImage(systemName: "server.rack"))

    // Tab 2: Snippets
    let snippetsVC = SnippetsTabController(
      onSendToTerminal: { [weak self] content in self?._sendSnippetToTerminal(content) ?? false }
    )
    let snippetsNav = UINavigationController(rootViewController: snippetsVC)
    snippetsNav.navigationBar.prefersLargeTitles = false
    snippetsNav.tabBarItem = UITabBarItem(title: L10n.snippetsTitle, image: UIImage(systemName: "text.quote"), selectedImage: UIImage(systemName: "text.quote"))

    // Tab 3: Settings
    let settingsNav = UINavigationController()
    settingsNav.navigationBar.prefersLargeTitles = false
    let settingsRoot = NavView(navController: settingsNav) { SettingsTabPage() }
    let settingsVC = UIHostingController(rootView: settingsRoot)
    settingsNav.setViewControllers([settingsVC], animated: false)
    settingsNav.tabBarItem = UITabBarItem(title: L10n.settingsTitle, image: UIImage(systemName: "gearshape"), selectedImage: UIImage(systemName: "gearshape.fill"))

    viewControllers = [sessionsNav, hostsNav, snippetsNav, settingsNav]

    _applySkinAppearance()

    selectedIndex = 0
  }

  private func _registerLifecycleObservers() {
    let nc = NotificationCenter.default
    nc.addObserver(self, selector: #selector(_sceneDidEnterBackground(_:)),
                   name: UIScene.didEnterBackgroundNotification, object: nil)
    nc.addObserver(self, selector: #selector(_sceneDidBecomeActive(_:)),
                   name: UIScene.didActivateNotification, object: nil)
    nc.addObserver(self, selector: #selector(_appSkinDidChange),
                   name: BlinkAppSkin.didChangeNotification, object: nil)
  }

  @objc private func _appSkinDidChange() {
    _applySkinAppearance()
  }

  private func _applySkinAppearance() {
    let skin = BlinkAppSkin.current

    let tabAppearance = UITabBarAppearance()
    tabAppearance.configureWithDefaultBackground()
    tabAppearance.backgroundColor = skin.isPixel ? PixelSkin.background : .white
    tabAppearance.shadowColor = skin.isPixel ? PixelSkin.border : nil

    let normalColor = skin.isPixel ? PixelSkin.secondaryText : UIColor(red: 0.68, green: 0.68, blue: 0.70, alpha: 1)
    let selectedColor = skin.isPixel ? PixelSkin.accent : UIColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1)
    let tabItem = UITabBarItemAppearance()
    tabItem.normal.iconColor = normalColor
    tabItem.normal.titleTextAttributes = [.foregroundColor: normalColor]
    tabItem.selected.iconColor = selectedColor
    tabItem.selected.titleTextAttributes = [.foregroundColor: selectedColor]
    tabAppearance.stackedLayoutAppearance = tabItem
    tabBar.standardAppearance = tabAppearance
    if #available(iOS 15.0, *) { tabBar.scrollEdgeAppearance = tabAppearance }
    tabBar.tintColor = skin.isPixel ? PixelSkin.accent : nil

    let navAppearance = UINavigationBarAppearance()
    navAppearance.configureWithOpaqueBackground()
    navAppearance.backgroundColor = skin.isPixel ? PixelSkin.background : .systemBackground
    navAppearance.shadowColor = skin.isPixel ? PixelSkin.border : nil
    navAppearance.titleTextAttributes = [.foregroundColor: skin.isPixel ? PixelSkin.text : UIColor.label]
    navAppearance.largeTitleTextAttributes = [.foregroundColor: skin.isPixel ? PixelSkin.text : UIColor.label]

    viewControllers?.compactMap { $0 as? UINavigationController }.forEach { nav in
      nav.navigationBar.standardAppearance = navAppearance
      nav.navigationBar.compactAppearance = navAppearance
      nav.navigationBar.scrollEdgeAppearance = navAppearance
      nav.navigationBar.tintColor = skin.isPixel ? PixelSkin.accent : nil
      nav.overrideUserInterfaceStyle = skin.isPixel ? .light : .unspecified
    }
    overrideUserInterfaceStyle = skin.isPixel ? .light : .unspecified
    view.backgroundColor = skin.isPixel ? PixelSkin.background : .systemBackground
  }

  @objc private func _sceneDidEnterBackground(_ notification: Notification) {
    guard let scene = notification.object as? UIWindowScene,
          view.window?.windowScene === scene else {
      return
    }

    _restoreTerminalOnForeground = spaceController.presentingViewController != nil
  }

  @objc private func _sceneDidBecomeActive(_ notification: Notification) {
    guard _restoreTerminalOnForeground,
          let scene = notification.object as? UIWindowScene,
          view.window?.windowScene === scene else {
      return
    }

    _restoreTerminalOnForeground = false
    guard presentedViewController == nil,
          spaceController.presentingViewController == nil,
          spaceController._hasActiveSessions() else {
      return
    }

    _openTerminal()
  }

  private func _showNewSessionSheet() {
    let hosts = (BKHosts.all() as? [BKHosts]) ?? []
    let sheet = UIHostingController(rootView: NewSessionSheet(hosts: hosts, onConnect: { [weak self] host in
      self?.dismiss(animated: true) {
        self?._connect(host)
      }
    }, onManual: { [weak self] cmd in
      let command = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
      self?.dismiss(animated: true) {
        self?._openTerminal(command: command)
      }
    }))
    if let s = sheet.sheetPresentationController {
      s.detents = [UISheetPresentationController.Detent.medium(), UISheetPresentationController.Detent.large()]
      s.prefersGrabberVisible = true
    }
    present(sheet, animated: true)
  }

  private func _openSession(_ key: UUID) {
    if spaceController.presentingViewController == nil {
      spaceController.onDismiss = { [weak self] in self?.dismiss(animated: true) }
      spaceController.modalPresentationStyle = .fullScreen
      present(spaceController, animated: true)
    }
    spaceController.moveToShell(key: key.uuidString)
  }

  private func _deleteSession(_ key: UUID) {
    spaceController._closeSession(key)
  }

  private func _hasActiveSessions() -> Bool { spaceController._hasActiveSessions() }

  private func _connect(_ host: BKHosts) {
    guard let alias = host.host else { return }
    _openTerminal(command: "ssh \(alias)")
  }

  private var _isOpeningTerminal = false

  private func _openTerminal(command: String = "") {
    let normalizedCommand = command.trimmingCharacters(in: .whitespacesAndNewlines)
    if spaceController.presentingViewController != nil {
      if !normalizedCommand.isEmpty { spaceController.runShellSessionIntent(command: normalizedCommand) }
      return
    }
    if _isOpeningTerminal {
      return
    }
    if !normalizedCommand.isEmpty {
      spaceController.runShellSessionIntent(command: normalizedCommand)
    } else if !spaceController._hasActiveSessions() {
      return
    }
    _isOpeningTerminal = true
    spaceController.onDismiss = { [weak self] in self?.dismiss(animated: true) }
    spaceController.modalPresentationStyle = .fullScreen
    present(spaceController, animated: true) { [weak self] in
      self?._isOpeningTerminal = false
    }
  }

  private func _sendSnippetToTerminal(_ content: String) -> Bool {
    let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else {
      return false
    }

    guard spaceController._hasActiveSessions() else {
      UIPasteboard.general.string = content
      return false
    }

    _openTerminal()
    CommandHistoryStore.shared.record(content)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
      self?.spaceController.currentTerm()?.termView.paste(content)
    }
    return true
  }
}

// MARK: - Sessions Tab (Home)

private struct SessionsTabPage: View {
  var sessions: () -> [(key: UUID, title: String, time: Date)]
  var onOpenSession: (UUID) -> Void
  var onDeleteSession: (UUID) -> Void
  var onNewSession: () -> Void
  @State private var list: [(key: UUID, title: String, time: Date)] = []

  var body: some View {
    List {
      if list.isEmpty {
        VStack(spacing: 16) {
          Image(systemName: "terminal").font(.system(size: 48)).foregroundColor(.secondary.opacity(0.4))
          Text(L10n.noSessions).font(.title2.weight(.semibold))
          Text(L10n.noSessionsHint).font(.subheadline).foregroundColor(.secondary)
          Button { onNewSession() } label: {
            Label(L10n.newConnection, systemImage: "plus").frame(maxWidth: 220)
          }.buttonStyle(.borderedProminent).controlSize(.large)
        }.frame(maxWidth: .infinity).padding(.vertical, 40)
      } else {
        Section {
          ForEach(list, id: \.key) { item in
            Button { onOpenSession(item.key) } label: {
              HStack(spacing: 12) {
                ZStack {
                  RoundedRectangle(cornerRadius: 8).fill(Color.green.opacity(0.1)).frame(width: 40, height: 40)
                  Image(systemName: "terminal.fill").font(.system(size: 16)).foregroundColor(.green)
                }
                VStack(alignment: .leading, spacing: 2) {
                  Text(item.title).font(.body.weight(.medium)).foregroundColor(.primary)
                  Text(L10n.created + _timeStr(item.time)).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
              }
            }
            .contextMenu {
              Button(role: .destructive) { onDeleteSession(item.key) } label: {
                Label(L10n.disconnect, systemImage: "xmark.circle")
              }
            }
          }
        }
      }
    }
    .listStyle(.insetGrouped)
    .appSkinListChrome()
    .navigationTitle(L10n.sessionsTitle)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .navigationBarTrailing) {
        Button { onNewSession() } label: { Image(systemName: "plus") }
      }
    }
    .onAppear { list = sessions() }
    .onReceive(NotificationCenter.default.publisher(for: SpaceController.sessionsChangedNotification)) { _ in
      list = sessions()
    }
  }

  private func _timeStr(_ d: Date) -> String {
    let f = RelativeDateTimeFormatter(); f.unitsStyle = .abbreviated
    return f.localizedString(for: d, relativeTo: Date())
  }
}

// MARK: - New Session Sheet

private struct NewSessionSheet: View {
  let hosts: [BKHosts]
  var onConnect: (BKHosts) -> Void
  var onManual: (String) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var search = ""
  @State private var manualCmd = "ssh "

  var body: some View {
    NavigationView {
      List {
        Section(L10n.savedHosts) {
          if filteredHosts.isEmpty {
            Text(search.isEmpty ? L10n.noHosts : L10n.noMatch).foregroundColor(.secondary)
          } else {
            ForEach(filteredHosts, id: \.host) { host in
              Button { onConnect(host) } label: {
                HStack {
                  Image(systemName: "server.rack").frame(width: 24).foregroundColor(.accentColor)
                  VStack(alignment: .leading) {
                    Text(host.host ?? "").font(.body.weight(.medium)).foregroundColor(.primary)
                    if let hn = host.hostName, !hn.isEmpty {
                      Text("\(host.user ?? "root")@\(hn)").font(.caption).foregroundColor(.secondary)
                    }
                  }
                }
              }
            }
          }
        }
        Section(L10n.manualInput) {
          TextField("ssh user@host -p 22", text: $manualCmd)
            .autocorrectionDisabled().keyboardType(.asciiCapable)
          Button { onManual(manualCmd) } label: {
            HStack {
              Image(systemName: "play.circle.fill").foregroundColor(.accentColor)
              Text(L10n.connect).fontWeight(.medium)
            }
          }
          .disabled(manualCmd.trimmingCharacters(in: .whitespaces).isEmpty)
        }
      }
      .listStyle(.insetGrouped)
      .appSkinListChrome()
      .navigationTitle(L10n.newConnection)
      .navigationBarTitleDisplayMode(.inline)
      .searchable(text: $search, prompt: L10n.searchHosts)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button(L10n.cancel) { dismiss() } }
      }
    }
  }

  private var filteredHosts: [BKHosts] {
    let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if q.isEmpty { return hosts }
    return hosts.filter { ($0.host?.lowercased().contains(q) ?? false) || ($0.hostName?.lowercased().contains(q) ?? false) }
  }
}

// MARK: - Snippets Tab

private final class SnippetsTabController: UIViewController {
  private let model: SearchModel?
  private let loadError: Error?
  private let onSendToTerminal: (String) -> Bool

  init(onSendToTerminal: @escaping (String) -> Bool) {
    self.onSendToTerminal = onSendToTerminal
    do {
      let model = try SearchModel()
      self.model = model
      self.loadError = nil
    } catch {
      self.model = nil
      self.loadError = error
    }
    super.init(nibName: nil, bundle: nil)
    title = L10n.snippetsTitle
  }

  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemGroupedBackground

    let child: UIViewController
    if let model {
      model.rootCtrl = self
      child = UIHostingController(rootView: SnippetsTabPage(model: model, onSendToTerminal: onSendToTerminal))
    } else {
      child = UIHostingController(rootView: SnippetsLoadErrorPage(error: loadError))
    }

    addChild(child)
    child.view.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(child.view)
    NSLayoutConstraint.activate([
      child.view.topAnchor.constraint(equalTo: view.topAnchor),
      child.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      child.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
    ])
    child.didMove(toParent: self)
  }
}

private struct SnippetsTabPage: View {
  @ObservedObject var model: SearchModel
  let onSendToTerminal: (String) -> Bool

  @State private var snippets: [Snippet] = []
  @State private var search = ""
  @State private var copiedWithoutSession = false

  var body: some View {
    List {
      if snippets.isEmpty {
        VStack(spacing: 16) {
          Image(systemName: "text.quote").font(.system(size: 48)).foregroundColor(.secondary.opacity(0.4))
          Text(L10n.noSnippets).font(.title2.weight(.semibold))
          Text(L10n.noSnippetsHint).font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
          Button { model.openNewSnippet() } label: {
            Label(L10n.newSnippet, systemImage: "plus").frame(maxWidth: 220)
          }.buttonStyle(.borderedProminent).controlSize(.large)
        }.frame(maxWidth: .infinity).padding(.vertical, 40)
      } else if filteredSnippets.isEmpty {
        Text(L10n.noMatch).foregroundColor(.secondary)
      } else {
        ForEach(filteredSnippets, id: \.id) { snippet in
          SnippetTabRow(
            snippet: snippet,
            onOpen: { open(snippet) },
            onSend: { send(snippet) },
            onCopy: { copy(snippet) }
          )
        }
      }
    }
    .listStyle(.insetGrouped)
    .appSkinListChrome()
    .navigationTitle(L10n.snippetsTitle)
    .navigationBarTitleDisplayMode(.inline)
    .searchable(text: $search, prompt: L10n.searchSnippets)
    .toolbar {
      ToolbarItem(placement: .navigationBarLeading) {
        Button { model.refreshIndex() } label: { Image(systemName: "arrow.clockwise") }
      }
      ToolbarItem(placement: .navigationBarTrailing) {
        Button { model.openNewSnippet() } label: { Image(systemName: "plus") }
      }
    }
    .onAppear { snippets = model.snippetsLocations.indexPublisher.value }
    .onReceive(model.snippetsLocations.indexPublisher) { snippets = $0 }
    .alert(L10n.copiedSnippet, isPresented: $copiedWithoutSession) {
      Button(L10n.done, role: .cancel) {}
    } message: {
      Text(L10n.copiedSnippetHint)
    }
  }

  private var filteredSnippets: [Snippet] {
    let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let sorted = snippets.sorted { $0.fuzzyIndex.localizedCaseInsensitiveCompare($1.fuzzyIndex) == .orderedAscending }
    guard !q.isEmpty else { return sorted }
    return sorted.filter { snippet in
      snippet.fuzzyIndex.lowercased().contains(q) ||
      ((try? snippet.content.lowercased().contains(q)) ?? false)
    }
  }

  private func open(_ snippet: Snippet) {
    model.displayResults = snippets
    model.selectedSnippetIdx = snippets.firstIndex(of: snippet)
    model.editSelectionOrCreate()
  }

  private func send(_ snippet: Snippet) {
    guard let content = try? snippet.content else { return }
    copiedWithoutSession = !onSendToTerminal(content)
  }

  private func copy(_ snippet: Snippet) {
    UIPasteboard.general.string = try? snippet.content
  }
}

private struct SnippetTabRow: View {
  let snippet: Snippet
  let onOpen: () -> Void
  let onSend: () -> Void
  let onCopy: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Button(action: onOpen) {
        HStack(spacing: 12) {
          ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.10)).frame(width: 44, height: 44)
            Image(systemName: "curlybraces").font(.system(size: 18, weight: .semibold)).foregroundColor(.accentColor)
          }
          VStack(alignment: .leading, spacing: 3) {
            Text(snippetTitle)
              .font(.body.weight(.medium))
              .foregroundColor(.primary)
              .lineLimit(1)
            Text(contentPreview)
              .font(.caption.monospaced())
              .foregroundColor(.secondary)
              .lineLimit(2)
          }
          Spacer()
        }
      }
      .buttonStyle(.plain)

      Button(action: onSend) {
        Image(systemName: "paperplane.fill")
          .font(.system(size: 16, weight: .semibold))
          .frame(width: 34, height: 34)
      }
      .buttonStyle(.borderless)
      .accessibilityLabel(L10n.sendToTerminal)
    }
    .padding(.vertical, 4)
    .contextMenu {
      Button(action: onOpen) { Label(L10n.editSnippet, systemImage: "square.and.pencil") }
      Button(action: onSend) { Label(L10n.sendToTerminal, systemImage: "paperplane") }
      Button(action: onCopy) { Label(L10n.copySnippet, systemImage: "doc.on.doc") }
    }
  }

  private var snippetTitle: String {
    snippet.fuzzyIndex
  }

  private var contentPreview: String {
    let content = (try? snippet.content) ?? ""
    let compact = content
      .split(whereSeparator: \.isNewline)
      .map(String.init)
      .joined(separator: "  ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return compact.isEmpty ? L10n.emptySnippet : compact
  }
}

private struct SnippetsLoadErrorPage: View {
  let error: Error?

  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: "exclamationmark.triangle").font(.system(size: 42)).foregroundColor(.orange)
      Text(L10n.snippetsLoadFailed).font(.title3.weight(.semibold))
      Text(error?.localizedDescription ?? "")
        .font(.footnote)
        .foregroundColor(.secondary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(BlinkAppSkin.current.isPixel ? PixelSkin.backgroundColor : Color(.systemGroupedBackground))
  }
}

// MARK: - Hosts Tab

private struct HostsTabPage: View {
  var onConnect: ((BKHosts) -> Void)?
  @State private var hosts: [BKHosts] = []
  @State private var search = ""
  @State private var showAdd = false

  var body: some View {
    List {
      if hosts.isEmpty {
        VStack(spacing: 20) {
          Spacer().frame(height: 20)
          Image(systemName: "server.rack").font(.system(size: 48)).foregroundColor(.secondary.opacity(0.4))
          Text(L10n.noHosts).font(.title2.weight(.semibold))
          Text(L10n.noHostsHint).font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
          Button { showAdd = true } label: {
            Label(L10n.addHost, systemImage: "plus").frame(maxWidth: 220)
          }.buttonStyle(.borderedProminent).controlSize(.large)
        }.frame(maxWidth: .infinity).padding(.vertical, 20)
      } else if filtered.isEmpty {
        Text(L10n.noMatch).foregroundColor(.secondary)
      } else {
        ForEach(filtered, id: \.host) { host in
          Button { onConnect?(host) } label: {
            HStack(spacing: 12) {
              ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.1)).frame(width: 44, height: 44)
                Image(systemName: "server.rack").font(.system(size: 18)).foregroundColor(.accentColor)
              }
              VStack(alignment: .leading, spacing: 2) {
                Text(host.host ?? "").font(.body.weight(.medium)).foregroundColor(.primary)
                Text("\(host.user ?? "root")@\(host.hostName ?? ""):\(host.port ?? 22)").font(.caption).foregroundColor(.secondary)
              }
              Spacer()
              Image(systemName: "play.circle.fill").font(.title3).foregroundColor(.accentColor)
            }.padding(.vertical, 4)
          }
        }
      }
    }
    .listStyle(.insetGrouped)
    .appSkinListChrome()
    .navigationTitle(L10n.hosts)
    .navigationBarTitleDisplayMode(.inline)
    .searchable(text: $search, prompt: L10n.searchHosts)
    .toolbar {
      ToolbarItem(placement: .navigationBarTrailing) {
        Button { showAdd = true } label: { Image(systemName: "plus") }
      }
    }
    .sheet(isPresented: $showAdd) { AddHostSheet { hosts = (BKHosts.all() as? [BKHosts]) ?? [] } }
    .onAppear { hosts = (BKHosts.all() as? [BKHosts]) ?? [] }
  }

  private var filtered: [BKHosts] {
    let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if q.isEmpty { return hosts }
    return hosts.filter { ($0.host?.lowercased().contains(q) ?? false) || ($0.hostName?.lowercased().contains(q) ?? false) }
  }
}

// MARK: - Settings Tab

private struct SettingsTabPage: View {
  @EnvironmentObject var nav: Nav
  @State private var hostsCount = BKHosts.all()?.count ?? 0
  @State private var keysCount = BKPubKey.all().count
  @State private var cursorBlink = true
  @State private var boldAsBright = false
  @State private var kbStyle = BLKDefaults.keyboardStyle()
  @State private var iCloudOn = BKUserConfigurationManager.userSettingsValue(forKey: BKUserConfigiCloud)
  @State private var autoLockOn = BKUserConfigurationManager.userSettingsValue(forKey: BKUserConfigAutoLock)
  @State private var defaultUser = BLKDefaults.defaultUserName() ?? "root"
  @State private var curFontSize = Int(TerminalStyleStore.shared.bridgedFontSize.intValue)
  @AppStorage("blink_app_lang") private var appLang = "auto"
  @AppStorage(BlinkAppSkin.storageKey) private var appSkin = BlinkAppSkin.system.rawValue

  var body: some View {
    List {
      Section {
        LabeledContent {
          Text(UIApplication.blinkShortVersion() ?? "")
            .foregroundColor(.secondary)
        } label: {
          Label(L10n.internalBuild, systemImage: "hammer.fill")
            .foregroundColor(.accentColor)
        }
        Text(L10n.internalBuildHint)
          .font(.footnote)
          .foregroundColor(.secondary)
      }
      Section(L10n.appearance) {
        Picker(L10n.appSkin, selection: $appSkin) {
          Text(L10n.skinSystem).tag(BlinkAppSkin.system.rawValue)
          Text(L10n.skinPixel).tag(BlinkAppSkin.pixel.rawValue)
        }
        .onChange(of: appSkin) { value in
          if value == BlinkAppSkin.pixel.rawValue {
            BLKDefaults.setThemeName("Pixel Grid")
          }
          NotificationCenter.default.post(name: BlinkAppSkin.didChangeNotification, object: nil)
        }
        NavigationLink { ThemePicker() } label: { LabeledContent(L10n.theme, value: BLKDefaults.selectedThemeName() ?? "Default") }
        NavigationLink { FontPicker() } label: { LabeledContent(L10n.font, value: BLKDefaults.selectedFontName() ?? "SF Mono") }
        HStack {
          Text(L10n.fontSize); Spacer()
          Stepper("\(curFontSize)pt", value: $curFontSize, in: 8...24)
            .onChange(of: curFontSize) { v in BLKDefaults.setFontSize(NSNumber(value: v)) }
        }
        Toggle(L10n.cursorBlink, isOn: $cursorBlink)
          .onChange(of: cursorBlink) { v in BLKDefaults.setCursorBlink(v) }
        Toggle(L10n.boldAsBright, isOn: $boldAsBright)
          .onChange(of: boldAsBright) { v in BLKDefaults.setBoldAsBright(v) }
        Picker(L10n.keyboardStyle, selection: $kbStyle) {
          Text(L10n.kbLight).tag(BKKeyboardStyle.light)
          Text(L10n.kbDark).tag(BKKeyboardStyle.dark)
          Text(L10n.kbSystem).tag(BKKeyboardStyle.system)
        }.onChange(of: kbStyle) { v in BLKDefaults.setKeyboardStyle(v) }
      }
      Section(L10n.connection) {
        Button {
          let vc = UIHostingController(rootView: KeyListView().environmentObject(nav)); nav.navController.pushViewController(vc, animated: true)
        } label: { LabeledContent(L10n.keys, value: "\(keysCount)") }
        Button {
          let vc = UIHostingController(rootView: HostListView().environmentObject(nav)); nav.navController.pushViewController(vc, animated: true)
        } label: { LabeledContent(L10n.hosts, value: "\(hostsCount)") }
        HStack {
          Text(L10n.defaultUser); Spacer()
          TextField("root", text: $defaultUser).multilineTextAlignment(.trailing).foregroundColor(.secondary)
            .onChange(of: defaultUser) { v in BLKDefaults.setDefaultUserName(v) }
        }
      }
      Section(L10n.advanced) {
        Picker(L10n.language, selection: $appLang) {
          Text(L10n.langAuto).tag("auto"); Text("中文").tag("zh"); Text("English").tag("en")
        }.onChange(of: appLang) { v in UserDefaults.standard.set(v, forKey: "blink_app_lang") }
        Toggle(L10n.iCloudSync, isOn: $iCloudOn)
          .onChange(of: iCloudOn) { v in BKUserConfigurationManager.setUserSettingsValue(v, forKey: BKUserConfigiCloud) }
        Toggle(L10n.autoLock, isOn: $autoLockOn)
          .onChange(of: autoLockOn) { v in BKUserConfigurationManager.setUserSettingsValue(v, forKey: BKUserConfigAutoLock) }
      }
      Section(L10n.about) { LabeledContent(L10n.version, value: UIApplication.blinkShortVersion() ?? "") }
    }
    .listStyle(.insetGrouped)
    .navigationTitle(L10n.settingsTitle)
    .navigationBarTitleDisplayMode(.inline)
    .appSkinListChrome()
    .onAppear { hostsCount = BKHosts.all()?.count ?? 0; keysCount = BKPubKey.all().count }
  }
}

private struct ThemePicker: View {
  @State private var selected = BLKDefaults.selectedThemeName() ?? "Default"
  var body: some View {
    List((BKTheme.all() as? [BKTheme]) ?? [], id: \.name) { t in
      Button { BLKDefaults.setThemeName(t.name); selected = t.name ?? "" } label: {
        HStack { Text(t.name ?? "").foregroundColor(.primary); Spacer()
          if t.name == selected { Image(systemName: "checkmark").foregroundColor(.accentColor) } }
      }
    }
    .listStyle(.insetGrouped)
    .appSkinListChrome()
    .navigationTitle(L10n.theme)
    .navigationBarTitleDisplayMode(.inline)
  }
}

private struct FontPicker: View {
  @State private var selected = BLKDefaults.selectedFontName() ?? "SF Mono"
  var body: some View {
    List((BKFont.all() as? [BKFont]) ?? [], id: \.name) { f in
      Button { BLKDefaults.setFontName(f.name); selected = f.name ?? "" } label: {
        HStack { Text(f.name ?? "").foregroundColor(.primary); Spacer()
          if f.name == selected { Image(systemName: "checkmark").foregroundColor(.accentColor) } }
      }
    }
    .listStyle(.insetGrouped)
    .appSkinListChrome()
    .navigationTitle(L10n.font)
    .navigationBarTitleDisplayMode(.inline)
  }
}

// MARK: - Add Host Sheet

private struct AddHostSheet: View {
  var onDone: (() -> Void)?
  @Environment(\.dismiss) private var dismiss
  @State private var alias = ""; @State private var hostName = ""; @State private var port = "22"
  @State private var moshPort = ""; @State private var user = "root"

  var body: some View {
    NavigationView {
      Form {
        Section { TextField(L10n.alias, text: $alias).autocorrectionDisabled()
          TextField(L10n.hostname, text: $hostName).autocorrectionDisabled().keyboardType(.URL)
          TextField(L10n.port, text: $port).keyboardType(.numberPad)
          TextField(L10n.user, text: $user).autocorrectionDisabled()
          TextField(L10n.moshPort, text: $moshPort).keyboardType(.numberPad) }
      }
      .navigationTitle(L10n.newHost).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button(L10n.cancel) { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button(L10n.save) { _save() }.disabled(alias.isEmpty || hostName.isEmpty) }
      }
    }
    .appSkinListChrome()
  }

  private func _save() {
    let mp = moshPort.isEmpty ? "" : moshPort
    let _ = BKHosts.saveHost(nil, withNewHost: alias, hostName: hostName, sshPort: port, user: user,
      password: nil, hostKey: "", moshServer: "", moshPredictOverwrite: nil,
      moshExperimentalIP: BKMoshExperimentalIPNone, moshPortRange: mp, startUpCmd: "",
      prediction: BKMoshPredictionAdaptive, proxyCmd: "", proxyJump: "",
      sshConfigAttachment: "", fpDomainsJSON: nil, agentForwardPrompt: BKAgentForwardNo, agentForwardKeys: [])
    onDone?(); dismiss()
  }
}

// MARK: - Localization

private enum L10n {
  static var isZh: Bool {
    let pref = UserDefaults.standard.string(forKey: "blink_app_lang") ?? "auto"
    if pref == "zh" { return true }; if pref == "en" { return false }
    return Locale.current.languageCode?.starts(with: "zh") == true
  }
  static var sessionsTitle: String { isZh ? "会话" : "Sessions" }
  static var noSessions: String { isZh ? "暂无会话" : "No sessions" }
  static var noSessionsHint: String { isZh ? "点击 + 新建连接" : "Tap + to connect" }
  static var created: String { isZh ? "创建于 " : "Created " }
  static var newConnection: String { isZh ? "新建连接" : "New Connection" }
  static var savedHosts: String { isZh ? "已保存的主机" : "Saved Hosts" }
  static var manualInput: String { isZh ? "手动输入" : "Manual Input" }
  static var connect: String { isZh ? "连接" : "Connect" }
  static var noMatch: String { isZh ? "无匹配结果" : "No matches" }
  static var addHost: String { isZh ? "添加主机" : "Add Host" }
  static var langAuto: String { isZh ? "跟随系统" : "Auto" }
  static var language: String { isZh ? "语言" : "Language" }
  static var hostsTitle: String { isZh ? "Blink Shell" : "Blink Shell" }
  static var noHosts: String { isZh ? "还没有主机" : "No hosts" }
  static var noHostsHint: String { isZh ? "在设置中添加主机，或使用 config 命令" : "Add hosts in Settings or use config command" }
  static var searchHosts: String { isZh ? "搜索主机..." : "Search hosts..." }
  static var openTerminal: String { isZh ? "打开终端" : "Open Terminal" }
  static var snippetsTitle: String { isZh ? "片段" : "Snippets" }
  static var snippetsComing: String { isZh ? "即将推出" : "Coming soon" }
  static var noSnippets: String { isZh ? "暂无片段" : "No snippets" }
  static var noSnippetsHint: String { isZh ? "创建常用命令片段，之后可从片段页或终端工具抽屉快速使用" : "Create reusable commands for quick access from this tab or the terminal tool drawer" }
  static var searchSnippets: String { isZh ? "搜索片段..." : "Search snippets..." }
  static var newSnippet: String { isZh ? "新建片段" : "New Snippet" }
  static var editSnippet: String { isZh ? "编辑片段" : "Edit Snippet" }
  static var sendToTerminal: String { isZh ? "发送到终端" : "Send to Terminal" }
  static var copySnippet: String { isZh ? "复制片段" : "Copy Snippet" }
  static var copiedSnippet: String { isZh ? "已复制片段" : "Snippet Copied" }
  static var copiedSnippetHint: String { isZh ? "当前没有活动会话，已先复制到剪贴板。" : "There is no active session, so the snippet was copied to the clipboard." }
  static var emptySnippet: String { isZh ? "空片段" : "Empty snippet" }
  static var snippetsLoadFailed: String { isZh ? "片段加载失败" : "Couldn't Load Snippets" }
  static var settingsTitle: String { isZh ? "设置" : "Settings" }
  static var internalBuild: String { isZh ? "内部版本" : "Internal Build" }
  static var internalBuildHint: String { isZh ? "订阅与 TestFlight 计划入口已关闭，适合内部使用。" : "Subscription and TestFlight plan entry points are disabled for internal use." }
  static var appearance: String { isZh ? "外观" : "Appearance" }
  static var appSkin: String { isZh ? "应用皮肤" : "App Skin" }
  static var skinSystem: String { isZh ? "系统" : "System" }
  static var skinPixel: String { isZh ? "像素" : "Pixel" }
  static var theme: String { isZh ? "主题" : "Theme" }
  static var font: String { isZh ? "字体" : "Font" }
  static var fontSize: String { isZh ? "字号" : "Font Size" }
  static var cursorBlink: String { isZh ? "光标闪烁" : "Cursor Blink" }
  static var boldAsBright: String { isZh ? "粗体高亮" : "Bold as Bright" }
  static var keyboardStyle: String { isZh ? "键盘风格" : "Keyboard Style" }
  static var connection: String { isZh ? "连接" : "Connection" }
  static var keys: String { isZh ? "密钥" : "Keys" }
  static var hosts: String { isZh ? "主机" : "Hosts" }
  static var defaultUser: String { isZh ? "默认用户" : "Default User" }
  static var advanced: String { isZh ? "高级" : "Advanced" }
  static var iCloudSync: String { isZh ? "iCloud 同步" : "iCloud Sync" }
  static var autoLock: String { isZh ? "自动锁定" : "Auto Lock" }
  static var about: String { isZh ? "关于" : "About" }
  static var version: String { isZh ? "版本" : "Version" }
  static var done: String { isZh ? "完成" : "Done" }
  static var cancel: String { isZh ? "取消" : "Cancel" }
  static var save: String { isZh ? "保存" : "Save" }
  static var newHost: String { isZh ? "新主机" : "New Host" }
  static var alias: String { isZh ? "别名" : "Alias" }
  static var hostname: String { isZh ? "地址" : "Hostname" }
  static var port: String { isZh ? "端口" : "Port" }
  static var user: String { isZh ? "用户" : "User" }
  static var disconnect: String { isZh ? "断开会话" : "Disconnect" }
  static var moshPort: String { isZh ? "Mosh 端口" : "Mosh Port" }
  static var kbLight: String { isZh ? "浅色" : "Light" }
  static var kbDark: String { isZh ? "深色" : "Dark" }
  static var kbSystem: String { isZh ? "跟随系统" : "System" }
}
