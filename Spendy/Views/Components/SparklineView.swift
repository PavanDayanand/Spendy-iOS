//
//  SparklineView.swift
//  Spendy
//
//  Shared Catmull-Rom Bezier Sparkline / Mini-Graph Component
//  Consolidates HeroSpendTrendGraph, AccountsMiniSparkline, and
//  HeroTrendGraphView into one configurable reusable view.
//

import SwiftUI

// MARK: - Sparkline Style
enum SparklineStyle {
    /// Stroke line only (no area fill)
    case stroke
    /// Stroke with area gradient fill underneath
    case area
    /// Glowing stroke with area fill and endpoint beacon
    case glow
}

// MARK: - SparklineView
struct SparklineView: View {
    /// Normalized data points (0.0–1.0) to plot
    let points: [CGFloat]
    
    /// Line and fill color
    var color: Color = SpendyColors.primaryBlue
    
    /// Visual style variant
    var style: SparklineStyle = .area
    
    /// Height of the sparkline
    var height: CGFloat = 52
    
    /// Line width
    var lineWidth: CGFloat = 2.4
    
    /// Whether to show a glowing endpoint dot
    var showEndpoint: Bool = true
    
    private var effectiveColor: Color {
        SpendyColors.monoGraphLine
    }
    
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            
            if points.count >= 2 {
                let coords = buildCoordinates(points: points, width: w, height: h)
                
                ZStack {
                    // Area gradient fill (for .area and .glow styles)
                    if style == .area || style == .glow {
                        areaPath(coords: coords, width: w, height: h)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        effectiveColor.opacity(style == .glow ? 0.25 : 0.20),
                                        effectiveColor.opacity(0.0)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    }
                    
                    // Stroke curve
                    curvePath(coords: coords)
                        .stroke(
                            style == .glow
                                ? LinearGradient(
                                    colors: [effectiveColor.opacity(0.50), effectiveColor],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                  )
                                : LinearGradient(
                                    colors: [effectiveColor, effectiveColor],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                  ),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(
                            color: style == .glow ? effectiveColor.opacity(0.4) : .clear,
                            radius: style == .glow ? 6 : 0,
                            x: 0, y: 2
                        )
                    
                    // Endpoint beacon dot
                    if showEndpoint, let last = coords.last {
                        Circle()
                            .fill(SpendyColors.cardBackground)
                            .frame(width: 8, height: 8)
                            .overlay(
                                Circle().stroke(effectiveColor, lineWidth: 2.5)
                            )
                            .shadow(color: effectiveColor.opacity(0.8), radius: 6, x: 0, y: 0)
                            .position(last)
                    }
                }
            }
        }
        .frame(height: height)
    }
    
    // MARK: - Coordinate Computation
    
    private func buildCoordinates(points: [CGFloat], width: CGFloat, height: CGFloat) -> [CGPoint] {
        let count = points.count
        let maxVal = max(0.001, points.max() ?? 1.0)
        
        return points.enumerated().map { index, value in
            let x = count > 1 ? (CGFloat(index) / CGFloat(count - 1)) * width : width / 2
            let normalized = value / maxVal
            let y = height - (normalized * (height - 14) + 7)
            return CGPoint(x: x, y: y)
        }
    }
    
    // MARK: - Catmull-Rom Bezier Curve Path
    
    private func curvePath(coords: [CGPoint]) -> Path {
        Path { path in
            guard coords.count > 1 else { return }
            path.move(to: coords[0])
            for i in 1..<coords.count {
                let prev = coords[i - 1]
                let cur = coords[i]
                let midX = (prev.x + cur.x) / 2
                path.addCurve(
                    to: cur,
                    control1: CGPoint(x: midX, y: prev.y),
                    control2: CGPoint(x: midX, y: cur.y)
                )
            }
        }
    }
    
    // MARK: - Closed Area Path
    
    private func areaPath(coords: [CGPoint], width: CGFloat, height: CGFloat) -> Path {
        Path { path in
            guard coords.count > 1 else { return }
            path.move(to: CGPoint(x: 0, y: height))
            path.addLine(to: coords[0])
            
            for i in 1..<coords.count {
                let prev = coords[i - 1]
                let cur = coords[i]
                let midX = (prev.x + cur.x) / 2
                path.addCurve(
                    to: cur,
                    control1: CGPoint(x: midX, y: prev.y),
                    control2: CGPoint(x: midX, y: cur.y)
                )
            }
            
            path.addLine(to: CGPoint(x: width, y: height))
            path.closeSubpath()
        }
    }
}
