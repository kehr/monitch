#!/usr/bin/swift
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Scene {
    enum Source {
        case usbc
        case hdmi
        case transition(String)
    }

    enum MenuState {
        case closed
        case open(hover: Int)
    }

    let source: Source
    let menu: MenuState
    let cursor: CGPoint?
    let click: Bool
}

let canvasWidth: CGFloat = 880
let canvasHeight: CGFloat = 550
let outputScale: CGFloat = 2
let menuBarHeight: CGFloat = 28
let statusPoint = CGPoint(x: 795, y: 14)
let menuRect = CGRect(x: 624, y: 32, width: 238, height: 202)
let menuItems = ["USB-C", "HDMI", "DisplayPort"]

private func rect(
    x: CGFloat,
    y: CGFloat,
    width: CGFloat,
    height: CGFloat
) -> CGRect {
    CGRect(x: x, y: y, width: width, height: height)
}

private func screenPoint(_ point: CGPoint) -> CGPoint {
    CGPoint(x: point.x, y: canvasHeight - point.y)
}

private func screenRect(_ targetRect: CGRect) -> CGRect {
    CGRect(
        x: targetRect.minX,
        y: canvasHeight - targetRect.maxY,
        width: targetRect.width,
        height: targetRect.height
    )
}

private func color(
    _ red: CGFloat,
    _ green: CGFloat,
    _ blue: CGFloat,
    _ alpha: CGFloat = 1
) -> NSColor {
    NSColor(
        calibratedRed: red / 255,
        green: green / 255,
        blue: blue / 255,
        alpha: alpha
    )
}

private func drawText(
    _ text: String,
    topLeft point: CGPoint,
    size: CGFloat,
    weight: NSFont.Weight = .regular,
    color: NSColor = .white,
    alignment: NSTextAlignment = .left,
    maximumWidth: CGFloat? = nil
) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = alignment
    paragraph.lineBreakMode = .byTruncatingTail

    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color,
        .paragraphStyle: paragraph,
    ]

    let measured = (text as NSString).size(withAttributes: attributes)
    let drawWidth = maximumWidth ?? ceil(measured.width) + 2
    let drawHeight = ceil(measured.height) + 2
    let originX: CGFloat
    switch alignment {
    case .center:
        originX = point.x - drawWidth / 2
    case .right:
        originX = point.x - drawWidth
    default:
        originX = point.x
    }

    (text as NSString).draw(
        in: CGRect(
            x: originX,
            y: canvasHeight - point.y - drawHeight,
            width: drawWidth,
            height: drawHeight
        ),
        withAttributes: attributes
    )
}

private func drawText(
    _ text: String,
    centeredIn targetRect: CGRect,
    size: CGFloat,
    weight: NSFont.Weight = .regular,
    color: NSColor = .white,
    maximumWidth: CGFloat? = nil
) {
    drawText(
        text,
        topLeft: CGPoint(x: targetRect.midX, y: targetRect.midY - size * 0.65),
        size: size,
        weight: weight,
        color: color,
        alignment: .center,
        maximumWidth: maximumWidth
    )
}

private func drawLinearGradient(
    _ context: CGContext,
    in targetRect: CGRect,
    start: NSColor,
    end: NSColor,
    from startPoint: CGPoint,
    to endPoint: CGPoint
) {
    let colors = [start.cgColor, end.cgColor] as CFArray
    if let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: colors,
        locations: [0, 1]
    ) {
        context.saveGState()
        context.addRect(screenRect(targetRect))
        context.clip()
        context.drawLinearGradient(
            gradient,
            start: screenPoint(startPoint),
            end: screenPoint(endPoint),
            options: []
        )
        context.restoreGState()
    }
}

private func drawRoundedRect(
    _ context: CGContext,
    _ targetRect: CGRect,
    radius: CGFloat,
    fill: NSColor?,
    stroke: NSColor? = nil,
    lineWidth: CGFloat = 1,
    shadow: (color: NSColor, radius: CGFloat, offset: CGSize)? = nil
) {
    context.saveGState()
    let path = CGPath(
        roundedRect: screenRect(targetRect),
        cornerWidth: radius,
        cornerHeight: radius,
        transform: nil
    )
    if let shadow {
        context.setShadow(
            offset: shadow.offset,
            blur: shadow.radius,
            color: shadow.color.cgColor
        )
    }
    if let fill {
        context.setFillColor(fill.cgColor)
        context.addPath(path)
        context.fillPath()
    }
    if let stroke {
        context.setShadow(offset: .zero, blur: 0)
        context.setStrokeColor(stroke.cgColor)
        context.setLineWidth(lineWidth)
        context.addPath(path)
        context.strokePath()
    }
    context.restoreGState()
}

private func drawCircle(
    _ context: CGContext,
    center point: CGPoint,
    radius: CGFloat,
    color: NSColor,
    stroke: NSColor? = nil,
    lineWidth: CGFloat = 1.5
) {
    context.saveGState()
    let center = screenPoint(point)
    let targetRect = CGRect(
        x: center.x - radius,
        y: center.y - radius,
        width: radius * 2,
        height: radius * 2
    )
    if let stroke {
        context.setStrokeColor(stroke.cgColor)
        context.setLineWidth(lineWidth)
        context.strokeEllipse(in: targetRect)
    } else {
        context.setFillColor(color.cgColor)
        context.fillEllipse(in: targetRect)
    }
    context.restoreGState()
}

private func drawCursor(_ context: CGContext, at point: CGPoint, click: Bool) {
    let point = screenPoint(point)
    context.saveGState()

    if click {
        context.setStrokeColor(color(255, 255, 255, 0.6).cgColor)
        context.setLineWidth(2)
        context.strokeEllipse(
            in: CGRect(x: point.x - 13, y: point.y - 8, width: 26, height: 26)
        )
    }

    let path = CGMutablePath()
    path.move(to: point)
    path.addLine(to: CGPoint(x: point.x, y: point.y - 20))
    path.addLine(to: CGPoint(x: point.x + 5, y: point.y - 15))
    path.addLine(to: CGPoint(x: point.x + 11, y: point.y - 21))
    path.addLine(to: CGPoint(x: point.x + 14, y: point.y - 18))
    path.addLine(to: CGPoint(x: point.x + 8, y: point.y - 12))
    path.addLine(to: point)
    path.closeSubpath()

    context.setShadow(
        offset: CGSize(width: 0, height: -1),
        blur: 2,
        color: color(0, 0, 0, 0.45).cgColor
    )
    context.setFillColor(color(255, 255, 255, 0.96).cgColor)
    context.setStrokeColor(color(0, 0, 0, 0.8).cgColor)
    context.setLineWidth(1)
    context.addPath(path)
    context.drawPath(using: .fillStroke)
    context.restoreGState()
}

private func drawMonitchIcon(
    _ context: CGContext,
    in targetRect: CGRect,
    background: NSColor,
    foreground: NSColor,
    stroke: NSColor? = nil
) {
    drawRoundedRect(
        context,
        targetRect,
        radius: targetRect.width * 0.24,
        fill: background,
        stroke: stroke
    )

    let large = screenRect(
        CGRect(
            x: targetRect.minX + targetRect.width * 0.20,
            y: targetRect.minY + targetRect.height * 0.31,
            width: targetRect.width * 0.34,
            height: targetRect.height * 0.23
        ))
    let small = screenRect(
        CGRect(
            x: targetRect.minX + targetRect.width * 0.48,
            y: targetRect.minY + targetRect.height * 0.44,
            width: targetRect.width * 0.26,
            height: targetRect.height * 0.18
        ))
    let standWidth = max(1.5, targetRect.width * 0.05)

    context.saveGState()
    context.setFillColor(foreground.cgColor)
    context.addPath(CGPath(roundedRect: large, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
    context.addPath(CGPath(roundedRect: small, cornerWidth: 1.2, cornerHeight: 1.2, transform: nil))
    context.fillPath()
    context.fill(
        screenRect(
            CGRect(
                x: targetRect.minX + targetRect.width * 0.34, y: targetRect.minY + targetRect.height * 0.60,
                width: standWidth, height: targetRect.height * 0.08)))
    context.fill(
        screenRect(
            CGRect(
                x: targetRect.minX + targetRect.width * 0.59, y: targetRect.minY + targetRect.height * 0.68,
                width: standWidth, height: targetRect.height * 0.07)))
    context.restoreGState()
}

private func drawStatusIcon(_ context: CGContext) {
    let iconRect = CGRect(x: statusPoint.x - 10, y: statusPoint.y - 10, width: 20, height: 20)
    drawMonitchIcon(
        context,
        in: iconRect,
        background: color(255, 255, 255, 0.94),
        foreground: color(16, 16, 18, 0.95)
    )

    let wifiRect = CGRect(x: statusPoint.x - 35, y: statusPoint.y - 8, width: 15, height: 8)
    context.saveGState()
    context.setStrokeColor(color(235, 235, 245, 0.86).cgColor)
    context.setLineWidth(1.3)
    context.addArc(
        center: screenPoint(CGPoint(x: wifiRect.midX, y: wifiRect.maxY - 1)),
        radius: 6,
        startAngle: .pi * 0.25,
        endAngle: .pi * 0.75,
        clockwise: false
    )
    context.addArc(
        center: screenPoint(CGPoint(x: wifiRect.midX, y: wifiRect.maxY - 1)),
        radius: 2.5,
        startAngle: .pi * 0.25,
        endAngle: .pi * 0.75,
        clockwise: false
    )
    context.strokePath()
    context.restoreGState()
    drawCircle(
        context,
        center: CGPoint(x: wifiRect.midX, y: wifiRect.maxY - 1),
        radius: 1,
        color: color(235, 235, 245, 0.86)
    )

    let batteryRect = CGRect(x: statusPoint.x + 16, y: statusPoint.y - 5, width: 19, height: 9)
    drawRoundedRect(
        context,
        batteryRect,
        radius: 2.5,
        fill: nil,
        stroke: color(235, 235, 245, 0.62),
        lineWidth: 1
    )
    drawRoundedRect(
        context,
        batteryRect.insetBy(dx: 2, dy: 2).offsetBy(dx: 0, dy: 0),
        radius: 1,
        fill: color(235, 235, 245, 0.86)
    )
    context.saveGState()
    context.setFillColor(color(235, 235, 245, 0.62).cgColor)
    context.fill(screenRect(CGRect(x: batteryRect.maxX + 1, y: batteryRect.midY - 2, width: 2, height: 4)))
    context.restoreGState()
}

private func drawMenuBar(_ context: CGContext) {
    let barRect = CGRect(x: 0, y: 0, width: canvasWidth, height: menuBarHeight)
    drawLinearGradient(
        context,
        in: barRect,
        start: color(17, 19, 24, 0.9),
        end: color(39, 44, 53, 0.9),
        from: CGPoint(x: 0, y: 0),
        to: CGPoint(x: canvasWidth, y: menuBarHeight)
    )
    drawText("", topLeft: CGPoint(x: 19, y: 7), size: 13, color: color(235, 235, 245, 0.94))
    drawText(
        "Finder    File    Edit    View    Go    Window",
        topLeft: CGPoint(x: 45, y: 8),
        size: 11,
        color: color(235, 235, 245, 0.88)
    )
    drawStatusIcon(context)
    drawText(
        "9:41",
        topLeft: CGPoint(x: canvasWidth - 20, y: 8),
        size: 11,
        weight: .medium,
        color: color(235, 235, 245, 0.94),
        alignment: .right
    )
}

private func drawWallpaper(_ context: CGContext, scene: Scene) {
    let colors: [(NSColor, NSColor)]
    switch scene.source {
    case .usbc:
        colors = [(color(21, 24, 52), color(73, 86, 158)), (color(44, 72, 132), color(123, 151, 208))]
    case .hdmi:
        colors = [(color(8, 39, 41), color(27, 101, 94)), (color(23, 90, 82), color(108, 180, 159))]
    case .transition:
        colors = [(color(5, 5, 7), color(12, 12, 15)), (color(9, 9, 11), color(18, 18, 22))]
    }

    drawLinearGradient(
        context,
        in: CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight),
        start: colors[0].0,
        end: colors[1].1,
        from: CGPoint(x: 0, y: 0),
        to: CGPoint(x: canvasWidth, y: canvasHeight)
    )

    context.saveGState()
    context.setFillColor(color(255, 255, 255, scene.source.isTransition ? 0.025 : 0.06).cgColor)
    context.fillEllipse(in: screenRect(CGRect(x: 600, y: 72, width: 380, height: 280)))
    context.fillEllipse(in: screenRect(CGRect(x: -80, y: 340, width: 310, height: 250)))
    context.restoreGState()
}

private func drawDesktopWindow(_ context: CGContext, scene: Scene) {
    guard !scene.source.isTransition else { return }
    let isUSBC: Bool
    if case .usbc = scene.source { isUSBC = true } else { isUSBC = false }

    let windowRect = CGRect(x: 108, y: 86, width: 560, height: 330)
    drawRoundedRect(
        context,
        windowRect,
        radius: 13,
        fill: color(247, 248, 251, 0.98),
        shadow: (color(0, 0, 0, 0.34), 24, CGSize(width: 0, height: -8))
    )

    let titleBar = CGRect(x: windowRect.minX, y: windowRect.minY, width: windowRect.width, height: 34)
    drawRoundedRect(context, titleBar, radius: 13, fill: color(230, 232, 238, 0.98))
    context.saveGState()
    context.clip(to: titleBar)
    context.setStrokeColor(color(216, 219, 228, 0.9).cgColor)
    context.setLineWidth(1)
    context.move(to: screenPoint(CGPoint(x: titleBar.minX, y: titleBar.maxY)))
    context.addLine(to: screenPoint(CGPoint(x: titleBar.maxX, y: titleBar.maxY)))
    context.strokePath()
    context.restoreGState()

    for (index, trafficColor) in [color(255, 95, 87), color(255, 189, 48), color(40, 200, 64)].enumerated() {
        drawCircle(
            context,
            center: CGPoint(x: windowRect.minX + 19 + CGFloat(index) * 19, y: titleBar.midY),
            radius: 5.5,
            color: trafficColor
        )
    }
    drawText(
        isUSBC ? "M4 Pro — USB-C" : "M3 — HDMI",
        centeredIn: titleBar,
        size: 11,
        weight: .medium,
        color: color(73, 76, 86)
    )

    let accent = isUSBC ? color(51, 119, 246) : color(28, 175, 127)
    let contentLeft = windowRect.minX + 30
    let contentWidth = windowRect.width - 60
    drawText(
        isUSBC ? "Mac mini · M4 Pro" : "MacBook Pro · M3",
        topLeft: CGPoint(x: contentLeft, y: windowRect.minY + 60),
        size: 27,
        weight: .semibold,
        color: color(27, 29, 35)
    )
    drawText(
        "The physical display is now receiving this source.",
        topLeft: CGPoint(x: contentLeft, y: windowRect.minY + 102),
        size: 13,
        color: color(98, 102, 112)
    )

    let statusCard = CGRect(x: contentLeft, y: windowRect.minY + 128, width: contentWidth, height: 72)
    drawRoundedRect(
        context,
        statusCard,
        radius: 11,
        fill: color(243, 245, 249, 0.98),
        stroke: color(221, 225, 233, 0.9)
    )
    drawCircle(
        context, center: CGPoint(x: statusCard.minX + 25, y: statusCard.midY), radius: 6, color: accent)
    drawText(
        isUSBC ? "USB-C input" : "HDMI input",
        topLeft: CGPoint(x: statusCard.minX + 44, y: statusCard.midY - 14),
        size: 16,
        weight: .semibold,
        color: color(30, 32, 38)
    )
    drawText(
        isUSBC ? "DDC code 21 · read back" : "DDC code 17 · selected",
        topLeft: CGPoint(x: statusCard.minX + 44, y: statusCard.midY + 7),
        size: 11,
        color: color(96, 100, 110)
    )
    drawText(
        "Active",
        topLeft: CGPoint(x: statusCard.maxX - 20, y: statusCard.midY - 13),
        size: 12,
        weight: .medium,
        color: accent,
        alignment: .right
    )

    let shortcutCard = CGRect(x: contentLeft, y: windowRect.minY + 212, width: contentWidth, height: 48)
    drawRoundedRect(
        context,
        shortcutCard,
        radius: 11,
        fill: color(
            accent.redComponent * 255,
            accent.greenComponent * 255,
            accent.blueComponent * 255,
            0.12
        )
    )
    drawText(
        "Use the Monitch menu or ⌃⌥⌘1 / ⌃⌥⌘2",
        centeredIn: shortcutCard,
        size: 11.5,
        weight: .medium,
        color: accent
    )

    let contentCard = CGRect(x: contentLeft, y: windowRect.minY + 268, width: contentWidth, height: 44)
    drawRoundedRect(
        context,
        contentCard,
        radius: 11,
        fill: color(233, 237, 243, 0.98),
        stroke: color(223, 227, 235, 0.8)
    )
    drawText(
        isUSBC ? "Design project" : "Terminal session",
        topLeft: CGPoint(x: contentCard.minX + 16, y: contentCard.minY + 11),
        size: 12,
        weight: .medium,
        color: color(50, 52, 60)
    )
    drawText(
        isUSBC ? "Edited 2 minutes ago" : "Remote shell connected",
        topLeft: CGPoint(x: contentCard.maxX - 16, y: contentCard.minY + 12),
        size: 11,
        color: color(100, 104, 114),
        alignment: .right
    )
}

private func drawTransition(_ context: CGContext, scene: Scene) {
    guard case .transition(let label) = scene.source else { return }
    let iconRect = CGRect(x: canvasWidth / 2 - 20, y: canvasHeight / 2 - 58, width: 40, height: 40)
    drawMonitchIcon(
        context,
        in: iconRect,
        background: color(255, 255, 255, 0.1),
        foreground: color(240, 240, 246, 0.92)
    )
    drawText(
        label,
        centeredIn: CGRect(x: canvasWidth / 2 - 180, y: canvasHeight / 2 + 2, width: 360, height: 28),
        size: 18,
        weight: .medium,
        color: color(236, 236, 242, 0.92)
    )
    drawText(
        "The display resynchronizes after a physical input change.",
        centeredIn: CGRect(x: canvasWidth / 2 - 210, y: canvasHeight / 2 + 36, width: 420, height: 20),
        size: 11.5,
        color: color(195, 195, 205, 0.76)
    )
}

private func drawDock(_ context: CGContext) {
    let dockRect = CGRect(x: canvasWidth / 2 - 155, y: 494, width: 310, height: 42)
    drawRoundedRect(
        context,
        dockRect,
        radius: 14,
        fill: color(250, 250, 255, 0.17),
        stroke: color(255, 255, 255, 0.15)
    )

    let iconColors = [
        color(52, 120, 246), color(31, 176, 130), color(255, 189, 48), color(255, 95, 87),
        color(124, 108, 246),
    ]
    for (index, iconColor) in iconColors.enumerated() {
        let iconRect = CGRect(
            x: dockRect.minX + 12 + CGFloat(index) * 46,
            y: dockRect.minY + 7,
            width: 28,
            height: 28
        )
        drawRoundedRect(
            context,
            iconRect,
            radius: 7,
            fill: iconColor,
            shadow: (color(0, 0, 0, 0.2), 4, CGSize(width: 0, height: -1))
        )
    }

    let monitchRect = CGRect(
        x: dockRect.maxX - 40,
        y: dockRect.minY + 7,
        width: 28,
        height: 28
    )
    drawMonitchIcon(
        context,
        in: monitchRect,
        background: color(10, 10, 12),
        foreground: color(232, 232, 238, 0.94),
        stroke: color(255, 255, 255, 0.2)
    )
}

private func drawMenu(_ context: CGContext, scene: Scene) {
    guard case .open(let hover) = scene.menu else { return }
    drawRoundedRect(
        context,
        menuRect,
        radius: 10,
        fill: color(252, 252, 254, 0.98),
        stroke: color(218, 218, 226, 0.72),
        shadow: (color(0, 0, 0, 0.3), 20, CGSize(width: 0, height: -5))
    )

    drawText(
        "EXTERNAL DISPLAY",
        topLeft: CGPoint(x: menuRect.minX + 14, y: menuRect.minY + 13),
        size: 9,
        weight: .semibold,
        color: color(132, 134, 144)
    )
    drawText(
        "PHL27E1N5900R",
        topLeft: CGPoint(x: menuRect.minX + 14, y: menuRect.minY + 31),
        size: 13,
        weight: .semibold,
        color: color(31, 33, 39)
    )

    for (index, item) in menuItems.enumerated() {
        let itemRect = CGRect(
            x: menuRect.minX + 6,
            y: menuRect.minY + 58 + CGFloat(index) * 27,
            width: menuRect.width - 12,
            height: 24
        )
        let selectedInput: Scene.Source?
        switch item {
        case "USB-C": selectedInput = .usbc
        case "HDMI": selectedInput = .hdmi
        default: selectedInput = nil
        }

        let isSelected = selectedInput.map { isActiveSource($0, scene) } ?? false
        let isHovered = index == hover
        if isHovered {
            drawRoundedRect(context, itemRect, radius: 6, fill: color(52, 120, 246))
        }

        let textColor = isHovered ? .white : color(36, 38, 44)
        drawText(
            item,
            topLeft: CGPoint(x: itemRect.minX + 25, y: itemRect.midY - 6),
            size: 12,
            weight: isSelected ? .semibold : .regular,
            color: textColor
        )
        if isSelected {
            drawText(
                "✓",
                topLeft: CGPoint(x: itemRect.minX + 8, y: itemRect.midY - 6),
                size: 11,
                weight: .medium,
                color: isHovered ? .white : color(52, 120, 246)
            )
        }
        if let code = itemCode(item) {
            drawText(
                code,
                topLeft: CGPoint(x: itemRect.maxX - 10, y: itemRect.midY - 5),
                size: 10,
                color: isHovered ? color(255, 255, 255, 0.82) : color(142, 144, 152),
                alignment: .right
            )
        }
    }

    drawDivider(context, atY: menuRect.minY + 143)
    drawText(
        "Settings…",
        topLeft: CGPoint(x: menuRect.minX + 14, y: menuRect.minY + 152),
        size: 12,
        color: color(36, 38, 44)
    )
    drawText(
        "Quit Monitch",
        topLeft: CGPoint(x: menuRect.minX + 14, y: menuRect.minY + 176),
        size: 12,
        color: color(36, 38, 44)
    )
}

private func drawDivider(_ context: CGContext, atY y: CGFloat) {
    context.saveGState()
    context.setStrokeColor(color(226, 227, 233).cgColor)
    context.setLineWidth(1)
    context.move(to: screenPoint(CGPoint(x: menuRect.minX + 10, y: y)))
    context.addLine(to: screenPoint(CGPoint(x: menuRect.maxX - 10, y: y)))
    context.strokePath()
    context.restoreGState()
}

private func itemCode(_ item: String) -> String? {
    switch item {
    case "USB-C": return "21"
    case "HDMI": return "17"
    case "DisplayPort": return "15"
    default: return nil
    }
}

private func isActiveSource(_ source: Scene.Source, _ scene: Scene) -> Bool {
    if case .usbc = scene.source, case .usbc = source { return true }
    if case .hdmi = scene.source, case .hdmi = source { return true }
    return false
}

extension Scene.Source {
    fileprivate var isTransition: Bool {
        if case .transition = self { return true }
        return false
    }
}

private func frames() -> [Scene] {
    var result: [Scene] = []
    let idleCursor = CGPoint(x: 545, y: 262)
    let statusCursor = CGPoint(x: statusPoint.x + 11, y: statusPoint.y + 11)

    func append(_ count: Int, _ build: (Int) -> Scene) {
        for index in 0..<count {
            result.append(build(index))
        }
    }

    append(7) { _ in Scene(source: .usbc, menu: .closed, cursor: idleCursor, click: false) }
    append(4) { index in
        Scene(
            source: .usbc,
            menu: .closed,
            cursor: CGPoint(
                x: idleCursor.x + (statusCursor.x - idleCursor.x) * CGFloat(index + 1) / 4,
                y: idleCursor.y + (statusCursor.y - idleCursor.y) * CGFloat(index + 1) / 4
            ),
            click: false
        )
    }
    append(3) { _ in Scene(source: .usbc, menu: .closed, cursor: statusCursor, click: false) }

    let openCursor = CGPoint(x: menuRect.minX + 68, y: menuRect.minY + 80)
    append(5) { _ in Scene(source: .usbc, menu: .open(hover: -1), cursor: openCursor, click: false) }
    append(2) { _ in Scene(source: .usbc, menu: .open(hover: 1), cursor: openCursor, click: false) }
    append(1) { _ in Scene(source: .usbc, menu: .open(hover: 1), cursor: openCursor, click: true) }
    append(2) { _ in Scene(source: .usbc, menu: .open(hover: 1), cursor: openCursor, click: false) }

    append(8) { index in
        Scene(
            source: .transition(index < 4 ? "Switching to HDMI" : "Display resynchronizing"),
            menu: .closed,
            cursor: nil,
            click: false
        )
    }

    append(11) { index in
        Scene(
            source: .hdmi,
            menu: .closed,
            cursor: index > 8 ? statusCursor : nil,
            click: false
        )
    }

    append(5) { _ in Scene(source: .hdmi, menu: .open(hover: -1), cursor: openCursor, click: false) }
    append(2) { _ in Scene(source: .hdmi, menu: .open(hover: 0), cursor: openCursor, click: false) }
    append(1) { _ in Scene(source: .hdmi, menu: .open(hover: 0), cursor: openCursor, click: true) }
    append(2) { _ in Scene(source: .hdmi, menu: .open(hover: 0), cursor: openCursor, click: false) }

    append(8) { index in
        Scene(
            source: .transition(index < 4 ? "Switching to USB-C" : "Display resynchronizing"),
            menu: .closed,
            cursor: nil,
            click: false
        )
    }

    append(11) { _ in Scene(source: .usbc, menu: .closed, cursor: idleCursor, click: false) }
    return result
}

private func render(scene: Scene) -> CGImage {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil,
        width: Int(canvasWidth * outputScale),
        height: Int(canvasHeight * outputScale),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    context.scaleBy(x: outputScale, y: outputScale)
    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)

    let graphicsContext = NSGraphicsContext(cgContext: context, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphicsContext

    drawWallpaper(context, scene: scene)
    if scene.source.isTransition {
        drawTransition(context, scene: scene)
    } else {
        drawDesktopWindow(context, scene: scene)
        drawDock(context)
        drawMenuBar(context)
        drawMenu(context, scene: scene)
    }
    if let cursor = scene.cursor {
        drawCursor(context, at: cursor, click: scene.click)
    }

    NSGraphicsContext.restoreGraphicsState()
    return context.makeImage()!
}

private func writeGif(frames: [CGImage], to url: URL) throws {
    guard
        let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.gif.identifier as CFString,
            frames.count,
            nil
        )
    else {
        throw NSError(
            domain: "MonitchAnimation",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Unable to create GIF destination."]
        )
    }

    let fileProperties: [CFString: Any] = [
        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
    ]
    CGImageDestinationSetProperties(destination, fileProperties as CFDictionary)

    let frameProperties: [CFString: Any] = [
        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.085]
    ]

    for frame in frames {
        CGImageDestinationAddImage(destination, frame, frameProperties as CFDictionary)
    }

    guard CGImageDestinationFinalize(destination) else {
        throw NSError(
            domain: "MonitchAnimation",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: "Unable to finalize GIF."]
        )
    }
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    fputs("Usage: generate-readme-animation.swift <output-gif>\n", stderr)
    exit(2)
}

let outputPath =
    arguments[1].hasPrefix("/")
    ? arguments[1]
    : FileManager.default.currentDirectoryPath + "/" + arguments[1]
let outputURL = URL(fileURLWithPath: outputPath).standardizedFileURL
try FileManager.default.createDirectory(
    at: outputURL.deletingLastPathComponent(),
    withIntermediateDirectories: true
)
let renderedFrames = frames().map(render)
try writeGif(frames: renderedFrames, to: outputURL)
print("Wrote \(renderedFrames.count) frames to \(outputURL.path)")
