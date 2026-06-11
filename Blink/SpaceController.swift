//////////////////////////////////////////////////////////////////////////////////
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
@objc protocol CommandsHUDViewDelegate: NSObjectProtocol {
  func currentTerm() -> TermController?
  func spaceController() -> SpaceController?
}


import MBProgressHUD
import SwiftUI


// MARK: UIViewController
class SpaceController: UIViewController {
  
  struct UIState: UserActivityCodable {
    var keys: [UUID] = []
    var currentKey: UUID? = nil
    var bgColor: CodableColor? = nil
    
    static var activityType: String { "space.ctrl.ui.state" }
  }

  final private lazy var _viewportsController = UIPageViewController(
    transitionStyle: .scroll,
    navigationOrientation: .horizontal
  )
  
  var sceneRole: UISceneSession.Role = UISceneSession.Role.windowApplication
  
  private var _viewportsKeys = [UUID]()
  private var _currentKey: UUID? = nil
  
  private var _hud: MBProgressHUD? = nil
  
  private var _overlay = UIView()
  private var _sessionBarHost: UIHostingController<TerminalSessionBarView>? = nil
  private var _spaceControllerAnimating: Bool = false
  var stuckKeyCode: KeyCode? = nil
  
  private var _snippetsVC: SnippetsViewController? = nil
  private var _blinkMenu: BlinkMenu? = nil
  private var _bottomTapAreaView = UIView()
  var onDismiss: (() -> Void)? {
    didSet {
      if isViewLoaded {
        view.setNeedsLayout()
      }
      _updateDismissButton()
    }
  }
  var managedExternally = false
  private var _dismissBtn: UIButton?
  private var _sessionTimes: [UUID: Date] = [:]
  private var _sessionNames: [UUID: String] = [:]
  private let _terminalChromeTopInset: CGFloat = 48
  private let _terminalToolDrawerHeight: CGFloat = 224
  private var _terminalToolDrawerVisible = false
  private var _terminalToolDrawerHost: UIHostingController<TerminalToolDrawerView>?
  private var _terminalToolBottomInset: CGFloat {
    _terminalToolDrawerVisible ? _terminalToolDrawerHeight + 8 : 0
  }
  private var _sessionBarFadeTimer: Timer?
  private var _sessionBarVisible = true

  static let sessionsChangedNotification = NSNotification.Name("BlinkSessionsChanged")

  func _notifySessionsChanged() {
    NotificationCenter.default.post(name: SpaceController.sessionsChangedNotification, object: nil)
  }

  func _sessionList() -> [(key: UUID, title: String, time: Date)] {
    _viewportsKeys.compactMap { key in
      let title: String
      if let _: TermController = SessionRegistry.shared.sessionFromIndexWith(key: key) {
        title = _sessionNames[key] ?? _restoredManagedSessionTitle(for: key) ?? _defaultTitle(key)
      } else if let restoredTitle = _restoredManagedSessionTitle(for: key) {
        title = restoredTitle
      } else {
        return nil
      }
      let time = _sessionTimes[key] ?? Date()
      return (key, title, time)
    }
  }

  private func _defaultTitle(_ key: UUID) -> String {
    guard let ctrl: TermController = SessionRegistry.shared.sessionFromIndexWith(key: key) else { return "blink" }
    return ctrl.title?.isEmpty == false ? ctrl.title! : "blink"
  }

  private func _restoredManagedSessionTitle(for key: UUID) -> String? {
    guard
      let payload = SessionRegistry.shared.archivedPayload(forKey: key) as? MCPSessionPayload,
      let title = payload.managedRestoreTitle
    else {
      return nil
    }

    return title.hasPrefix("ssh ") || title.hasPrefix("mosh ") ? _parseSessionName(title) : title
  }

  func _setSessionName(_ key: UUID, _ name: String) {
    _sessionNames[key] = name
  }

  private func _parseSessionName(_ cmd: String) -> String {
    // Extract host alias from "ssh alias" or "mosh -P 6000 -p 60001 user@host"
    let parts = cmd.split(separator: " ")
    // Skip the command name and flags
    var hostPart: String?
    for p in parts {
      let s = String(p)
      if s.hasPrefix("-") { continue } // skip flags
      if s == "ssh" || s == "mosh" { continue } // skip command name
      hostPart = s; break
    }
    guard let hp = hostPart else { return cmd }
    // Strip user@ prefix
    if let at = hp.firstIndex(of: "@") { return String(hp[hp.index(after: at)...]) }
    return hp
  }

  func _closeAllSessions() {
    hideTerminalTools(animated: false)
    let keys = _viewportsKeys
    for key in keys {
      if let ctrl: TermController = SessionRegistry.shared.sessionFromIndexWith(key: key) {
        ctrl.delegate = nil
        ctrl.terminate()
      }
      SessionRegistry.shared.remove(forKey: key)
    }
    _viewportsKeys.removeAll()
    _currentKey = nil
    _sessionTimes.removeAll()
    _sessionNames.removeAll()
    _notifySessionsChanged()
    _refreshSessionBar()
  }

  func ensureShell() {
    if _viewportsKeys.isEmpty && !managedExternally {
      _newShellAction(animated: false)
    }
  }

  func _hasActiveSessions() -> Bool {
    !_viewportsKeys.isEmpty
  }

  func restoreArchivedManagedSessionsIfNeeded() {
    guard managedExternally, _viewportsKeys.isEmpty else {
      return
    }

    restore(withState: UIState(keys: SessionRegistry.shared.archivedKeys()))
  }

  func _closeSession(_ key: UUID) {
    _closeShell(key: key)
  }

  // Snips Input Mode tracking
  private var _isSnipsInputModeActive: Bool = false {
    didSet {
      guard _isSnipsInputModeActive != oldValue else { return }
      _configureCapabilitiesForSnipsInputMode(_isSnipsInputModeActive)
    }
  }

  var isSnipsInputModeActive: Bool {
    _isSnipsInputModeActive
  }

  // Capability flags - independent state that controls what's allowed
  private var canTerminalBecomeFirstResponder: Bool = true {
    didSet {
      guard canTerminalBecomeFirstResponder != oldValue else { return }
      currentTerm()?.shouldBlockFirstResponder = !canTerminalBecomeFirstResponder
    }
  }

  private var canDisplayHUD: Bool = true {
    didSet {
      guard canDisplayHUD != oldValue else { return }
      if !canDisplayHUD {
        _hud?.hide(animated: false)
      }
    }
  }

  private var canSwitchPages: Bool = true {
    didSet {
      guard canSwitchPages != oldValue else { return }
      _setPageViewControllerScrollEnabled(canSwitchPages)
    }
  }

  // Configure capabilities based on input mode
  private func _configureCapabilitiesForSnipsInputMode(_ active: Bool) {
    canTerminalBecomeFirstResponder = !active
    canDisplayHUD = !active
    canSwitchPages = !active
  }

  private func _setPageViewControllerScrollEnabled(_ enabled: Bool) {
    // Find and enable/disable scroll gesture recognizers
    for view in _viewportsController.view.subviews {
      if let scrollView = view as? UIScrollView {
        scrollView.isScrollEnabled = enabled
      }
    }
  }
  
  var safeFrame: CGRect {
    _overlay.frame
  }

  public override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    
    guard let window = view.window
    else {
      return
    }
    
    _snippetsVC?.view.frame = _overlay.frame
    
    if let menu = _blinkMenu {
      let size = _overlay.frame.size;
      let menuSize = menu.layout(for: size)
      
      menu.frame = CGRect(
        x: size.width * 0.5 - menuSize.width * 0.5,
        y: _overlay.frame.size.height - menuSize.height - 20,
        width: menuSize.width,
        height: menuSize.height
      )
      self.view.bringSubviewToFront(menu)
    }
        
    FaceCamManager.update(in: self)
    PipFaceCamManager.update(in: self)
   
    DispatchQueue.main.async {
      self.forEachActive { t in
        if t.viewIsLoaded && t.view?.superview == nil {
          _ = t.removeFromContainer()
        }
      }
    }
    let windowBounds = window.bounds
    let height: CGFloat = 22
    _bottomTapAreaView.frame = CGRect(x: windowBounds.width * 0.5 - 250, y: windowBounds.height - height, width: 250 * 2, height: height)
//    _bottomTapAreaView.backgroundColor = UIColor.red
    self.view.bringSubviewToFront(_bottomTapAreaView);
    if let toolDrawerView = _terminalToolDrawerHost?.view {
      self.view.bringSubviewToFront(toolDrawerView)
    }
    if let sessionBarView = _sessionBarHost?.view {
      self.view.bringSubviewToFront(sessionBarView)
    }
    _updateDismissButton()
    
  }
  
  private func forEachActive(block:(TermController) -> ()) {
    for key in _viewportsKeys {
      if let ctrl: TermController = SessionRegistry.shared.sessionFromIndexWith(key: key) {
        block(ctrl)
      }
    }
  }

  private func setupOverlayConstraints() {
    // Overlay positioning to wrap safe areas and keyboard.
    let keyboardGuide = view.keyboardLayoutGuide
    
    _overlay.translatesAutoresizingMaskIntoConstraints = false

    NSLayoutConstraint.activate([
      _overlay.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      _overlay.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      _overlay.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      _overlay.bottomAnchor.constraint(equalTo: keyboardGuide.topAnchor)
    ])
  }

  private func setupSessionBar() {
    let host = UIHostingController(rootView: _makeSessionBarView())
    host.view.translatesAutoresizingMaskIntoConstraints = false
    host.view.backgroundColor = .clear
    host.view.isHidden = true
    addChild(host)
    view.addSubview(host.view)
    NSLayoutConstraint.activate([
      host.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
      host.view.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 10),
      host.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -56),
      host.view.heightAnchor.constraint(equalToConstant: 44)
    ])
    host.didMove(toParent: self)
    _sessionBarHost = host
    let tap = UITapGestureRecognizer(target: self, action: #selector(_sessionBarTapped))
    host.view.addGestureRecognizer(tap)
    _refreshSessionBar()
  }

  @objc private func _sessionBarTapped() {
    _revealSessionBar()
  }

  private func _sessionStatus(for key: UUID) -> SessionConnectionStatus {
    guard let ctrl: TermController = SessionRegistry.shared.sessionFromIndexWith(key: key) else {
      return .disconnected
    }
    guard ctrl.termView.rows > 0 || ctrl.termView.cols > 0 else {
      return .connecting
    }
    guard let payload = SessionRegistry.shared.archivedPayload(forKey: key) as? MCPSessionPayload ?? (ctrl.sessionPayload as? MCPSessionPayload) else {
      return .local
    }
    guard let cmd = payload.initialCommand?.trimmingCharacters(in: .whitespacesAndNewlines), !cmd.isEmpty else {
      return .local
    }
    if cmd.hasPrefix("mosh") { return .moshActive }
    if cmd.hasPrefix("ssh") { return .sshConnected }
    return .local
  }

  private func _makeSessionBarView(dimmed: Bool = false) -> TerminalSessionBarView {
    let currentKey = _currentKey
    let items = _sessionList().map {
      TerminalSessionBarItem(key: $0.key, title: $0.title, status: _sessionStatus(for: $0.key), isCurrent: $0.key == currentKey)
    }
    return TerminalSessionBarView(
      items: items,
      dimmed: dimmed,
      onSelect: { [weak self] key in
        self?._revealSessionBar()
        self?._moveToShell(key: key)
      },
      onClose: { [weak self] key in
        self?._closeShell(key: key)
      }
    )
  }

  private func _revealSessionBar() {
    _sessionBarFadeTimer?.invalidate()
    _sessionBarFadeTimer = nil
    guard let host = _sessionBarHost, !_sessionBarVisible else { return }
    _sessionBarVisible = true
    host.rootView = _makeSessionBarView(dimmed: false)
    UIView.animate(withDuration: 0.2) {
      host.view.alpha = 1
    }
    if _viewportsKeys.count == 1 {
      _scheduleSessionBarFade()
    }
  }

  private func _scheduleSessionBarFade() {
    _sessionBarFadeTimer?.invalidate()
    guard _viewportsKeys.count == 1 else { return }
    // Don't auto-fade if current session is disconnected or connecting
    if let key = _currentKey, case .disconnected = _sessionStatus(for: key) { return }
    if let key = _currentKey, case .connecting = _sessionStatus(for: key) { return }
    _sessionBarFadeTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
      guard let self, self._viewportsKeys.count == 1 else { return }
      _sessionBarVisible = false
      guard let host = self._sessionBarHost else { return }
      host.rootView = self._makeSessionBarView(dimmed: true)
      UIView.animate(withDuration: 0.35) {
        host.view.alpha = 0.18
      }
    }
  }

  private func _refreshSessionBar() {
    guard let host = _sessionBarHost else {
      return
    }
    let visible = !_viewportsKeys.isEmpty
    _sessionBarVisible = visible
    host.rootView = _makeSessionBarView(dimmed: false)
    host.view.isHidden = !visible
    host.view.alpha = 1
    _sessionBarFadeTimer?.invalidate()
    _sessionBarFadeTimer = nil
    _updateTerminalChromeInsets()
    if visible && _viewportsKeys.count == 1 {
      _scheduleSessionBarFade()
    }
    if isViewLoaded {
      view.setNeedsLayout()
    }
  }

  private func _updateTerminalChromeInsets() {
    let insets = UIEdgeInsets(top: _terminalChromeTopInset, left: 0, bottom: _terminalToolBottomInset, right: 0)
    forEachActive { term in
      term.termView.additionalInsets = insets
    }
  }

  func showTerminalTools() {
    guard isViewLoaded, currentTerm() != nil else {
      return
    }

    _ = KBTracker.shared.input?.resignFirstResponder()

    if let host = _terminalToolDrawerHost {
      _terminalToolDrawerVisible = true
      _updateTerminalChromeInsets()
      view.bringSubviewToFront(host.view)
      return
    }

    let drawer = TerminalToolDrawerView(
      onAction: { [weak self] action in
        self?._sendTerminalToolAction(action)
      },
      onClose: { [weak self] in
        self?.hideTerminalTools()
      },
      onKeyboard: { [weak self] in
        self?.hideTerminalTools(refocus: true)
      }
    )
    let host = UIHostingController(rootView: drawer)
    host.view.translatesAutoresizingMaskIntoConstraints = false
    host.view.backgroundColor = .clear

    addChild(host)
    view.addSubview(host.view)
    NSLayoutConstraint.activate([
      host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      host.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      host.view.heightAnchor.constraint(equalToConstant: _terminalToolDrawerHeight)
    ])
    host.didMove(toParent: self)

    _terminalToolDrawerHost = host
    _terminalToolDrawerVisible = true
    _updateTerminalChromeInsets()
    view.bringSubviewToFront(host.view)

    host.view.alpha = 0
    host.view.transform = CGAffineTransform(translationX: 0, y: 18)
    UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut]) {
      host.view.alpha = 1
      host.view.transform = .identity
    }
  }

  func hideTerminalTools(refocus: Bool = false, animated: Bool = true) {
    guard let host = _terminalToolDrawerHost else {
      if refocus {
        _focusOnShell()
      }
      return
    }

    _terminalToolDrawerHost = nil
    _terminalToolDrawerVisible = false
    _updateTerminalChromeInsets()

    host.willMove(toParent: nil)
    let removeHost = {
      host.view.removeFromSuperview()
      host.removeFromParent()
      if refocus {
        self._focusOnShell()
      }
    }

    guard animated else {
      removeHost()
      return
    }

    UIView.animate(withDuration: 0.16, delay: 0, options: [.curveEaseIn]) {
      host.view.alpha = 0
      host.view.transform = CGAffineTransform(translationX: 0, y: 18)
    } completion: { _ in
      removeHost()
    }
  }

  private func _sendTerminalToolAction(_ action: TerminalToolAction) {
    guard foregroundActive else {
      return
    }

    switch action {
    case .hex(let hex):
      let input = currentDevice?.view?.browserView ?? currentDevice?.view?.webView
      input?.reportHex(hex)
    case .key(let keyCode, let modifiers):
      let input = currentDevice?.view?.browserView ?? currentDevice?.view?.webView
      input?.reportPress(modifiers, keyId: keyCode.id)
    case .text(let text):
      currentTerm()?.termView.paste(text)
      CommandHistoryStore.shared.record(text)
    case .pasteClipboard:
      currentTerm()?.termView.paste(nil)
    case .runCommand(let text):
      currentTerm()?.termView.paste(text + "\r")
      CommandHistoryStore.shared.record(text)
    case .showPasteMode:
      hideTerminalTools(animated: true)
      showPasteMode()
    }
  }
  
  deinit {
    _sessionBarFadeTimer?.invalidate()
    NotificationCenter.default.removeObserver(self)
  }

  @objc private func _setupAppearance() {
    self.view.tintColor = .cyan
    switch BLKDefaults.keyboardStyle() {
    case .light:
      overrideUserInterfaceStyle = .light
    case .dark:
      overrideUserInterfaceStyle = .dark
    default:
      overrideUserInterfaceStyle = .unspecified
    }
  }
  
  public override func viewDidLoad() {
    super.viewDidLoad()
    
    _setupAppearance()
    
    view.isOpaque = true
    
    _viewportsController.view.isOpaque = true
    _viewportsController.dataSource = self
    _viewportsController.delegate = self
    
    
    addChild(_viewportsController)
    
    if let v = _viewportsController.view {
      v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      v.layoutMargins = .zero
      v.frame = view.bounds
      view.addSubview(v)
    }
    
    _viewportsController.didMove(toParent: self)
    
    _overlay.isUserInteractionEnabled = false
    view.addSubview(_overlay)
    setupSessionBar()

    _registerForNotifications()
    
    setupOverlayConstraints()
    
    if _viewportsKeys.isEmpty && !managedExternally {
      _newShellAction(animated: false)
    } else if let key = _currentKey {
      let term: TermController = SessionRegistry.shared[key]
      term.delegate = self
      // term.layoutProvider = self
      term.bgColor = view.backgroundColor ?? .black
      _viewportsController.setViewControllers([term], direction: .forward, animated: false)
    }
        
    self.view.addSubview(_bottomTapAreaView)
    
    let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleQuickActionsAction))
    doubleTap.numberOfTapsRequired = 2
    doubleTap.numberOfTouchesRequired = 1
    _bottomTapAreaView.addGestureRecognizer(doubleTap)
    
    NotificationCenter.default.addObserver(self, selector: #selector(_geoTrackStateChanged), name: NSNotification.Name.BLGeoTrackStateChange, object: nil)
    
//    view.addSubview(_faceCam)
//    addChild(_faceCam.controller)
    DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { self.alertSubscriptionGroupViolation() }

    // Dismiss button
    let btn = UIButton(type: .system)
    btn.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
    btn.tintColor = UIColor.gray.withAlphaComponent(0.5)
    btn.addTarget(self, action: #selector(_onDismissTap), for: .touchUpInside)
    btn.isHidden = true
    view.addSubview(btn)
    _dismissBtn = btn
  }
  
  func alertSubscriptionGroupViolation() {
    // NOTE: Added just in case, as I have seen in RevCat some users ending up in both groups (bc
    // things can still be selected outside the App).
    let msg = """
You may be in two different subscription groups and hence, you may end up overpaying for Blink.
Please go to your subscriptions and cancel one of them!
"""
    
    if EntitlementsManager.shared.groupsCheckViolation() {
      let ctrl = UIAlertController(title: "Important!", message: msg, preferredStyle: .alert)
      ctrl.addAction(UIAlertAction(title: "Ok", style: .default))
      self.present(ctrl, animated: true)
    }
  }
  
  func showAlert(msg: String) {
    let ctrl = UIAlertController(title: "Error", message: msg, preferredStyle: .alert)
    ctrl.addAction(UIAlertAction(title: "Ok", style: .default))
    self.present(ctrl, animated: true)
  }
  
  func _registerForNotifications() {
    let nc = NotificationCenter.default
    
    nc.addObserver(self,
                   selector: #selector(_didBecomeKeyWindow),
                   name: UIWindow.didBecomeKeyNotification,
                   object: nil)
    
    nc.addObserver(self, selector:#selector(_didBecomeKeyWindow), name: UIApplication.didBecomeActiveNotification, object: nil)
    
    nc.addObserver(self, selector: #selector(_setupAppearance),
                   name: NSNotification.Name(rawValue: BKAppearanceChanged),
                   object: nil)
    
    nc.addObserver(self, selector: #selector(_UISceneDidEnterBackgroundNotification(_:)),
                   name: UIScene.didEnterBackgroundNotification, object: nil)
    
    nc.addObserver(self, selector: #selector(_UISceneWillEnterForegroundNotification(_:)),
                   name: UIScene.willEnterForegroundNotification, object: nil)

    nc.addObserver(self, selector: #selector(_onSuggestionTap(_:)),
                   name: NSNotification.Name("BlinkSuggestionTapped"), object: nil)

    nc.addObserver(self, selector: #selector(_keyboardWillShow),
                   name: UIResponder.keyboardWillShowNotification, object: nil)
  }

  @objc private func _keyboardWillShow() {
    // Hide tool drawer when keyboard appears — they are mutually exclusive per design
    if _terminalToolDrawerVisible {
      hideTerminalTools(animated: false)
    }
  }

  @objc private func _onSuggestionTap(_ n: Notification) {
    guard let text = n.userInfo?["text"] as? String else { return }
    currentTerm()?.termView.paste(text)
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)

    _updateDismissButton()

    #if targetEnvironment(macCatalyst)
    guard let appBundleUrl = Bundle.main.builtInPlugInsURL else { return }
    let helperBundleUrl = appBundleUrl.appendingPathComponent("AppKitBridge.bundle")
    guard let bundle = Bundle(url: helperBundleUrl) else { return }
    bundle.load()
    guard let object = NSClassFromString("AppBridge") as? NSObjectProtocol else { return }
    let selector = NSSelectorFromString("tuneStyle")
    object.perform(selector)
    #endif
  }

  @objc private func _onDismissTap() {
    onDismiss?()
  }

  private func _updateDismissButton() {
    guard isViewLoaded, let btn = _dismissBtn else {
      return
    }

    let top = view.safeAreaInsets.top + 4
    btn.frame = CGRect(x: view.bounds.width - 44, y: top, width: 36, height: 36)
    btn.isHidden = onDismiss == nil
    if onDismiss != nil {
      view.bringSubviewToFront(btn)
    }
  }

  @objc func _UISceneDidEnterBackgroundNotification(_ n: Notification) {
    guard let scene = n.object as? UIWindowScene,
          view.window?.windowScene === scene
    else {
      return
    }

    hideTerminalTools(animated: false)
    
    let currentTerm = currentTerm()
    
    forEachActive { ctrl in
      if ctrl.viewIsLoaded && ctrl !== currentTerm {
        _ = ctrl.removeFromContainer()
      }
    }

    if managedExternally {
      SessionRegistry.shared.suspend()
    }
  }
  
  @objc func _UISceneWillEnterForegroundNotification(_ n: Notification) {
    guard let scene = n.object as? UIWindowScene
    else {
      return
    }
    
    #if targetEnvironment(macCatalyst)
    
    if scene.session.persistentIdentifier.hasPrefix("NSMenuBarScene") {
      KBTracker.shared.input?.reportStateWithSelection()
      return
    }
    
    #endif
    
    if scene.session.role == .windowExternalDisplayNonInteractive,
      let sharedWindow = ShadowWindow.shared,
       sharedWindow === view.window,
       let ctrl = sharedWindow.spaceController.currentTerm() {
      
      ctrl.resumeIfNeeded()
    }
    
    guard view.window?.windowScene === scene
    else {
      return
    }
    
    forEachActive { ctrl in
      if ctrl.viewIsLoaded {
        ctrl.placeToContainer()
      }
    }
   
    currentTerm()?.resumeIfNeeded()
   
    #if targetEnvironment(macCatalyst)
    #else
    if view.window === KBTracker.shared.input?.window {
      KBTracker.shared.input?.reportStateWithSelection()
    }
    #endif
  }
    
  @objc func _didBecomeKeyWindow() {
    guard
      presentedViewController == nil,
      let window = view.window,
      window.isKeyWindow
    else {
      currentDevice?.blur()
      return
    }
    
    _focusOnShell()
  }
  
  func _createTerminal(
    userActivity: NSUserActivity?,
    animated: Bool,
    sessionPayload: TermSessionPayload,
    completion: ((Bool) -> Void)? = nil)
  {
    hideTerminalTools(animated: false)

    let term = TermController(sceneRole: sceneRole, sessionPayload: sessionPayload)
    term.delegate = self
    //term.layoutProvider = self
    term.userActivity = userActivity
    term.bgColor = view.backgroundColor ?? .black
    
    if let currentKey = _currentKey,
      let idx = _viewportsKeys.firstIndex(of: currentKey)?.advanced(by: 1) {
      _viewportsKeys.insert(term.meta.key, at: idx)
    } else {
      _viewportsKeys.insert(term.meta.key, at: _viewportsKeys.count)
    }
    
    SessionRegistry.shared.track(session: term)
    
    _currentKey = term.meta.key
    _sessionTimes[term.meta.key] = Date()
    // Derive session name from initial command
    if let mcp = sessionPayload as? MCPSessionPayload, let cmd = mcp.initialCommand, !cmd.isEmpty {
      _sessionNames[term.meta.key] = _parseSessionName(cmd)
    }
    _notifySessionsChanged()
    _refreshSessionBar()
    _revealSessionBar()

    _viewportsController.setViewControllers([term], direction: .forward, animated: animated) { (didComplete) in
      self._displayHUD()
      self._attachInputToCurrentTerm()
      completion?(didComplete)
    }
  }
  
  func _closeCurrentSpace() {
    hideTerminalTools(animated: false)
    currentTerm()?.terminate()
    _removeCurrentSpace()
  }

  private func _closeShell(key: UUID) {
    if key == _currentKey {
      _closeCurrentSpace()
      return
    }

    guard let idx = _viewportsKeys.firstIndex(of: key) else {
      return
    }

    if let ctrl: TermController = SessionRegistry.shared.sessionFromIndexWith(key: key) {
      ctrl.delegate = nil
      ctrl.terminate()
    }
    SessionRegistry.shared.remove(forKey: key)
    _viewportsKeys.remove(at: idx)
    _sessionTimes.removeValue(forKey: key)
    _sessionNames.removeValue(forKey: key)
    _notifySessionsChanged()
    _refreshSessionBar()
  }
  
  private func _removeCurrentSpace(attachInput: Bool = true) {
    hideTerminalTools(animated: false)

    guard
      let currentKey = _currentKey,
      let idx = _viewportsKeys.firstIndex(of: currentKey)
    else {
      return
    }
    currentTerm()?.delegate = nil
    SessionRegistry.shared.remove(forKey: currentKey)
    _viewportsKeys.remove(at: idx)
    _sessionTimes.removeValue(forKey: currentKey)
    _sessionNames.removeValue(forKey: currentKey)
    _notifySessionsChanged()
    if _viewportsKeys.isEmpty {
      _refreshSessionBar()
      if let cb = onDismiss { cb() }
      else if !managedExternally { _newShellAction(animated: false) }
      return
    }

    let direction: UIPageViewController.NavigationDirection
    let term: TermController
    
    if idx < _viewportsKeys.endIndex {
      direction = .forward
      term = SessionRegistry.shared[_viewportsKeys[idx]]
    } else {
      direction = .reverse
      term = SessionRegistry.shared[_viewportsKeys[idx - 1]]
    }
    term.bgColor = view.backgroundColor ?? .black
    
    self._currentKey = term.meta.key
    _refreshSessionBar()
    
    _spaceControllerAnimating = true
    _viewportsController.setViewControllers([term], direction: direction, animated: true) { (didComplete) in
      self._displayHUD()
      if attachInput {
        self._attachInputToCurrentTerm()
      }
      self._spaceControllerAnimating = false
    }
  }
  
  @objc func _focusOnShell() {
    hideTerminalTools(animated: false)
    _attachInputToCurrentTerm()
  }
  
  
  private func _attachInputToCurrentTerm() {
    // Check capability flag instead of mode directly
    guard canTerminalBecomeFirstResponder else {
      return
    }
    currentTerm()?.activateInput()
  }
  
  var currentDevice: TermDevice? {
    currentTerm()?.termDevice
  }
  
  private func _displayHUD() {
    _hud?.hide(animated: false)

    // Check capability flag instead of mode directly
    guard canDisplayHUD else {
      return
    }

    guard let term = currentTerm() else {
      return
    }
    
    if let bgColor = term.view.backgroundColor, bgColor != .clear {
      view.backgroundColor = bgColor
      _viewportsController.view.backgroundColor = bgColor
      view.window?.backgroundColor = bgColor
    }
    
    let hud = MBProgressHUD.showAdded(to: _overlay, animated: _hud == nil)
    
    hud.mode = .customView
    hud.bezelView.color = .darkGray
    hud.contentColor = .white
    hud.isUserInteractionEnabled = false
    hud.alpha = 0.6
    
    let pages = UIPageControl()
    pages.currentPageIndicatorTintColor = .blinkHudDot
    pages.numberOfPages = _viewportsKeys.count
    let pageNum = _viewportsKeys.firstIndex(of: term.meta.key)
    pages.currentPage = pageNum ?? NSNotFound
    
    hud.customView = pages
    
    let title = term.title?.isEmpty == true ? nil : term.title
    
    var sceneTitle = "[\(pageNum == nil ? 1 : pageNum! + 1) of \(_viewportsKeys.count)] \(title ?? "blink")"
    
    if term.termView.rows == 0 && term.termView.cols == 0 {
      hud.label.numberOfLines = 1
      hud.label.text = title ?? "blink"
    } else {
      let geometry = "\(term.termView.cols)×\(term.termView.rows)"
      hud.label.numberOfLines = 2
      hud.label.text = "\(title ?? "blink")\n\(geometry)"
      
      sceneTitle += " | " + geometry
    }
    
    _hud = hud
    hud.hide(animated: true, afterDelay: 1)
    
    view.window?.windowScene?.title = sceneTitle
    self.view.setNeedsLayout()
  }
  
}

// MARK: UIStateRestorable
extension SpaceController: UIStateRestorable {
  func restore(withState state: UIState) {
    if managedExternally {
      var candidateKeys = state.keys
      for key in SessionRegistry.shared.archivedKeys() where !candidateKeys.contains(key) {
        candidateKeys.append(key)
      }
      let keys = candidateKeys.filter { _restoredManagedSessionTitle(for: $0) != nil }
      let droppedKeys = Set(candidateKeys).subtracting(keys)
      droppedKeys.forEach { SessionRegistry.shared.remove(forKey: $0) }
      _viewportsKeys = keys
      if let currentKey = state.currentKey, keys.contains(currentKey) {
        _currentKey = currentKey
      } else {
        _currentKey = keys.first
      }
      _notifySessionsChanged()
      return
    }

    _viewportsKeys = state.keys
    _currentKey = state.currentKey
    if let bgColor = UIColor(codableColor: state.bgColor) {
      view.backgroundColor = bgColor
    }
  }
  
  func dumpUIState() -> UIState {
    return UIState(keys: _viewportsKeys,
            currentKey: _currentKey,
            bgColor: CodableColor(uiColor: view.backgroundColor)
    )
  }
  
  @objc static func onDidDiscardSceneSessions(_ sessions: Set<UISceneSession>) {
    let registry = SessionRegistry.shared
    sessions.forEach { session in
      guard
        let uiState = UIState(userActivity: session.stateRestorationActivity)
      else {
        return
      }
      
      uiState.keys.forEach { registry.remove(forKey: $0) }
    }
  }
}

// MARK: UIPageViewControllerDelegate
extension SpaceController: UIPageViewControllerDelegate {
  public func pageViewController(
    _ pageViewController: UIPageViewController,
    didFinishAnimating finished: Bool,
    previousViewControllers: [UIViewController],
    transitionCompleted completed: Bool) {
    guard completed else {
      return
    }

    guard let termController = pageViewController.viewControllers?.first as? TermController
    else {
      return
    }
    termController.resumeIfNeeded()
    _currentKey = termController.meta.key
    _displayHUD()
    _attachInputToCurrentTerm()

  }
}

// MARK: UIPageViewControllerDataSource
extension SpaceController: UIPageViewControllerDataSource {
  private func _controller(controller: UIViewController, advancedBy: Int) -> UIViewController? {
    guard let ctrl = controller as? TermController else {
      return nil
    }
    let key = ctrl.meta.key
    guard
      let idx = _viewportsKeys.firstIndex(of: key)?.advanced(by: advancedBy),
      _viewportsKeys.indices.contains(idx)
    else {
      return nil
    }
    
    let newKey = _viewportsKeys[idx]
    let newCtrl: TermController = SessionRegistry.shared[newKey]
    newCtrl.delegate = self
    //newCtrl.layoutProvider = self
    newCtrl.bgColor = view.backgroundColor ?? .black
    return newCtrl
  }
  
  public func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
    _controller(controller: viewController, advancedBy: -1)
  }

  public func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
    _controller(controller: viewController, advancedBy: 1)
  }
  
}

// MARK: TermControlDelegate
extension SpaceController: TermControlDelegate {
  
  func terminalHangup(control: TermController) {
    if currentTerm() == control {
      _closeCurrentSpace()
    }
  }
  
  func terminalDidResize(control: TermController) {
    if currentTerm() == control {
      _displayHUD()
    }
  }
}

// MARK: General tunning

extension SpaceController {
  public override var prefersStatusBarHidden: Bool { true }
  public override var prefersHomeIndicatorAutoHidden: Bool { true }
}


// MARK: Commands

extension SpaceController {
  
  var foregroundActive: Bool {
    view.window?.windowScene?.activationState == UIScene.ActivationState.foregroundActive
  }
  
  public override var keyCommands: [UIKeyCommand]? {
    guard
      let input = KBTracker.shared.input,
      foregroundActive
    else {
      return nil
    }
    
    if let keyCode = stuckKeyCode {
      return [UIKeyCommand(input: "", modifierFlags: keyCode.modifierFlags, action: #selector(onStuckOpCommand))]
    }
    
    return input.blinkKeyCommands
  }
  
  @objc func onStuckOpCommand() {
    stuckKeyCode = nil
    presentedViewController?.dismiss(animated: true)
    _focusOnShell()
  }
  
  @objc func _onBlinkCommand(_ cmd: BlinkCommand) {
    guard foregroundActive,
          let input = currentDevice?.view?.browserView ?? currentDevice?.view?.webView else {
      return
    }
    
//    input.reportStateReset()
    switch cmd.bindingAction {
    case .hex(let hex, stringInput: _, comment: _):
      input.reportHex(hex)
    case .press(let keyCode, mods: let mods):
      input.reportPress(UIKeyModifierFlags(rawValue: mods), keyId: keyCode.id)
    case .command(let c):
      _onCommand(c)
    default:
      break;
    }
  }
  
  @objc func _onShortcut(_ event: UICommand) {
    guard
      let propertyList = event.propertyList as? [String:String],
      let cmd = Command(rawValue: propertyList["Command"]!)
    else {
      return
    }
    _onCommand(cmd)
  }
  
  func _onCommand(_ cmd: Command) {
    guard foregroundActive else {
      return
    }

    switch cmd {
    case .configShow: showConfigAction()
    case .snippetsShow: showSnippetsAction()
    case .scratchShow: showScratchAction()
    case .toggleQuickActions: toggleQuickActionsAction()
    case .toggleGeoTrack: toggleGeoTrack()
    case .tab1: _moveToShell(idx: 0)
    case .tab2: _moveToShell(idx: 1)
    case .tab3: _moveToShell(idx: 2)
    case .tab4: _moveToShell(idx: 3)
    case .tab5: _moveToShell(idx: 4)
    case .tab6: _moveToShell(idx: 5)
    case .tab7: _moveToShell(idx: 6)
    case .tab8: _moveToShell(idx: 7)
    case .tab9: _moveToShell(idx: 8)
    case .tab10: _moveToShell(idx: 9)
    case .tab11: _moveToShell(idx: 10)
    case .tab12: _moveToShell(idx: 11)
    case .tabClose: _closeCurrentSpace()
    case .tabMoveToOtherWindow: _moveToOtherWindowAction()
    case .toggleKeyCast: _toggleKeyCast()
    case .tabNew: _newShellAction()
    case .tabNext: _advanceShell(by: 1)
    case .tabPrev: _advanceShell(by: -1)
    case .tabNextCycling: _advanceShellCycling(by: 1)
    case .tabPrevCycling: _advanceShellCycling(by: -1)
    case .tabLast: _moveToLastShell()
    case .windowClose: _closeWindowAction()
    case .windowFocusOther: _focusOtherWindowAction()
    case .windowNew: _newWindowAction()
    case .clipboardCopy: KBTracker.shared.input?.copy(self)
    case .clipboardCopyRaw: KBTracker.shared.input?.copyRaw(self)
    case .clipboardPaste: KBTracker.shared.input?.paste(self)
    case .selectionGoogle: KBTracker.shared.input?.googleSelection(self)
    case .selectionStackOverflow: KBTracker.shared.input?.soSelection(self)
    case .selectionShare: KBTracker.shared.input?.shareSelection(self)
    case .zoomIn: currentTerm()?.termView.increaseFontSize()
    case .zoomOut: currentTerm()?.termView.decreaseFontSize()
    case .zoomReset: currentTerm()?.termView.resetFontSize()
    case .hideKeyboard: KBTracker.shared.input?.resignFirstResponder()

    }
  }
  
  @objc func showPasteMode() {
    hideTerminalTools(animated: false)
    let pasteView = PasteModeView(
      onInsert: { [weak self] text in
        self?.currentTerm()?.termView.paste(text)
      },
      onRun: { [weak self] text in
        self?.currentTerm()?.termView.paste(text + "\r")
      }
    )
    let host = UIHostingController(rootView: pasteView)
    if let sheet = host.sheetPresentationController {
      sheet.detents = [.medium(), .large()]
      sheet.prefersGrabberVisible = true
    }
    present(host, animated: true)
  }

  @objc func focusOnShellAction() {
    KBTracker.shared.input?.reset()
    _focusOnShell()
  }
  
  @objc public func scaleWithPich(_ pinch: UIPinchGestureRecognizer) {
    currentTerm()?.scaleWithPich(pinch)
  }
  
  private func _newShellAction(command: String = "", animated: Bool = true) {
    let params = MCPParams()
    if !command.isEmpty {
      params.initialCommand = command
    }
    let payload = MCPSessionPayload(params: params)
    _createTerminal(userActivity: nil, animated: animated, sessionPayload: payload)
  }

  @objc func newShellAction() {
    _newShellAction()
  }

  @objc func closeShellAction() {
    _closeCurrentSpace()
  }

  private func _focusOtherWindowAction() {
    
    var sessions = _activeSessions()
    
    guard
      sessions.count > 1,
      let session = view.window?.windowScene?.session,
      let idx = sessions.firstIndex(of: session)?.advanced(by: 1)
    else  {
      if currentTerm()?.termView.isFocused() == true {
        currentTerm()?.resignInput()
      } else {
        _focusOnShell()
      }
      return
    }

    if
      let shadowWindow = ShadowWindow.shared,
      let shadowScene = shadowWindow.windowScene,
      let window = self.view.window,
      shadowScene == window.windowScene,
      shadowWindow !== window {
      shadowWindow.makeKeyAndVisible()
      shadowWindow.spaceController._focusOnShell()
      return
    }
          
    sessions = sessions.filter { $0.role != .windowExternalDisplayNonInteractive }
    
    let nextSession: UISceneSession
    if idx < sessions.endIndex {
      nextSession = sessions[idx]
    } else {
      nextSession = sessions[0]
    }
    
    if
      let scene = nextSession.scene as? UIWindowScene,
      let delegate = scene.delegate as? SceneDelegate,
      let window = delegate.window,
      let spaceCtrl = window.rootViewController as? SpaceController {

      if window.isKeyWindow {
        spaceCtrl._focusOnShell()
      } else {
        window.makeKeyAndVisible()
      }
    } else {
      UIApplication.shared.requestSceneSessionActivation(nextSession, userActivity: nil, options: nil, errorHandler: nil)
    }
  }
  
  private func _moveToOtherWindowAction() {
    var sessions = _activeSessions()
    
    guard
      sessions.count > 1,
      let session = view.window?.windowScene?.session,
      let idx = sessions.firstIndex(of: session)?.advanced(by: 1),
      let term = currentTerm(),
      _spaceControllerAnimating == false
    else  {
        return
    }
    
    if
      let shadowWindow = ShadowWindow.shared,
      let shadowScene = shadowWindow.windowScene,
      let window = self.view.window,
      shadowScene == window.windowScene,
      shadowWindow !== window {

      term.prepareForWindowMove()
      _removeCurrentSpace(attachInput: false)
      shadowWindow.makeKey()
      shadowWindow.spaceController._addTerm(term: term)
      return
    }
          
    sessions = sessions.filter { $0.role != .windowExternalDisplayNonInteractive }
    
    let nextSession: UISceneSession
    if idx < sessions.endIndex {
      nextSession = sessions[idx]
    } else {
      nextSession = sessions[0]
    }
    
    guard
      let nextScene = nextSession.scene as? UIWindowScene,
      let delegate = nextScene.delegate as? SceneDelegate,
      let nextWindow = delegate.window,
      let nextSpaceCtrl = nextWindow.rootViewController as? SpaceController,
      nextSpaceCtrl._spaceControllerAnimating == false
    else {
      return
    }


    term.prepareForWindowMove()
    _removeCurrentSpace(attachInput: false)
    nextSpaceCtrl._addTerm(term: term)
    nextWindow.makeKey()
  }
  
  func _toggleKeyCast() {
    BLKDefaults.setKeycasts(!BLKDefaults.isKeyCastsOn())
    BLKDefaults.save()
  }
  
  func _activeSessions() -> [UISceneSession] {
    Array(UIApplication.shared.openSessions)
      .filter({ $0.scene?.activationState == .foregroundActive || $0.scene?.activationState == .foregroundInactive })
      .sorted(by: { $0.persistentIdentifier < $1.persistentIdentifier })
  }
  
  @objc func _newWindowAction() {
    let options = UIWindowScene.ActivationRequestOptions()
    options.requestingScene = self.view.window?.windowScene
    
    UIApplication
      .shared
      .requestSceneSessionActivation(nil,
                                     userActivity: nil,
                                     options: options,
                                     errorHandler: nil)
  }
  
  @objc func _closeWindowAction() {
    guard
      let session = view.window?.windowScene?.session,
      session.role == .windowApplication // Can't close windows on external monitor
    else {
      return
    }
    
    // try to focus on other session before closing
    _focusOtherWindowAction()
    
    UIApplication
      .shared
      .requestSceneSessionDestruction(session,
                                      options: nil,
                                      errorHandler: nil)
  }
  
  @objc func showConfigAction() {
    if let shadowWindow = ShadowWindow.shared,
      view.window == shadowWindow {
      
      _ = currentDevice?.view?.webView.resignFirstResponder()
      
      let spCtrl = shadowWindow.windowScene?.windows.first?.rootViewController as? SpaceController
      spCtrl?.showConfigAction()
      
      return
    }

    DispatchQueue.main.async {
      self.currentTerm()?.resignInput()
      let navCtrl = UINavigationController()
      navCtrl.navigationBar.prefersLargeTitles = true
      let s = SettingsHostingController.createSettings(nav: navCtrl, onDismiss: {
        [weak self] in self?.focusOnShellAction()
      })
      navCtrl.setViewControllers([s], animated: false)
      self.present(navCtrl, animated: true, completion: nil)
    }
  }
  
//  @objc func showWalkthroughAction() {
//    if self.view.window == ShadowWindow.shared {
//      return
//    }
//    DispatchQueue.main.async {
//      _ = KBTracker.shared.input?.resignFirstResponder()
//      let ctrl = UIHostingController(rootView: WalkthroughView(urlHandler: blink_openurl,
//                                                               dismissHandler: { self.dismiss(animated: true) })
//      )
//      ctrl.modalPresentationStyle = .formSheet
//      self.present(ctrl, animated: false)
//    }
//  }
  
  @objc func showSnippetsAction() {
    if let _ = _snippetsVC {
      return
    }
    self.presentSnippetsController()
    if let _ = self._interactiveSpaceController()._blinkMenu {
      self.toggleQuickActionsAction()
    }
  }

  @objc func showScratchAction() {
    if let _ = _snippetsVC {
      return
    }
    self.presentSnippetsControllerWithScratch()
    // if let _ = self._interactiveSpaceController()._blinkMenu {
    //   self.toggleQuickActionsAction()
    // }
  }

  private func _toggleQuickActionActionWith(receiver: SpaceController) {
    hideTerminalTools(animated: false)

    if let menu = _blinkMenu {
      _blinkMenu = nil
      UIView.animate(withDuration: 0.15) {
        menu.alpha = 0
      } completion: { _ in
        menu.removeFromSuperview()
      }
    } else {
      let menu = BlinkMenu()
      self.view.addSubview(menu.tapToCloseView)
      
      var ids: [BlinkActionID] = []
      ids.append(contentsOf:  [.snippets, .tabClose, .tabCreate])
      
      if DeviceInfo.shared().hasCorners {
        ids.append(contentsOf:  [.layoutMenu])
      }
      ids.append(contentsOf:  [.toggleLayoutLock, .toggleGeoTrack])
      menu.delegate = receiver;
      menu.build(withIDs: ids, andAppearance: [:])
      _blinkMenu = menu
      self.view.addSubview(menu)
      let size = self.view.frame.size;
      let menuSize = menu.layout(for: size)
      
      let finalMenuFrame = CGRect(x: size.width * 0.5 - menuSize.width * 0.5, y: _overlay.frame.maxY - menuSize.height - 20, width: menuSize.width, height: menuSize.height)
      
      menu.frame = CGRect(origin: CGPoint(x: finalMenuFrame.minX, y: _overlay.frame.maxY + 10), size: finalMenuFrame.size);
      
      UIView.animate(withDuration: 0.25) {
        menu.frame = finalMenuFrame
      }
    }
  }
  
  func _interactiveSpaceController() -> SpaceController {
    if let shadowWin = ShadowWindow.shared,
       self.view.window == shadowWin,
       let mainScreenSession = _activeSessions()
          .first(where: {$0.role == .windowApplication }),
       let delegate = mainScreenSession.scene?.delegate as? SceneDelegate
    {
      return delegate.spaceController
    }
    return self
  }
  
  @objc func toggleQuickActionsAction() {
    _interactiveSpaceController()
      ._toggleQuickActionActionWith(receiver: self)
  }
  
  @objc func toggleGeoTrack() {
    if GeoManager.shared().traking {
      GeoManager.shared().stop()
      return
    }

    let manager = CLLocationManager()
    let status = manager.authorizationStatus
    
    switch status  {
    case .authorizedAlways, .authorizedWhenInUse: break
    case .restricted:
      showAlert(msg: "Geo services are restricted on this device.")
      return
    case .denied:
      showAlert(msg: "Please allow Blink.app to use geo in Settings.app.")
      return
    case .notDetermined:
      GeoManager.shared().authorize()
      return
    @unknown default:
      return
    }
    
    GeoManager.shared().start()
  }
  
  @objc func _geoTrackStateChanged() {
    self.view.setNeedsLayout()
  }
  
  @objc func showWhatsNewAction() {
    if let shadowWindow = ShadowWindow.shared,
      view.window == shadowWindow {

      _ = currentDevice?.view?.webView.resignFirstResponder()

      let spCtrl = shadowWindow.windowScene?.windows.first?.rootViewController as? SpaceController
      spCtrl?.showWhatsNewAction()

      return
    }

    DispatchQueue.main.async {
      self.currentTerm()?.resignInput()
      WhatsNewInfo.setNewVersion()

      let urlString = XCConfig.infoPlistWhatsNewGithubURL()

      if let url = URL(string: urlString) {
        let redirectURL = url.customerTierURL()
        var request = URLRequest(url: redirectURL)
        request.httpMethod = "HEAD"

        URLSession.shared.dataTask(with: request) { _, response, error in
          if error == nil,
             let httpResponse = response as? HTTPURLResponse,
             httpResponse.statusCode == 302,
             let finalURL = response?.url {
            blink_openurl(finalURL)
          } else {
            // Fallback if we cannot get the current announcement
            blink_openurl(URL(string: "https://github.com/blinksh/blink/discussions/categories/announcements")!)
          }
        }.resume()
      }
    }
  }
  
  private func _addTerm(term: TermController, animated: Bool = true) {
    SessionRegistry.shared.track(session: term)
    term.delegate = self
    _viewportsKeys.append(term.meta.key)
    _moveToShell(key: term.meta.key, animated: animated)
  }
  
  private func _moveToShell(idx: Int, animated: Bool = true) {
    guard _viewportsKeys.indices.contains(idx) else {
      return
    }

    let key = _viewportsKeys[idx]
    
    _moveToShell(key: key, animated: animated)
  }
  
  private func _moveToLastShell(animated: Bool = true) {
    _moveToShell(idx: _viewportsKeys.count - 1)
  }
  
  @objc func moveToShell(key: String?) {
    guard
      let key = key,
      let uuidKey = UUID(uuidString: key)
    else {
      return
    }
    _moveToShell(key: uuidKey, animated: true)
  }
  
  private func _moveToShell(key: UUID, animated: Bool = true) {
    guard
      let currentKey = _currentKey,
      let currentIdx = _viewportsKeys.firstIndex(of: currentKey),
      let idx = _viewportsKeys.firstIndex(of: key)
    else {
      return
    }

    hideTerminalTools(animated: false)
    KBTracker.shared.input?.resetTerminalControlState()
    
    let term: TermController = SessionRegistry.shared[key]
    let direction: UIPageViewController.NavigationDirection = currentIdx < idx ? .forward : .reverse

    _spaceControllerAnimating = true
    _viewportsController.setViewControllers([term], direction: direction, animated: animated) { (didComplete) in
      term.resumeIfNeeded()
      self._currentKey = term.meta.key
      self._refreshSessionBar()
      self._revealSessionBar()
      self._displayHUD()
      self._attachInputToCurrentTerm()
      self._spaceControllerAnimating = false
    }
  }
  
  private func _advanceShell(by: Int, animated: Bool = true) {
    guard
      let currentKey = _currentKey,
      let idx = _viewportsKeys.firstIndex(of: currentKey)?.advanced(by: by)
    else {
      return
    }
        
    _moveToShell(idx: idx, animated: animated)
  }
  
  private func _advanceShellCycling(by: Int, animated: Bool = true) {
    guard
      let currentKey = _currentKey,
      _viewportsKeys.count > 1
    else {
      return
    }
    
    if let idx = _viewportsKeys.firstIndex(of: currentKey)?.advanced(by: by),
      idx >= 0 && idx < _viewportsKeys.count {
      _moveToShell(idx: idx, animated: animated)
      return
    }
    
    _moveToShell(idx: by > 0 ? 0 : _viewportsKeys.count - 1, animated: animated)
  }
  
}

// MARK: CommandsHUDDelegate
extension SpaceController: CommandsHUDDelegate {
  @objc func currentTerm() -> TermController? {
    if let currentKey = _currentKey {
      return SessionRegistry.shared[currentKey]
    }
    return nil
  }
  
  @objc func spaceController() -> SpaceController? { self }
}

// MARK: SnippetContext

extension SpaceController: SnippetContext {
  
  func _presentSnippetsController(receiver: SpaceController, openScratch: Bool = false) {
    do {
      self.view.window?.makeKeyAndVisible()
      let ctrl = try SnippetsViewController.create(context: receiver, transitionFrame: _blinkMenu?.bounds)
      ctrl.pendingOpenScratch = openScratch
      DispatchQueue.main.async {
        ctrl.view.frame = self.view.bounds
        ctrl.willMove(toParent: self)
        self.view.addSubview(ctrl.view)
        self.addChild(ctrl)
        ctrl.didMove(toParent: self)
        self._snippetsVC = ctrl
        self._isSnipsInputModeActive = true
      }
    } catch {
      self.showAlert(msg: "Could not display Snips: \(error)")
    }
  }

  func presentSnippetsController() {
    _interactiveSpaceController()._presentSnippetsController(receiver: self)
  }

  func presentSnippetsControllerWithScratch() {
    _interactiveSpaceController()._presentSnippetsController(receiver: self, openScratch: true)
  }
  
  func _dismissSnippetsController(ctrl: SpaceController) {
    ctrl.presentedViewController?.dismiss(animated: true)
    ctrl._snippetsVC?.willMove(toParent: nil)
    ctrl._snippetsVC?.view.removeFromSuperview()
    ctrl._snippetsVC?.removeFromParent()
    ctrl._snippetsVC?.didMove(toParent: nil)
    ctrl._snippetsVC = nil
    ctrl._isSnipsInputModeActive = false
  }
  
  func dismissSnippetsController() {
    _dismissSnippetsController(ctrl: _interactiveSpaceController())
    self.focusOnShellAction()
  }
  
  func providerSnippetReceiver() -> (any SnippetReceiver)? {
    self.focusOnShellAction()
    return self.currentDevice
  }

}

enum SessionConnectionStatus {
  case local
  case sshConnected
  case moshActive
  case connecting
  case disconnected

  var dotColor: Color {
    switch self {
    case .local: return .secondary.opacity(0.55)
    case .sshConnected: return .green
    case .moshActive: return Color(red: 0.2, green: 0.7, blue: 0.9)
    case .connecting: return .orange
    case .disconnected: return .red
    }
  }

  var label: String {
    switch self {
    case .local: return "local"
    case .sshConnected: return "ssh"
    case .moshActive: return "mosh"
    case .connecting: return "connecting"
    case .disconnected: return "disconnected"
    }
  }
}

private struct TerminalSessionBarItem: Identifiable {
  let key: UUID
  let title: String
  let status: SessionConnectionStatus
  let isCurrent: Bool

  var id: UUID { key }
}

private struct TerminalSessionBarView: View {
  let items: [TerminalSessionBarItem]
  let dimmed: Bool
  let onSelect: (UUID) -> Void
  let onClose: (UUID) -> Void
  @AppStorage(BlinkAppSkin.storageKey) private var appSkin = BlinkAppSkin.system.rawValue

  private var isPixel: Bool {
    BlinkAppSkin(rawValue: appSkin)?.isPixel == true
  }

  init(items: [TerminalSessionBarItem], dimmed: Bool = false, onSelect: @escaping (UUID) -> Void, onClose: @escaping (UUID) -> Void) {
    self.items = items
    self.dimmed = dimmed
    self.onSelect = onSelect
    self.onClose = onClose
  }

  var body: some View {
    if items.isEmpty {
      EmptyView()
    } else if items.count == 1, let item = items.first {
      HStack(spacing: 6) {
        Circle()
          .fill(item.status.dotColor)
          .frame(width: 7, height: 7)
        Text(item.title)
          .font(.system(size: 13, weight: .semibold, design: .monospaced))
          .lineLimit(1)
        if !dimmed {
          Text(item.status.label)
            .font(.system(size: 9, weight: .medium))
            .foregroundColor(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.secondary.opacity(0.12), in: Capsule())
        }
      }
      .foregroundColor(dimmed ? (isPixel ? PixelSkin.secondaryTextColor.opacity(0.7) : .secondary.opacity(0.7)) : (isPixel ? PixelSkin.textColor : .primary))
      .padding(.horizontal, 10)
      .frame(height: 32)
      .background(
        isPixel ? PixelSkin.elevatedColor.opacity(dimmed ? 0.35 : 0.88) : Color.accentColor.opacity(dimmed ? 0.06 : 0.16),
        in: RoundedRectangle(cornerRadius: isPixel ? PixelSkin.cornerRadius : 16, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: isPixel ? PixelSkin.cornerRadius : 16, style: .continuous)
          .stroke(isPixel ? PixelSkin.borderColor : Color.clear, lineWidth: isPixel ? 1 : 0)
      )
      .onTapGesture { onSelect(item.key) }
      .contextMenu {
        Button(role: .destructive) {
          onClose(item.key)
        } label: {
          Label("Close Session", systemImage: "xmark.circle")
        }
      }
    } else {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          ForEach(items) { item in
            Button {
              onSelect(item.key)
            } label: {
              HStack(spacing: 6) {
                Circle()
                  .fill(item.status.dotColor)
                  .frame(width: 7, height: 7)
                Text(item.title)
                  .font(.system(size: 13, weight: item.isCurrent ? .semibold : .medium, design: .monospaced))
                  .lineLimit(1)
              }
              .foregroundColor(item.isCurrent ? (isPixel ? PixelSkin.textColor : .primary) : (isPixel ? PixelSkin.secondaryTextColor : .secondary))
              .padding(.horizontal, 10)
              .frame(height: 32)
              .background(
                item.isCurrent
                  ? (isPixel ? PixelSkin.elevatedColor : Color.accentColor.opacity(0.16))
                  : (isPixel ? PixelSkin.panelColor.opacity(0.82) : Color.secondary.opacity(0.10)),
                in: RoundedRectangle(cornerRadius: isPixel ? PixelSkin.cornerRadius : 16, style: .continuous)
              )
              .overlay(
                RoundedRectangle(cornerRadius: isPixel ? PixelSkin.cornerRadius : 16, style: .continuous)
                  .stroke(isPixel && item.isCurrent ? PixelSkin.accentColor.opacity(0.55) : Color.clear, lineWidth: isPixel ? 1 : 0)
              )
            }
            .buttonStyle(PlainButtonStyle())
            .contextMenu {
              Button(role: .destructive) {
                onClose(item.key)
              } label: {
                Label("Close Session", systemImage: "xmark.circle")
              }
            }
          }
        }
      }
      .padding(.horizontal, 8)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        isPixel ? PixelSkin.panelColor.opacity(0.96) : Color(.secondarySystemBackground).opacity(0.88),
        in: RoundedRectangle(cornerRadius: isPixel ? PixelSkin.cornerRadius : 18, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: isPixel ? PixelSkin.cornerRadius : 18, style: .continuous)
          .stroke(isPixel ? PixelSkin.borderColor : Color.clear, lineWidth: isPixel ? 1 : 0)
      )
      .shadow(color: Color.black.opacity(isPixel ? 0.32 : 0.18), radius: isPixel ? 0 : 14, x: 0, y: isPixel ? 0 : 6)
    }
  }
}

// MARK: SceneIntent handlers
extension SpaceController {
  @objc func runShellSessionIntent(command: String = "") {
    if Thread.isMainThread {
      self._newShellAction(command: command)
    } else {
      DispatchQueue.main.sync {
        self._newShellAction(command: command)
      }
    }
  }

}
