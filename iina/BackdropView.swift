//
//  BackdropView.swift
//  iina
//
//  Plain translucent background for controls, used in place of
//  `BackdropView`, which doesn't exist on OS X 10.9.
//

import Cocoa

class BackdropView: NSView {

  private var cornerRadius: CGFloat = 0

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    setUpLayer()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    setUpLayer()
  }

  private func setUpLayer() {
    wantsLayer = true
    layerContentsRedrawPolicy = .duringViewResize
    needsDisplay = true
  }

  // Draw the background instead of setting `layer.backgroundColor`. On 10.9 the window background
  // is a pattern, which a layer doesn't show as its background color.

  private var fillColor: NSColor {
    if #available(macOS 10.10, *) { return NSColor.windowBackgroundColor.withAlphaComponent(0.93) }
    return NSColor(calibratedWhite: 0.93, alpha: 0.93)
  }

  override func draw(_ dirtyRect: NSRect) {
    fillColor.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
  }

  func roundCorners(withRadius radius: CGFloat) {
    cornerRadius = radius
    needsDisplay = true
  }
}
