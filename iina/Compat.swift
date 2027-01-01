//
//  Compat.swift
//  iina
//
//  Helpers that let IINA run on OS X 10.9. Each one uses the system API where
//  it exists and falls back to something 10.9 offers otherwise.
//

import Cocoa

/// `true` when windows can't draw content underneath their title bar (OS X 10.9).
///
/// IINA's windows are designed for `fullSizeContentView`, where the window frame and the content
/// view have the same size. Without it the system title bar takes space above the content view, so
/// every conversion between video size and window frame has to account for it.
let usesSystemTitleBar: Bool = {
  // The variable is for trying the 10.9 layout on a newer system
  if #available(macOS 10.10, *) { return ProcessInfo.processInfo.environment["IINA_SYSTEM_TITLE_BAR"] != nil }
  return true
}()

// MARK: - View controllers

extension NSViewController {
  /// Same as `isViewLoaded`, which was introduced in 10.10.
  var hasLoadedView: Bool {
    if #available(macOS 10.10, *) { return isViewLoaded }
    return IINAHasLoadedView(self)
  }
}

// MARK: - Auto Layout

extension NSLayoutConstraint {
  /// The view that owns this constraint on systems without `isActive`.
  private var owningView: NSView? {
    guard let first = firstItem as? NSView else { return secondItem as? NSView }
    guard let second = secondItem as? NSView else { return first }
    return first.ancestorShared(with: second)
  }

  /// Same as `isActive`, which was introduced in 10.10.
  var active: Bool {
    get {
      if #available(macOS 10.10, *) { return isActive }
      return holders.contains { $0.constraints.contains(self) }
    }
    set {
      if #available(macOS 10.10, *) {
        isActive = newValue
      } else if newValue {
        guard !active else { return }
        owningView?.addConstraint(self)
      } else {
        holders.filter { $0.constraints.contains(self) }.forEach { $0.removeConstraint(self) }
      }
    }
  }

  /// All views that could hold this constraint: both items and all of their ancestors.
  private var holders: [NSView] {
    var result: [NSView] = []
    for item in [firstItem as? NSView, secondItem as? NSView] {
      var view = item
      while let v = view {
        if !result.contains(v) { result.append(v) }
        view = v.superview
      }
    }
    return result
  }

  static func enable(_ constraints: [NSLayoutConstraint]) {
    constraints.forEach { $0.active = true }
  }

  static func disable(_ constraints: [NSLayoutConstraint]) {
    constraints.forEach { $0.active = false }
  }
}

extension NSView {
  /// Pin one attribute of this view to another view, or to a constant when `other` is `nil`.
  @discardableResult
  func pin(_ attribute: NSLayoutConstraint.Attribute, to other: NSView? = nil, constant: CGFloat = 0) -> NSLayoutConstraint {
    let constraint = NSLayoutConstraint(item: self, attribute: attribute, relatedBy: .equal, toItem: other,
                                        attribute: other == nil ? .notAnAttribute : attribute,
                                        multiplier: 1, constant: constant)
    constraint.active = true
    return constraint
  }
}

// MARK: - Fonts and colors

extension NSFont {
  /// System font with fixed-width digits. The system font of 10.9 always has them.
  static func fixedDigits(ofSize size: CGFloat) -> NSFont {
    if #available(macOS 10.11, *) {
      return .monospacedDigitSystemFont(ofSize: size, weight: .regular)
    }
    return .systemFont(ofSize: size)
  }

  static func lightSystem(ofSize size: CGFloat) -> NSFont {
    if #available(macOS 10.11, *) {
      return .systemFont(ofSize: size, weight: .light)
    }
    return NSFont(name: "HelveticaNeue-Light", size: size) ?? .systemFont(ofSize: size)
  }
}

extension NSColor {
  static var primaryText: NSColor {
    if #available(macOS 10.10, *) { return .labelColor }
    return .controlTextColor
  }

  static var secondaryText: NSColor {
    if #available(macOS 10.10, *) { return .secondaryLabelColor }
    return .disabledControlTextColor
  }

  static var accentBlue: NSColor {
    if #available(macOS 10.10, *) { return .systemBlue }
    return NSColor(calibratedRed: 0.188, green: 0.482, blue: 0.965, alpha: 1)
  }
}

// MARK: - Windows

extension NSWindow {
  /// Let the content view extend below a transparent title bar, where supported.
  func extendContentBelowTitleBar(hidesTitle: Bool = true) {
    guard #available(macOS 10.10, *), !usesSystemTitleBar else { return }
    styleMask.insert(.fullSizeContentView)
    titlebarAppearsTransparent = true
    if hidesTitle {
      titleVisibility = .hidden
    }
  }

  /// Height of the part of the window frame that isn't covered by the content view.
  var titleBarInset: CGFloat {
    guard usesSystemTitleBar, let contentView = contentView else { return 0 }
    return max(0, frame.height - contentView.frame.height)
  }
}

// MARK: - Dispatch

extension DispatchQueue {
  enum Importance {
    case userInteractive, userInitiated, utility, background
  }

  /// Create a serial queue with a quality of service, or the closest global priority on 10.9.
  convenience init(label: String, importance: Importance) {
    if #available(macOS 10.10, *) {
      let qos: DispatchQoS
      switch importance {
      case .userInteractive: qos = .userInteractive
      case .userInitiated: qos = .userInitiated
      case .utility: qos = .utility
      case .background: qos = .background
      }
      self.init(label: label, qos: qos)
    } else {
      let priority: DispatchQueue.GlobalQueuePriority
      switch importance {
      case .userInteractive, .userInitiated: priority = .high
      case .utility: priority = .low
      case .background: priority = .background
      }
      self.init(label: label, target: DispatchQueue.global(priority: priority))
    }
  }
}

/// A block that runs on the main queue later unless it's cancelled. Replaces `DispatchWorkItem`.
class CancellableTask {
  private var isCancelled = false
  private let block: () -> Void

  init(_ block: @escaping () -> Void) {
    self.block = block
  }

  func cancel() {
    isCancelled = true
  }

  func schedule(after delay: TimeInterval = 0) {
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
      guard !self.isCancelled else { return }
      self.block()
    }
  }
}

// MARK: - URL

extension URL {
  /// The file an alias points to, or `nil` if it can't be found.
  /// Same as `URL(resolvingAliasFileAt:)`, which was introduced in 10.10.
  var resolvingAlias: URL? {
    if #available(macOS 10.10, *) { return try? URL(resolvingAliasFileAt: self) }
    guard isFileURL, (try? resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true,
      let bookmark = try? URL.bookmarkData(withContentsOf: self) else { return nil }
    var isStale = false
    return try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
  }
}

extension URLComponents {
  /// Decoded query parameters. Same as `queryItems`, which was introduced in 10.10.
  var queryPairs: [(name: String, value: String)]? {
    if #available(macOS 10.10, *) {
      return queryItems?.map { ($0.name, $0.value ?? "") }
    }
    return percentEncodedQuery?.components(separatedBy: "&").filter { !$0.isEmpty }.map { item in
      let parts = item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map {
        String($0).removingPercentEncoding ?? String($0)
      }
      return (parts[0], parts.count > 1 ? parts[1] : "")
    }
  }
}

// MARK: - Video window geometry

extension NSWindow {
  private static var aspectRatioKey = 0
  private static var ignoresAspectRatioKey = 0
  private static let titledMask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]

  /// The area the video occupies in a window with the given frame.
  func videoRect(forFrame frame: NSRect) -> NSRect {
    guard usesSystemTitleBar else { return frame }
    return NSWindow.contentRect(forFrameRect: frame, styleMask: NSWindow.titledMask)
  }

  /// The window frame needed to show video in the given area.
  func frame(forVideoRect rect: NSRect) -> NSRect {
    guard usesSystemTitleBar else { return rect }
    return NSWindow.frameRect(forContentRect: rect, styleMask: NSWindow.titledMask)
  }

  /// Aspect ratio of the area showing the video.
  var videoAspectRatio: NSSize {
    get {
      guard usesSystemTitleBar else { return aspectRatio }
      return (objc_getAssociatedObject(self, &NSWindow.aspectRatioKey) as? NSValue)?.sizeValue ?? contentAspectRatio
    }
    set {
      if usesSystemTitleBar {
        objc_setAssociatedObject(self, &NSWindow.aspectRatioKey, NSValue(size: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        if !ignoresAspectRatio { contentAspectRatio = newValue }
      } else {
        aspectRatio = newValue
      }
    }
  }

  /// Whether the window can have any shape. Without this AppKit keeps the aspect ratio in full
  /// screen too, and shows its own background around the window.
  var ignoresAspectRatio: Bool {
    get { objc_getAssociatedObject(self, &NSWindow.ignoresAspectRatioKey) != nil }
    set {
      guard usesSystemTitleBar, newValue != ignoresAspectRatio else { return }
      let ratio = videoAspectRatio
      objc_setAssociatedObject(self, &NSWindow.ignoresAspectRatioKey, newValue ? true : nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
      if newValue {
        objc_setAssociatedObject(self, &NSWindow.aspectRatioKey, NSValue(size: ratio), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        contentResizeIncrements = NSSize(width: 1, height: 1)  // replaces the aspect ratio
      } else {
        contentAspectRatio = ratio
      }
    }
  }

  var minVideoSize: NSSize {
    get { usesSystemTitleBar ? contentMinSize : minSize }
    set {
      if usesSystemTitleBar {
        contentMinSize = newValue
      } else {
        minSize = newValue
      }
    }
  }
}
