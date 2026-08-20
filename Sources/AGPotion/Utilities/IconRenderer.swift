import AppKit
import SwiftUI

public struct IconRenderer {
    public static func renderMenuBarBadge(percent: Int, modelShort: String?, showModel: Bool) -> NSImage {
        let potionIcon = renderAGPotionIcon(percent: percent)
        let clampedPercent = max(0, min(100, percent))
        
        let textString: String = {
            if showModel, let short = modelShort, !short.isEmpty {
                return "\(short): \(clampedPercent)%"
            } else {
                return "\(clampedPercent)%"
            }
        }()
        
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12.0, weight: .medium)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor
        ]
        
        let attributedString = NSAttributedString(string: textString, attributes: attributes)
        let textSize = attributedString.size()
        let spacing: CGFloat = 3.5
        let iconWidth: CGFloat = 20.0
        let iconHeight: CGFloat = 18.0
        
        let totalWidth = ceil(textSize.width) + spacing + iconWidth
        let totalHeight: CGFloat = 18.0
        
        let compositeImage = NSImage(size: NSSize(width: totalWidth, height: totalHeight), flipped: false) { _ in
            // 1. Draw Percentage Text on LEFT
            let textY = (totalHeight - textSize.height) / 2.0
            attributedString.draw(at: CGPoint(x: 0, y: textY))
            
            // 2. Draw Saturn Potion on RIGHT
            let iconX = ceil(textSize.width) + spacing
            let iconY = (totalHeight - iconHeight) / 2.0
            potionIcon.draw(in: CGRect(x: iconX, y: iconY, width: iconWidth, height: iconHeight))
            
            return true
        }
        
        return compositeImage
    }

    public static func renderAGPotionIcon(percent: Int, isTemplate: Bool = false) -> NSImage {
        let size = NSSize(width: 20, height: 18)
        let clampedPercent = max(0, min(100, percent))
        
        let image = NSImage(size: size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            
            let tintColor = colorForThreshold(clampedPercent)
            let outlineColor = NSColor.labelColor.withAlphaComponent(0.85)
            let center = CGPoint(x: rect.midX, y: 8.5)
            let radius: CGFloat = 5.8
            let tiltAngle: CGFloat = -24.0 * .pi / 180.0
            
            // Outer Ring Dimensions
            let outerRingRect = CGRect(x: -9.5, y: -2.6, width: 19.0, height: 5.2)
            let innerRingRect = CGRect(x: -7.0, y: -1.9, width: 14.0, height: 3.8)
            
            // MARK: 1. Draw Back Half of Saturn Ring (Behind the Orb)
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.rotate(by: tiltAngle)
            
            // Clip to upper half (behind the planet)
            context.clip(to: CGRect(x: -11, y: 0, width: 22, height: 10))
            
            // Draw subtle ring band fill
            let backRingPath = CGMutablePath()
            backRingPath.addEllipse(in: outerRingRect)
            backRingPath.addEllipse(in: innerRingRect)
            
            outlineColor.withAlphaComponent(0.08).setFill()
            context.addPath(backRingPath)
            context.fillPath(using: .evenOdd)
            
            // Ring edge strokes in black/label outline
            outlineColor.setStroke()
            context.setLineWidth(1.0)
            context.addEllipse(in: outerRingRect)
            context.strokePath()
            context.addEllipse(in: innerRingRect)
            context.strokePath()
            context.restoreGState()
            
            // MARK: 2. Draw Flask / Orb Liquid Fill
            context.saveGState()
            let orbClipPath = CGMutablePath()
            orbClipPath.addArc(center: center, radius: radius - 0.9, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            context.addPath(orbClipPath)
            context.clip()
            
            let fillHeight = (radius * 2) * CGFloat(clampedPercent) / 100.0
            let fillY = (center.y - radius) + fillHeight
            let liquidRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: fillHeight)
            
            tintColor.setFill()
            context.fill(liquidRect)
            
            // Subtle liquid wave meniscus
            if clampedPercent > 4 && clampedPercent < 96 {
                let surfacePath = CGMutablePath()
                surfacePath.move(to: CGPoint(x: center.x - radius, y: fillY))
                surfacePath.addQuadCurve(to: CGPoint(x: center.x + radius, y: fillY), control: CGPoint(x: center.x, y: fillY + 0.8))
                surfacePath.addLine(to: CGPoint(x: center.x + radius, y: center.y - radius))
                surfacePath.addLine(to: CGPoint(x: center.x - radius, y: center.y - radius))
                surfacePath.closeSubpath()
                tintColor.withAlphaComponent(0.85).setFill()
                context.addPath(surfacePath)
                context.fillPath()
            }
            context.restoreGState()
            
            // MARK: 3. Draw Flask Glass Body & Neck
            let flaskPath = CGMutablePath()
            flaskPath.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            
            // Flask Neck
            let neckRect = CGRect(x: center.x - 1.8, y: center.y + 4.2, width: 3.6, height: 3.0)
            flaskPath.addRect(neckRect)
            
            // Flask Lip / Rim
            let lipRect = CGRect(x: center.x - 2.8, y: center.y + 6.8, width: 5.6, height: 1.1)
            flaskPath.addRoundedRect(in: lipRect, cornerWidth: 0.5, cornerHeight: 0.5)
            
            context.setLineWidth(1.0)
            outlineColor.setStroke()
            context.addPath(flaskPath)
            context.strokePath()
            
            // MARK: 4. Draw Front Half of Saturn Ring (In Front of the Orb)
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.rotate(by: tiltAngle)
            
            // Clip to lower half (in front of the planet)
            context.clip(to: CGRect(x: -11, y: -10, width: 22, height: 10))
            
            // Draw subtle ring band fill
            let frontRingPath = CGMutablePath()
            frontRingPath.addEllipse(in: outerRingRect)
            frontRingPath.addEllipse(in: innerRingRect)
            
            outlineColor.withAlphaComponent(0.12).setFill()
            context.addPath(frontRingPath)
            context.fillPath(using: .evenOdd)
            
            // Ring edge strokes in black/label outline
            outlineColor.setStroke()
            context.setLineWidth(1.0)
            context.addEllipse(in: outerRingRect)
            context.strokePath()
            context.addEllipse(in: innerRingRect)
            context.strokePath()
            context.restoreGState()
            
            // MARK: 5. Specular Glass Highlight (Top Left Reflection)
            context.saveGState()
            let highlightPath = CGMutablePath()
            highlightPath.addArc(center: CGPoint(x: center.x - 0.5, y: center.y + 0.5), radius: radius - 1.8, startAngle: .pi * 0.75, endAngle: .pi * 1.15, clockwise: false)
            context.setLineWidth(0.8)
            NSColor.white.withAlphaComponent(0.65).setStroke()
            context.addPath(highlightPath)
            context.strokePath()
            context.restoreGState()
            
            return true
        }
        
        image.isTemplate = isTemplate
        return image
    }
    
    public static func colorForThreshold(_ percent: Int) -> NSColor {
        switch percent {
        case 70...100:
            return NSColor(srgbRed: 0.20, green: 0.78, blue: 0.35, alpha: 1.0) // Bright Green
        case 50...69:
            return NSColor(srgbRed: 1.00, green: 0.80, blue: 0.00, alpha: 1.0) // Yellow
        case 20...49:
            return NSColor(srgbRed: 1.00, green: 0.58, blue: 0.00, alpha: 1.0) // Orange
        default:
            return NSColor(srgbRed: 1.00, green: 0.23, blue: 0.19, alpha: 1.0) // Red
        }
    }
    
    public static func swiftUIColorForThreshold(_ percent: Int) -> Color {
        Color(nsColor: colorForThreshold(percent))
    }
}
