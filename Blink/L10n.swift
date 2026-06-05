import Foundation

enum L10n {
  static var lang: String { Locale.current.languageCode ?? "en" }

  // Tab
  static var tabHosts: String { lang.starts(with: "zh") ? "主机" : "Hosts" }
  static var tabSnippets: String { lang.starts(with: "zh") ? "片段" : "Snippets" }
  static var tabSettings: String { lang.starts(with: "zh") ? "设置" : "Settings" }

  // Hosts
  static var hostsTitle: String { lang.starts(with: "zh") ? "Blink Shell" : "Blink Shell" }
  static var noHosts: String { lang.starts(with: "zh") ? "还没有主机" : "No hosts" }
  static var noHostsHint: String { lang.starts(with: "zh") ? "在设置中添加主机，或使用 config 命令" : "Add hosts in Settings or use config command" }
  static var searchHosts: String { lang.starts(with: "zh") ? "搜索主机..." : "Search hosts..." }
  static var openTerminal: String { lang.starts(with: "zh") ? "打开终端" : "Open Terminal" }
  static var addHostsInTerminal: String { lang.starts(with: "zh") ? "也可以在终端中直接添加主机" : "You can also add hosts directly in the terminal" }

  // Snippets
  static var snippetsTitle: String { lang.starts(with: "zh") ? "片段" : "Snippets" }
  static var snippetsComing: String { lang.starts(with: "zh") ? "即将推出" : "Coming soon" }

  // Settings
  static var settingsTitle: String { lang.starts(with: "zh") ? "设置" : "Settings" }
  static var subscription: String { lang.starts(with: "zh") ? "订阅" : "Subscription" }
  static var getPro: String { lang.starts(with: "zh") ? "升级 Pro" : "Get Pro" }
  static var appearance: String { lang.starts(with: "zh") ? "外观" : "Appearance" }
  static var theme: String { lang.starts(with: "zh") ? "主题" : "Theme" }
  static var font: String { lang.starts(with: "zh") ? "字体" : "Font" }
  static var fontSize: String { lang.starts(with: "zh") ? "字号" : "Font Size" }
  static var cursorBlink: String { lang.starts(with: "zh") ? "光标闪烁" : "Cursor Blink" }
  static var boldAsBright: String { lang.starts(with: "zh") ? "粗体高亮" : "Bold as Bright" }
  static var keyboardStyle: String { lang.starts(with: "zh") ? "键盘风格" : "Keyboard Style" }
  static var connection: String { lang.starts(with: "zh") ? "连接" : "Connection" }
  static var keys: String { lang.starts(with: "zh") ? "密钥" : "Keys" }
  static var hosts: String { lang.starts(with: "zh") ? "主机" : "Hosts" }
  static var defaultUser: String { lang.starts(with: "zh") ? "默认用户" : "Default User" }
  static var advanced: String { lang.starts(with: "zh") ? "高级" : "Advanced" }
  static var iCloudSync: String { lang.starts(with: "zh") ? "iCloud 同步" : "iCloud Sync" }
  static var autoLock: String { lang.starts(with: "zh") ? "自动锁定" : "Auto Lock" }
  static var about: String { lang.starts(with: "zh") ? "关于" : "About" }
  static var version: String { lang.starts(with: "zh") ? "版本" : "Version" }
  static var cancel: String { lang.starts(with: "zh") ? "取消" : "Cancel" }
  static var save: String { lang.starts(with: "zh") ? "保存" : "Save" }
  static var done: String { lang.starts(with: "zh") ? "完成" : "Done" }
  static var newHost: String { lang.starts(with: "zh") ? "新主机" : "New Host" }
  static var editHost: String { lang.starts(with: "zh") ? "编辑主机" : "Edit Host" }
  static var alias: String { lang.starts(with: "zh") ? "别名" : "Alias" }
  static var hostname: String { lang.starts(with: "zh") ? "地址" : "Hostname" }
  static var port: String { lang.starts(with: "zh") ? "端口" : "Port" }
  static var user: String { lang.starts(with: "zh") ? "用户" : "User" }

  static var kbLight: String { lang.starts(with: "zh") ? "浅色" : "Light" }
  static var kbDark: String { lang.starts(with: "zh") ? "深色" : "Dark" }
  static var kbSystem: String { lang.starts(with: "zh") ? "跟随系统" : "System" }
}
