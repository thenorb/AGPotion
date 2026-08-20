import SwiftUI

public struct CircularProgressView: View {
    public var progress: Double // 0.0 to 1.0
    public var color: Color
    public var lineWidth: CGFloat = 2.5
    public var size: CGFloat = 16.0

    public init(progress: Double, color: Color, lineWidth: CGFloat = 2.5, size: CGFloat = 16.0) {
        self.progress = progress
        self.color = color
        self.lineWidth = lineWidth
        self.size = size
    }

    public var body: some View {
        ZStack {
            // Background Track
            Circle()
                .stroke(color.opacity(0.25), lineWidth: lineWidth)
            
            // Progress Arc
            Circle()
                .trim(from: 0.0, to: CGFloat(min(max(progress, 0.0), 1.0)))
                .stroke(
                    color,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(Angle(degrees: -90))
        }
        .frame(width: size, height: size)
    }
}
