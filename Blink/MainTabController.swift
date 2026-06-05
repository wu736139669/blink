import UIKit
import SwiftUI

class MainTabController: UITabBarController {

  let spaceController: SpaceController

  init(spaceController: SpaceController) {
    self.spaceController = spaceController
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    _setup()
  }

  private func _setup() {
    // Tab 0: Hosts (default home)
    let hostsVC = UIHostingController(rootView: HostsTabPage(
      onConnect: { [weak self] host in self?._connect(host) },
      onOpenTerminal: { [weak self] in self?._openTerminal() }
    ))
    let hostsNav = UINavigationController(rootViewController: hostsVC)
    hostsNav.navigationBar.prefersLargeTitles = true
    hostsNav.tabBarItem = UITabBarItem(title: nil, image: UIImage(systemName: "server.rack"), selectedImage: UIImage(systemName: "server.rack"))

    // Tab 1: Snippets
    let snippetsVC = UIHostingController(rootView: SnippetsTabPage())
    let snippetsNav = UINavigationController(rootViewController: snippetsVC)
    snippetsNav.navigationBar.prefersLargeTitles = true
    snippetsNav.tabBarItem = UITabBarItem(title: nil, image: UIImage(systemName: "doc.text"), selectedImage: UIImage(systemName: "doc.text.fill"))

    // Tab 2: Settings
    let settingsVC = UIHostingController(rootView: SettingsTabPage())
    let settingsNav = UINavigationController(rootViewController: settingsVC)
    settingsNav.navigationBar.prefersLargeTitles = true
    settingsNav.tabBarItem = UITabBarItem(title: nil, image: UIImage(systemName: "gearshape"), selectedImage: UIImage(systemName: "gearshape.fill"))

    viewControllers = [hostsNav, snippetsNav, settingsNav]

    // Style
    let appearance = UITabBarAppearance()
    appearance.configureWithDefaultBackground()
    appearance.backgroundColor = .white
    let item = UITabBarItemAppearance()
    item.normal.iconColor = UIColor(red: 0.68, green: 0.68, blue: 0.70, alpha: 1)
    item.selected.iconColor = UIColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1)
    appearance.stackedLayoutAppearance = item
    tabBar.standardAppearance = appearance
    if #available(iOS 15.0, *) { tabBar.scrollEdgeAppearance = appearance }

    selectedIndex = 0
  }

  private func _connect(_ host: BKHosts) {
    guard let alias = host.host else { return }
    _openTerminal(command: "ssh \(alias)")
  }

  private func _openTerminal(command: String = "") {
    spaceController._closeAllSessions()
    spaceController.runShellSessionIntent(command: command)

    // Add close button to SpaceController
    spaceController.navigationItem.leftBarButtonItem = UIBarButtonItem(
      image: UIImage(systemName: "xmark"),
      style: .done,
      target: self,
      action: #selector(_dismissTerminal)
    )

    let nav = UINavigationController(rootViewController: spaceController)
    nav.modalPresentationStyle = .fullScreen
    let appearance = UINavigationBarAppearance()
    appearance.configureWithDefaultBackground()
    nav.navigationBar.standardAppearance = appearance
    nav.navigationBar.scrollEdgeAppearance = appearance
    nav.navigationBar.tintColor = .systemBlue
    present(nav, animated: true)
  }

  @objc private func _dismissTerminal() {
    dismiss(animated: true)
  }
}

// MARK: - Hosts Tab

private struct HostsTabPage: View {
  var onConnect: ((BKHosts) -> Void)?
  var onOpenTerminal: (() -> Void)?
  @State private var hosts: [BKHosts] = []
  @State private var search = ""

  var body: some View {
    List {
      if hosts.isEmpty {
        VStack(spacing: 20) {
          Spacer().frame(height: 20)
          Image(systemName: "server.rack").font(.system(size: 48)).foregroundColor(.secondary.opacity(0.4))
          Text("No hosts yet").font(.title2.weight(.semibold))
          Text("Add hosts in Settings or use the config command.").font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
          Button { onOpenTerminal?() } label: {
            Label("Open Terminal", systemImage: "terminal").frame(maxWidth: 220)
          }.buttonStyle(.borderedProminent).controlSize(.large)
          Text("You can also add hosts directly in the terminal").font(.caption).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 20)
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
              Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
            }.padding(.vertical, 4)
          }
        }
      }
    }
    .listStyle(.insetGrouped)
    .navigationTitle("Blink Shell")
    .searchable(text: $search, prompt: "Search hosts")
    .toolbar {
      ToolbarItem(placement: .navigationBarTrailing) {
        Button { onOpenTerminal?() } label: {
          Image(systemName: "terminal")
        }
      }
    }
    .onAppear { hosts = (BKHosts.all() as? [BKHosts]) ?? [] }
  }

  private var filtered: [BKHosts] {
    let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if q.isEmpty { return hosts }
    return hosts.filter { ($0.host?.lowercased().contains(q) ?? false) || ($0.hostName?.lowercased().contains(q) ?? false) }
  }
}

// MARK: - Snippets Tab

private struct SnippetsTabPage: View {
  var body: some View {
    List {
      VStack(spacing: 16) {
        Image(systemName: "doc.text").font(.system(size: 48)).foregroundColor(.secondary.opacity(0.4))
        Text("Snippets").font(.title2.weight(.semibold))
        Text("Coming soon").font(.subheadline).foregroundColor(.secondary)
      }.frame(maxWidth: .infinity).padding(.vertical, 40)
    }.listStyle(.insetGrouped).navigationTitle("Snippets")
  }
}

// MARK: - Settings Tab

private struct SettingsTabPage: View {
  @StateObject private var entitlements = EntitlementsManager.shared
  @State private var hostsCount = 0

  var body: some View {
    List {
      Section {
        HStack {
          Label(entitlements.currentPlanName(), systemImage: "star.fill").foregroundColor(.accentColor)
          Spacer()
          if !entitlements.hasActiveSubscriptions() { Button("Get Pro"){}.buttonStyle(.borderedProminent).controlSize(.small) }
        }
      }
      Section("Appearance") {
        NavigationLink { ThemePicker() } label: { LabeledContent("Theme", value: BLKDefaults.selectedThemeName() ?? "Default") }
        NavigationLink { FontPicker() } label: { LabeledContent("Font", value: BLKDefaults.selectedFontName() ?? "SF Mono") }
      }
      Section("Connection") {
        NavigationLink { KeyListView() } label: { LabeledContent("Keys", value: "\(BKPubKey.all().count)") }
        LabeledContent("Hosts", value: "\(hostsCount)")
      }
      Section("About") {
        LabeledContent("Version", value: UIApplication.blinkShortVersion() ?? "")
      }
    }
    .listStyle(.insetGrouped)
    .navigationTitle("Settings")
    .onAppear { hostsCount = BKHosts.all()?.count ?? 0 }
  }
}

private struct ThemePicker: View {
  @State private var selected = BLKDefaults.selectedThemeName() ?? "Default"
  var body: some View {
    List((BKTheme.all() as? [BKTheme]) ?? [], id: \.name) { t in
      Button { BLKDefaults.setThemeName(t.name); selected = t.name ?? "" } label: {
        HStack { Text(t.name ?? "").foregroundColor(.primary); Spacer()
          if t.name == selected { Image(systemName: "checkmark").foregroundColor(.accentColor) }
        }
      }
    }.navigationTitle("Theme")
  }
}

private struct FontPicker: View {
  @State private var selected = BLKDefaults.selectedFontName() ?? "SF Mono"
  var body: some View {
    List((BKFont.all() as? [BKFont]) ?? [], id: \.name) { f in
      Button { BLKDefaults.setFontName(f.name); selected = f.name ?? "" } label: {
        HStack { Text(f.name ?? "").foregroundColor(.primary); Spacer()
          if f.name == selected { Image(systemName: "checkmark").foregroundColor(.accentColor) }
        }
      }
    }.navigationTitle("Font")
  }
}
