import UIKit
import SwiftUI

class MainTabController: UITabBarController {

  let spaceController: SpaceController
  private func _hasActiveSessions() -> Bool {
    spaceController._hasActiveSessions()
  }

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
      onOpenTerminal: { [weak self] in self?._openTerminal() },
      hasActiveSessions: { [weak self] in self?._hasActiveSessions() ?? false }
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
    let settingsNav = UINavigationController()
    settingsNav.navigationBar.prefersLargeTitles = true
    let settingsRoot = NavView(navController: settingsNav) { SettingsTabPage() }
    let settingsVC = UIHostingController(rootView: settingsRoot)
    settingsNav.setViewControllers([settingsVC], animated: false)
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
    // If terminal is already presented, just add a new connection to it
    if spaceController.presentingViewController != nil {
      if !command.isEmpty {
        spaceController.runShellSessionIntent(command: command)
      }
      return
    }

    // First open: create shell and present
    if !spaceController._hasActiveSessions() && command.isEmpty {
      spaceController.ensureShell()
    } else if !command.isEmpty {
      spaceController.runShellSessionIntent(command: command)
    }

    spaceController.onDismiss = { [weak self] in
      self?.dismiss(animated: true)
    }
    spaceController.modalPresentationStyle = .fullScreen
    present(spaceController, animated: true)
  }
}

// MARK: - Hosts Tab

private struct HostsTabPage: View {
  var onConnect: ((BKHosts) -> Void)?
  var onOpenTerminal: (() -> Void)?
  var hasActiveSessions: (() -> Bool)?
  @State private var hosts: [BKHosts] = []
  @State private var search = ""
  @State private var onlineStatus: [String: Bool] = [:]
  @State private var showAddHost = false

  var body: some View {
    List {
      if hosts.isEmpty {
        VStack(spacing: 20) {
          Spacer().frame(height: 20)
          Image(systemName: "server.rack").font(.system(size: 48)).foregroundColor(.secondary.opacity(0.4))
          Text(L10n.noHosts).font(.title2.weight(.semibold))
          Text(L10n.noHostsHint).font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
          Button { onOpenTerminal?() } label: {
            Label(L10n.openTerminal, systemImage: "terminal").frame(maxWidth: 220)
          }.buttonStyle(.borderedProminent).controlSize(.large)
          Text(L10n.addHostsInTerminal).font(.caption).foregroundColor(.secondary)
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
              Circle()
                .fill((onlineStatus[host.host ?? ""] ?? false) ? Color.green : Color.gray.opacity(0.3))
                .frame(width: 8, height: 8)
              Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
            }.padding(.vertical, 4)
          }
        }
      }
    }
    .listStyle(.insetGrouped)
    .navigationTitle(L10n.hostsTitle)
    .searchable(text: $search, prompt: L10n.searchHosts)
    .toolbar {
      ToolbarItem(placement: .navigationBarTrailing) {
        HStack(spacing: 12) {
          Button { showAddHost = true } label: { Image(systemName: "plus") }
          Button { onOpenTerminal?() } label: {
            ZStack(alignment: .topTrailing) {
              Image(systemName: "terminal")
              if hasActiveSessions?() == true {
                Circle().fill(Color.green).frame(width: 8, height: 8)
                  .offset(x: 6, y: -2)
              }
            }
          }
        }
      }
    }
    .sheet(isPresented: $showAddHost) {
      AddHostSheet {
        hosts = (BKHosts.all() as? [BKHosts]) ?? []
        _checkOnline()
      }
    }
    .onAppear {
      hosts = (BKHosts.all() as? [BKHosts]) ?? []
      _checkOnline()
    }
  }

  private var filtered: [BKHosts] {
    let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if q.isEmpty { return hosts }
    return hosts.filter { ($0.host?.lowercased().contains(q) ?? false) || ($0.hostName?.lowercased().contains(q) ?? false) }
  }

  private func _checkOnline() {
    for host in hosts {
      guard let h = host.hostName, !h.isEmpty else { continue }
      let port = UInt16(truncating: host.port ?? 22)
      _ping(host: h, port: port) { [self] alive in
        DispatchQueue.main.async {
          var s = onlineStatus; s[host.host ?? ""] = alive; onlineStatus = s
        }
      }
    }
  }

  private func _ping(host: String, port: UInt16, completion: @escaping (Bool) -> Void) {
    let conn = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
    conn.stateUpdateHandler = { state in
      switch state {
      case .ready: conn.cancel(); completion(true)
      case .failed, .cancelled: completion(false)
      default: break
      }
    }
    conn.start(queue: .global())
    DispatchQueue.global().asyncAfter(deadline: .now() + 2) { conn.cancel() }
  }
}

// MARK: - Snippets Tab

private struct SnippetsTabPage: View {
  var body: some View {
    List {
      VStack(spacing: 16) {
        Image(systemName: "doc.text").font(.system(size: 48)).foregroundColor(.secondary.opacity(0.4))
        Text(L10n.snippetsTitle).font(.title2.weight(.semibold))
        Text(L10n.snippetsComing).font(.subheadline).foregroundColor(.secondary)
      }.frame(maxWidth: .infinity).padding(.vertical, 40)
    }.listStyle(.insetGrouped).navigationTitle(L10n.snippetsTitle)
  }
}

// MARK: - Settings Tab

private struct SettingsTabPage: View {
  @EnvironmentObject var nav: Nav
  @StateObject private var entitlements = EntitlementsManager.shared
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

  var body: some View {
    List {
      Section {
        HStack {
          Label(entitlements.currentPlanName(), systemImage: "star.fill").foregroundColor(.accentColor)
          Spacer()
          if !entitlements.hasActiveSubscriptions() {
            Button(L10n.getPro){}.buttonStyle(.borderedProminent).controlSize(.small)
          }
        }
      } header: { Text(L10n.subscription) }

      Section(L10n.appearance) {
        NavigationLink { ThemePicker() } label: { LabeledContent(L10n.theme, value: BLKDefaults.selectedThemeName() ?? "Default") }
        NavigationLink { FontPicker() } label: { LabeledContent(L10n.font, value: BLKDefaults.selectedFontName() ?? "SF Mono") }
        HStack {
          Text(L10n.fontSize)
          Spacer()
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
        }
        .onChange(of: kbStyle) { v in BLKDefaults.setKeyboardStyle(v) }
      }

      Section(L10n.connection) {
        Button {
          let vc = UIHostingController(rootView: KeyListView().environmentObject(nav))
          nav.navController.pushViewController(vc, animated: true)
        } label: {
          LabeledContent(L10n.keys, value: "\(keysCount)")
        }
        Button {
          let vc = UIHostingController(rootView: HostListView().environmentObject(nav))
          nav.navController.pushViewController(vc, animated: true)
        } label: {
          LabeledContent(L10n.hosts, value: "\(hostsCount)")
        }
        HStack {
          Text(L10n.defaultUser)
          Spacer()
          TextField("root", text: $defaultUser)
            .multilineTextAlignment(.trailing).foregroundColor(.secondary)
            .onChange(of: defaultUser) { v in BLKDefaults.setDefaultUserName(v) }
        }
      }

      Section(L10n.advanced) {
        Picker(L10n.language, selection: $appLang) {
          Text(L10n.langAuto).tag("auto")
          Text("中文").tag("zh")
          Text("English").tag("en")
        }
        .onChange(of: appLang) { v in UserDefaults.standard.set(v, forKey: "blink_app_lang") }
        Toggle(L10n.iCloudSync, isOn: $iCloudOn)
          .onChange(of: iCloudOn) { v in BKUserConfigurationManager.setUserSettingsValue(v, forKey: BKUserConfigiCloud) }
        Toggle(L10n.autoLock, isOn: $autoLockOn)
          .onChange(of: autoLockOn) { v in BKUserConfigurationManager.setUserSettingsValue(v, forKey: BKUserConfigAutoLock) }
      }

      Section(L10n.about) {
        LabeledContent(L10n.version, value: UIApplication.blinkShortVersion() ?? "")
      }
    }
    .listStyle(.insetGrouped)
    .navigationTitle(L10n.settingsTitle)
    .onAppear { _refresh() }
  }

  private func _refresh() {
    hostsCount = BKHosts.all()?.count ?? 0
    keysCount = BKPubKey.all().count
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

// MARK: - Localization

private enum L10n {
  static var isZh: Bool {
    let pref = UserDefaults.standard.string(forKey: "blink_app_lang") ?? "auto"
    if pref == "zh" { return true }
    if pref == "en" { return false }
    return Locale.current.languageCode?.starts(with: "zh") == true
  }
  static var langAuto: String { isZh ? "跟随系统" : "Auto" }
  static var language: String { isZh ? "语言" : "Language" }
  static let tabHosts: String = { Locale.current.languageCode?.starts(with: "zh") == true ? "主机" : "Hosts" }()
  static let tabSnippets: String = { Locale.current.languageCode?.starts(with: "zh") == true ? "片段" : "Snippets" }()
  static let tabSettings: String = { Locale.current.languageCode?.starts(with: "zh") == true ? "设置" : "Settings" }()
  static var hostsTitle: String { isZh ? "Blink Shell" : "Blink Shell" }
  static var noHosts: String { isZh ? "还没有主机" : "No hosts" }
  static var noHostsHint: String { isZh ? "在设置中添加主机，或使用 config 命令" : "Add hosts in Settings or use config command" }
  static var searchHosts: String { isZh ? "搜索主机..." : "Search hosts..." }
  static var openTerminal: String { isZh ? "打开终端" : "Open Terminal" }
  static var addHostsInTerminal: String { isZh ? "也可以在终端中直接添加主机" : "You can also add hosts directly in the terminal" }
  static var snippetsTitle: String { isZh ? "片段" : "Snippets" }
  static var snippetsComing: String { isZh ? "即将推出" : "Coming soon" }
  static var settingsTitle: String { isZh ? "设置" : "Settings" }
  static var subscription: String { isZh ? "订阅" : "Subscription" }
  static var getPro: String { isZh ? "升级 Pro" : "Get Pro" }
  static var appearance: String { isZh ? "外观" : "Appearance" }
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
  static var kbLight: String { isZh ? "浅色" : "Light" }
  static var kbDark: String { isZh ? "深色" : "Dark" }
  static var kbSystem: String { isZh ? "跟随系统" : "System" }
  static var cancel: String { isZh ? "取消" : "Cancel" }
  static var save: String { isZh ? "保存" : "Save" }
  static var newHost: String { isZh ? "新主机" : "New Host" }
  static var alias: String { isZh ? "别名" : "Alias" }
  static var hostname: String { isZh ? "地址" : "Hostname" }
  static var port: String { isZh ? "端口" : "Port" }
  static var user: String { isZh ? "用户" : "User" }
  static var moshPort: String { isZh ? "Mosh 端口" : "Mosh Port" }
}

// MARK: - Add Host Sheet

private struct AddHostSheet: View {
  var onDone: (() -> Void)?
  @Environment(\.dismiss) private var dismiss
  @State private var alias = ""
  @State private var hostName = ""
  @State private var port = "22"
  @State private var moshPort = ""
  @State private var user = "root"

  var body: some View {
    NavigationView {
      Form {
        Section {
          TextField(L10n.alias, text: $alias).autocorrectionDisabled()
          TextField(L10n.hostname, text: $hostName).autocorrectionDisabled().keyboardType(.URL)
          TextField(L10n.port, text: $port).keyboardType(.numberPad)
          TextField(L10n.user, text: $user).autocorrectionDisabled()
          TextField(L10n.moshPort, text: $moshPort).keyboardType(.numberPad)
        }
      }
      .navigationTitle(L10n.newHost)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button(L10n.cancel) { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button(L10n.save) { _save() }.disabled(alias.isEmpty || hostName.isEmpty) }
      }
    }
  }

  private func _save() {
    let moshRange = moshPort.isEmpty ? "" : moshPort
    let _ = BKHosts.saveHost(nil, withNewHost: alias, hostName: hostName, sshPort: port, user: user,
      password: nil, hostKey: "", moshServer: "", moshPredictOverwrite: nil,
      moshExperimentalIP: BKMoshExperimentalIPNone, moshPortRange: moshRange, startUpCmd: "",
      prediction: BKMoshPredictionAdaptive, proxyCmd: "", proxyJump: "",
      sshConfigAttachment: "", fpDomainsJSON: nil, agentForwardPrompt: BKAgentForwardNo, agentForwardKeys: [])
    onDone?()
    dismiss()
  }
}
