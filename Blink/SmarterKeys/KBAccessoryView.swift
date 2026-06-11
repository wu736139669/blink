////////////////////////////////////////////////////////////////////////////////
//
// B L I N K
//
// Copyright (C) 2016-2019 Blink Mobile Shell Project
//
// This file is part of Blink.
//
// Blink is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Blink is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with Blink. If not, see <http://www.gnu.org/licenses/>.
//
// In addition, Blink is also subject to certain additional terms under
// GNU GPL version 3 section 7.
//
// You should have received a copy of these additional terms immediately
// following the terms and conditions of the GNU General Public License
// which accompanied the Blink Source Code. If not, see
// <http://www.github.com/blinksh/blink>.
//
////////////////////////////////////////////////////////////////////////////////

import UIKit
import SwiftUI

enum TerminalAccessoryAction {
  case insertText(String)
  case hex(String)
  case keyPress(keyCode: KeyCode, text: String, modifiers: UIKeyModifierFlags)
  case modifierFlagsChanged(UIKeyModifierFlags)
  case paste
  case dismissKeyboard
  case showTools
}

class KBAccessoryView: UIInputView {
  private let _kbView: KBView
  private var _glassEffectView: UIVisualEffectView?
  private var _suggestionBar: UIView?
  private var _suggestionHost: UIHostingController<TerminalControlPanelView>?
  private var _suggestionBarHeightConstraint: NSLayoutConstraint?
  var onSuggestionTapped: ((String) -> Void)?
  var onTerminalAction: ((TerminalAccessoryAction) -> Void)?
  var onDismissKeyboard: (() -> Void)?
  var suggestionModel: SuggestionModel? {
    didSet { _updateSuggestionBar() }
  }

  init(kbView: KBView) {
    _kbView = kbView
    super.init(frame: .zero, inputViewStyle: .keyboard)
    translatesAutoresizingMaskIntoConstraints = false
    allowsSelfSizing = true

    self.frame.size.height = 48

    if #available(iOS 26.0, *) {
      _setupGlassMaterialEffect()
    }
  }

  required init?(coder: NSCoder) {
    return nil
  }

  private func _updateSuggestionBar() {
    _suggestionBar?.removeFromSuperview()
    _suggestionHost = nil
    _suggestionBarHeightConstraint = nil
    guard let model = suggestionModel else { return }
    let bar = TerminalControlPanelView(
      model: model,
      onAction: { [weak self] action in self?._handleTerminalAction(action) },
      onDismissKeyboard: { [weak self] in self?.onDismissKeyboard?() }
    )
    let host = UIHostingController(rootView: bar)
    host.view.backgroundColor = .clear
    host.view.translatesAutoresizingMaskIntoConstraints = false
    _suggestionHost = host
    let container = _glassEffectView?.contentView ?? self
    container.insertSubview(host.view, at: 0)
    _suggestionBar = host.view
    let heightConstraint = host.view.heightAnchor.constraint(equalToConstant: model.panelHeight)
    _suggestionBarHeightConstraint = heightConstraint
    NSLayoutConstraint.activate([
      host.view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      host.view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      host.view.topAnchor.constraint(equalTo: container.topAnchor),
      heightConstraint,
    ])
    invalidateIntrinsicContentSize()
  }

  private func _handleTerminalAction(_ action: TerminalAccessoryAction) {
    switch action {
    case .insertText(let text):
      onSuggestionTapped?(text)
    case .dismissKeyboard:
      onDismissKeyboard?()
    default:
      onTerminalAction?(action)
    }
  }

  func resetTerminalControlState() {
    suggestionModel?.resetModifierActions().forEach { _handleTerminalAction($0) }
  }

  override var intrinsicContentSize: CGSize {
    let panelHeight = suggestionModel?.panelHeight ?? 0
    return CGSize(width: -1, height: panelHeight)
  }
  
  @available(iOS 26.0, *)
  private func _createGlassEffect() -> UIGlassEffect {
    let glassEffect = UIGlassEffect()
    glassEffect.isInteractive = true
    
    glassEffect.tintColor = .systemFill
    
    return glassEffect
  }
  
//  Commented because I think we can go with a general system setting for now.
//  Update effect based on keyboard settings.
//  @available(iOS 26.0, *)
//  private func _setupKeyboardStyle() {
//    guard let glassEffectView = _glassEffectView else { return }
//    
//    let glassEffect = _createGlassEffect()
//    
//
//    UIView.animate {
//      glassEffectView.effect = glassEffect
//    }
//  }
//  
//  private func _setupNotificationObserver() {
//    NotificationCenter.default.addObserver(
//      self,
//      selector: #selector(_keyboardStyleDidChange),
//      name: NSNotification.Name(rawValue: BKAppearanceChanged),
//      object: nil
//    )
//  }
//  
//  @objc private func _keyboardStyleDidChange() {
//    if #available(iOS 26.0, *) {
//      _setupKeyboardStyle()
//    }
//  }
  
  @available(iOS 26.0, *)
  private func _setupGlassMaterialEffect() {
    let glassEffectView = UIVisualEffectView()
    glassEffectView.translatesAutoresizingMaskIntoConstraints = false
    _glassEffectView = glassEffectView
    
    let glassEffect = _createGlassEffect()
    
    addSubview(glassEffectView)
    
    NSLayoutConstraint.activate([
      glassEffectView.leadingAnchor.constraint(equalTo: leadingAnchor),
      glassEffectView.trailingAnchor.constraint(equalTo: trailingAnchor),
      glassEffectView.topAnchor.constraint(equalTo: topAnchor),
      glassEffectView.bottomAnchor.constraint(equalTo: bottomAnchor)
    ])
    
    UIView.animate {
      glassEffectView.cornerConfiguration = .capsule(maximumRadius: 16)
      glassEffectView.effect = glassEffect
    }
  }
}

extension KBAccessoryView: UIInputViewAudioFeedback {
  var enableInputClicksWhenVisible: Bool {
    return !BKUserConfigurationManager.userSettingsValue(forKey: BKUserConfigMuteSmartKeysPlaySound)
  }
}

// MARK: - Terminal Control Panel

private struct TerminalControlPanelView: View {
  @ObservedObject var model: SuggestionModel
  @AppStorage(BlinkAppSkin.storageKey) private var appSkin = BlinkAppSkin.system.rawValue
  var onAction: ((TerminalAccessoryAction) -> Void)?
  var onDismissKeyboard: (() -> Void)?

  private var isPixel: Bool {
    BlinkAppSkin(rawValue: appSkin)?.isPixel == true
  }

  var body: some View {
    HStack(spacing: 8) {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          ForEach(model.quickItems) { item in
            TerminalControlButton(
              item: item,
              isActive: model.isActive(item),
              fillsWidth: false,
              isPixel: isPixel,
              action: { _perform(item) }
            )
          }
        }
        .padding(.trailing, 2)
      }

      Button(action: { onAction?(.showTools) }) {
        Image(systemName: "slider.horizontal.3")
          .font(.system(size: 16, weight: .semibold))
          .frame(width: 38, height: 34)
      }
      .buttonStyle(TerminalControlButtonStyle(isProminent: true, isPixel: isPixel))
      .accessibilityLabel("Tools")

      Button(action: { onDismissKeyboard?() }) {
        Image(systemName: "keyboard.chevron.compact.down")
          .font(.system(size: 16, weight: .semibold))
          .frame(width: 38, height: 34)
      }
      .buttonStyle(TerminalControlButtonStyle(isPixel: isPixel))
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .frame(height: model.panelHeight)
    .background(isPixel ? PixelSkin.panelColor.opacity(0.96) : Color(.secondarySystemBackground).opacity(0.92))
    .overlay(alignment: .top) {
      Rectangle()
        .fill(isPixel ? PixelSkin.borderColor : Color.clear)
        .frame(height: 1)
    }
  }

  private func _perform(_ item: SuggestionItem) {
    for action in model.actions(for: item) {
      onAction?(action)
    }
  }
}

private struct TerminalControlButton: View {
  let item: SuggestionItem
  let isActive: Bool
  let fillsWidth: Bool
  let isPixel: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 5) {
        if let icon = item.icon {
          Image(systemName: icon)
            .font(.system(size: item.isCompact ? 12 : 13, weight: .semibold))
        }
        if !item.label.isEmpty {
          Text(item.label)
            .font(.system(size: item.isCompact ? 13 : 14, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.72)
        }
      }
      .frame(minWidth: item.isCompact ? 38 : 58)
      .frame(maxWidth: fillsWidth ? .infinity : nil)
      .frame(height: item.isCompact ? 32 : 38)
      .padding(.horizontal, item.isCompact ? 7 : 10)
    }
    .buttonStyle(TerminalControlButtonStyle(isActive: isActive, isProminent: item.isProminent, isPixel: isPixel))
  }
}

private struct TerminalControlButtonStyle: ButtonStyle {
  var isActive: Bool = false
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
          .stroke(_borderColor, lineWidth: isPixel || isActive ? 1 : 0)
      )
      .opacity(configuration.isPressed ? 0.72 : 1)
  }

  private var _foregroundColor: Color {
    if isPixel {
      if isActive || isProminent { return PixelSkin.accentColor }
      return PixelSkin.textColor
    }
    if isActive || isProminent {
      return Color(uiColor: UIColor.blinkTint)
    }
    return Color(.label).opacity(0.72)
  }

  private var _borderColor: Color {
    if isPixel {
      return isActive || isProminent ? PixelSkin.accentColor.opacity(0.7) : PixelSkin.borderColor
    }
    return Color(uiColor: UIColor.blinkTint).opacity(isActive ? 0.5 : 0)
  }

  private func _backgroundColor(_ isPressed: Bool) -> Color {
    if isPixel {
      if isActive || isProminent {
        return PixelSkin.accentColor.opacity(isPressed ? 0.18 : 0.10)
      }
      return PixelSkin.elevatedColor.opacity(isPressed ? 0.86 : 0.62)
    }
    if isActive {
      return Color(uiColor: UIColor.blinkTint).opacity(isPressed ? 0.18 : 0.10)
    }
    if isProminent {
      return Color(uiColor: UIColor.blinkTint).opacity(isPressed ? 0.12 : 0.06)
    }
    return Color(.tertiarySystemFill).opacity(isPressed ? 0.52 : 0.18)
  }
}

struct SuggestionItem: Identifiable {
  let id: String
  let label: String
  let icon: String?
  let action: SuggestionAction
  let isCompact: Bool
  let isProminent: Bool

  init(
    id: String? = nil,
    label: String,
    icon: String? = nil,
    action: SuggestionAction,
    isCompact: Bool = false,
    isProminent: Bool = false
  ) {
    self.id = id ?? label
    self.label = label
    self.icon = icon
    self.action = action
    self.isCompact = isCompact
    self.isProminent = isProminent
  }
}

enum SuggestionAction {
  case text(String)
  case key(KeyCode, String, UIKeyModifierFlags)
  case controlHex(String)
  case modifier(UIKeyModifierFlags)
  case paste
  case showTools

  static func press(_ keyCode: KeyCode, _ text: String, modifiers: UIKeyModifierFlags = []) -> Self {
    .key(keyCode, text, modifiers)
  }
}

class SuggestionModel: ObservableObject {
  @Published var quickItems: [SuggestionItem] = []
  @Published private var activeModifiers: UIKeyModifierFlags = []

  var panelHeight: CGFloat {
    48
  }

  init() { refresh() }

  func refresh() {
    quickItems = [
      SuggestionItem(label: "esc", action: .press(.escape, "Escape"), isCompact: true),
      SuggestionItem(label: "tab", action: .press(.tab, "Tab"), isCompact: true),
      SuggestionItem(label: "ctrl", action: .modifier(.control), isCompact: true),
      SuggestionItem(label: "alt", action: .modifier(.alternate), isCompact: true),
      SuggestionItem(id: "left", label: "", icon: "arrowtriangle.left.fill", action: .press(.left, "ArrowLeft"), isCompact: true),
      SuggestionItem(id: "up", label: "", icon: "arrowtriangle.up.fill", action: .press(.up, "ArrowUp"), isCompact: true),
      SuggestionItem(id: "down", label: "", icon: "arrowtriangle.down.fill", action: .press(.down, "ArrowDown"), isCompact: true),
      SuggestionItem(id: "right", label: "", icon: "arrowtriangle.right.fill", action: .press(.right, "ArrowRight"), isCompact: true),
      SuggestionItem(label: "^C", action: .controlHex("03"), isCompact: true, isProminent: true),
      SuggestionItem(label: "paste", action: .paste, isCompact: true),
    ]
  }

  func actions(for item: SuggestionItem) -> [TerminalAccessoryAction] {
    switch item.action {
    case .text(let text):
      return _modifierResetActions() + [.insertText(text)]
    case .controlHex(let hex):
      return _modifierResetActions() + [.hex(hex)]
    case .key(let keyCode, let text, let modifiers):
      let flags = activeModifiers.union(modifiers)
      return [.keyPress(keyCode: keyCode, text: text, modifiers: flags)] + _modifierResetActions()
    case .modifier(let flags):
      var updatedModifiers = activeModifiers
      if updatedModifiers.contains(flags) {
        updatedModifiers.remove(flags)
      } else {
        updatedModifiers.insert(flags)
      }
      activeModifiers = updatedModifiers
      return [.modifierFlagsChanged(activeModifiers)]
    case .paste:
      return _modifierResetActions() + [.paste]
    case .showTools:
      return _modifierResetActions() + [.showTools]
    }
  }

  func isActive(_ item: SuggestionItem) -> Bool {
    switch item.action {
    case .modifier(let flags): return activeModifiers.contains(flags)
    default: return false
    }
  }

  func resetModifierActions() -> [TerminalAccessoryAction] {
    _modifierResetActions()
  }

  private func _modifierResetActions() -> [TerminalAccessoryAction] {
    guard !activeModifiers.isEmpty else { return [] }
    activeModifiers = []
    return [.modifierFlagsChanged([])]
  }
}
