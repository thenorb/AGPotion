import AppKit
import SwiftUI

public struct IconRenderer {
    public static func renderAGPotionIcon(percent: Int, isTemplate: Bool = false) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let clampedPercent = max(0, min(100, percent))
        
        let image = NSImage(size: size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            
            // Color based on threshold
            let tintColor = colorForThreshold(clampedPercent)
            
            // 1. Draw Outer Flask / Orb Outline
            let center = CGPoint(x: rect.midX, y: rect.midY - 1)
            let radius: CGFloat = 6.5
            
            // Flask / Orb body
            let orbPath = CGMutablePath()
            orbPath.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            
            // Flask Neck at top
            let neckRect = CGRect(x: center.x - 2, y: center.y + 4.5, width: 4, height: 3.5)
            orbPath.addRect(neckRect)
            
            // Flask Lip
            let lipRect = CGRect(x: center.x - 3, y: center.y + 7.5, width: 6, height: 1.2)
            orbPath.addRoundedRect(in: lipRect, cornerWidth: 0.6, cornerHeight: 0.6)
            
            // 2. Fill Liquid inside Orb based on Percentage (clipping to orb circle)
            context.saveGState()
            let clipPath = CGMutablePath()
            clipPath.addArc(center: center, radius: radius - 1.0, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            context.addPath(clipPath)
            context.clip()
            
            // Fill height calculation
            let fillHeight = (radius * 2) * CGFloat(clampedPercent) / 100.0
            let fillY = (center.y - radius) + fillHeight
            let liquidRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: fillHeight)
            
            tintColor.setFill()
            context.fill(liquidRect)
            
            // Subtle liquid surface meniscus / wave
            if clampedPercent > 5 && clampedPercent < 95 {
                let surfacePath = CGMutablePath()
                surfacePath.move(to: CGPoint(x: center.x - radius, y: fillY))
                surfacePath.addQuadCurve(to: CGPoint(x: center.x + radius, y: fillY), control: CGPoint(x: center.x, y: fillY + 1.0))
                surfacePath.addLine(to: CGPoint(x: center.x + radius, y: center.y - radius))
                surfacePath.addLine(to: CGPoint(x: center.x - radius, y: center.y - radius))
                surfacePath.closeSubpath()
                tintColor.withAlphaComponent(0.85).setFill()
                context.addPath(surfacePath)
                context.fillPath()
            }
            context.restoreGState()
            
            // 3. Draw Antigravity Orbital Ring (Tilted Oval around the Orb)
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.rotate(by: -22.0 * .pi / 180.0) // Tilt 22 degrees
            
            let ringRect = CGRect(x: -8.5, y: -2.2, width: 17.0, height: 4.4)
            let ringPath = CGPath(ellipseIn: ringRect, transform: nil)
            
            // Draw ring outline
            context.setLineWidth(1.1)
            tintColor.withAlphaComponent(0.9).setStroke()
            context.addPath(ringPath)
            context.strokePath()
            context.restoreGState()
            
            // 4. Draw Outer Glass Outline
            context.setLineWidth(1.1)
            let outlineColor = NSColor.labelColor.withAlphaComponent(0.75)
            outlineColor.setStroke()
            context.addPath(orbPath)
            context.strokePath()
            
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
