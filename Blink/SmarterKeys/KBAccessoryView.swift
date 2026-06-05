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

class KBAccessoryView: UIInputView {
  private let _kbView: KBView
  private var _glassEffectView: UIVisualEffectView?
  private var _suggestionBar: UIView?
  var onSuggestionTapped: ((String) -> Void)?
  var onDismissKeyboard: (() -> Void)?
  var suggestionModel: SuggestionModel? { didSet { _updateSuggestionBar() } }

  init(kbView: KBView) {
    _kbView = kbView
    super.init(frame: .zero, inputViewStyle: .keyboard)
    translatesAutoresizingMaskIntoConstraints = false
    allowsSelfSizing = true

    self.frame.size.height = _kbView.intrinsicContentSize.height

    if #available(iOS 26.0, *) {
      _setupGlassMaterialEffect()
    } else {
      addSubview(_kbView)
    }

    _kbView.translatesAutoresizingMaskIntoConstraints = false
    let margin: CGFloat = 0.0

    if #available(iOS 26.0, *) {
      guard let glassEffectView = _glassEffectView else { return }
      NSLayoutConstraint.activate([
        _kbView.leadingAnchor.constraint(equalTo: glassEffectView.contentView.leadingAnchor, constant: margin),
        _kbView.trailingAnchor.constraint(equalTo: glassEffectView.contentView.trailingAnchor, constant: -margin),
        _kbView.bottomAnchor.constraint(equalTo: glassEffectView.contentView.bottomAnchor)
      ])
    } else {
      NSLayoutConstraint.activate([
        _kbView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: margin),
        _kbView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -margin),
        _kbView.bottomAnchor.constraint(equalTo: bottomAnchor)
      ])
    }
  }

  required init?(coder: NSCoder) {
    return nil
  }

  private func _updateSuggestionBar() {
    _suggestionBar?.removeFromSuperview()
    guard let model = suggestionModel else { return }
    let bar = SuggestionBarView(
      model: model,
      onSelect: { [weak self] t in self?.onSuggestionTapped?(t) },
      onDismissKeyboard: { [weak self] in self?.onDismissKeyboard?() }
    )
    let host = UIHostingController(rootView: bar)
    host.view.backgroundColor = .clear
    host.view.translatesAutoresizingMaskIntoConstraints = false
    let container = _glassEffectView?.contentView ?? self
    container.insertSubview(host.view, at: 0)
    _suggestionBar = host.view
    NSLayoutConstraint.activate([
      host.view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      host.view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      host.view.topAnchor.constraint(equalTo: container.topAnchor),
      host.view.heightAnchor.constraint(equalToConstant: 30),
    ])
    invalidateIntrinsicContentSize()
  }

  override var intrinsicContentSize: CGSize {
    let kh = _kbView.intrinsicContentSize.height
    return _suggestionBar != nil ? CGSize(width: -1, height: kh + 30) : CGSize(width: -1, height: kh)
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

    glassEffectView.contentView.addSubview(_kbView)
    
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

// MARK: - Suggestion Bar

private struct SuggestionBarView: View {
  @ObservedObject var model: SuggestionModel
  var onSelect: ((String) -> Void)?
  var onDismissKeyboard: (() -> Void)?

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 3) {
        Button(action: { onDismissKeyboard?() }) {
          Image(systemName: "keyboard.chevron.compact.down")
            .font(.system(size: 14, weight: .medium)).foregroundColor(.secondary)
            .frame(height: 26).padding(.horizontal, 6)
        }
        ForEach(model.items.prefix(16), id: \.label) { item in
          Button(action: { onSelect?(item.text) }) {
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
    var r: [SuggestionItem] = [
      SuggestionItem(label: "Esc", icon: "escape", text: "\u{1B}"),
      SuggestionItem(label: "Tab", icon: "arrow.right.to.line", text: "\t"),
      SuggestionItem(label: "ssh", icon: "terminal", text: "ssh "),
      SuggestionItem(label: "mosh", icon: "antenna.radiowaves.left.and.right", text: "mosh "),
      SuggestionItem(label: "config", icon: "gearshape", text: "config "),
      SuggestionItem(label: "ls", icon: "folder", text: "ls "),
      SuggestionItem(label: "cd", icon: "folder", text: "cd "),
      SuggestionItem(label: "vim", icon: "doc.text", text: "vim "),
      SuggestionItem(label: "scp", icon: "arrow.up.arrow.down", text: "scp "),
      SuggestionItem(label: "curl", icon: "globe", text: "curl "),
      SuggestionItem(label: "grep", icon: "magnifyingglass", text: "grep "),
      SuggestionItem(label: "clear", icon: "eraser", text: "clear"),
    ]
    for h in (BKHosts.all() as? [BKHosts] ?? []).compactMap({ $0.host }) {
      r.append(SuggestionItem(label: h, icon: "server.rack", text: "ssh \(h)\r"))
    }
    items = r
  }
}
