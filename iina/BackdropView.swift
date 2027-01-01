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
    layerContentsRedrawPolicy = .onSetNeedsDisplay
    needsDisplay = true
  }

  override var wantsUpdateLayer: Bool { true }

  override func updateLayer() {
    layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.93).cgColor
    layer?.cornerRadius = cornerRadius
  }

  func roundCorners(withRadius radius: CGFloat) {
    cornerRadius = radius
    layer?.cornerRadius = radius
    needsDisplay = true
  }
}
