import UIKit
import SwiftUI
import Combine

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
    // Tab 0: Sessions (home — shows active connections list)
    let sessionsVC = UIHostingController(rootView: SessionsTabPage(
      sessions: { [weak self] in self?.spaceController._sessionList() ?? [] },
      onOpenSession: { [weak self] key in self?._openSession(key) },
      onDeleteSession: { [weak self] key in self?._deleteSession(key) },
      onNewSession: { [weak self] in self?._showNewSessionSheet() }
    ))
    let sessionsNav = UINavigationController(rootViewController: sessionsVC)
    sessionsNav.navigationBar.prefersLargeTitles = true
    sessionsNav.tabBarItem = UITabBarItem(title: nil, image: UIImage(systemName: "terminal"), selectedImage: UIImage(systemName: "terminal.fill"))

    // Tab 1: Hosts
    let hostsVC = UIHostingController(rootView: HostsTabPage(
      onConnect: { [weak self] host in self?._connect(host) }
    ))
    let hostsNav = UINavigationController(rootViewController: hostsVC)
    hostsNav.navigationBar.prefersLargeTitles = true
    hostsNav.tabBarItem = UITabBarItem(title: nil, image: UIImage(systemName: "server.rack"), selectedImage: UIImage(systemName: "server.rack"))

    // Tab 2: Settings
    let settingsNav = UINavigationController()
    settingsNav.navigationBar.prefersLargeTitles = true
    let settingsRoot = NavView(navController: settingsNav) { SettingsTabPage() }
    let settingsVC = UIHostingController(rootView: settingsRoot)
    settingsNav.setViewControllers([settingsVC], animated: false)
    settingsNav.tabBarItem = UITabBarItem(title: nil, image: UIImage(systemName: "gearshape"), selectedImage: UIImage(systemName: "gearshape.fill"))

    viewControllers = [sessionsNav, hostsNav, settingsNav]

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
    .navigationTitle(L10n.sessionsTitle)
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
    .navigationTitle(L10n.hosts)
    .searchable(text: $search, prompt: L10n.searchHosts)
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
          if !entitlements.hasActiveSubscriptions() { Button(L10n.getPro){}.buttonStyle(.borderedProminent).controlSize(.small) }
        }
      } header: { Text(L10n.subscription) }
      Section(L10n.appearance) {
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
    .listStyle(.insetGrouped).navigationTitle(L10n.settingsTitle)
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
    }.navigationTitle(L10n.theme)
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
    }.navigationTitle(L10n.font)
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
