import CoreGraphics
import Foundation

/// Greedy circle packing used for the bubble map: each circle (area ∝ size) is placed tangent to
/// already placed circles at the free spot closest to the centre, then the cluster is scaled to fit.
enum BubbleLayout {
    struct Circle {
        var center: CGPoint
        var radius: CGFloat
    }

    static func pack(sizes: [Double], in rect: CGSize, padding: CGFloat = 3) -> [Circle] {
        guard !sizes.isEmpty, rect.width > 0, rect.height > 0 else { return [] }
        let maxSize = sizes.max() ?? 1
        let radii = sizes.map { CGFloat(sqrt(max($0, maxSize * 0.0004) / maxSize)) * 100 }
        var placed: [Circle] = []

        for r in radii {
            if placed.isEmpty {
                placed.append(Circle(center: .zero, radius: r))
                continue
            }
            var best: CGPoint?
            var bestDistance = CGFloat.infinity
            func consider(_ p: CGPoint) {
                let d = hypot(p.x, p.y)
                guard d < bestDistance else { return }
                if placed.allSatisfy({ hypot($0.center.x - p.x, $0.center.y - p.y) >= $0.radius + r + padding - 0.01 }) {
                    best = p
                    bestDistance = d
                }
            }
            for i in placed.indices {
                for j in placed.indices where j > i {
                    for p in tangentPoints(placed[i], placed[j], r + padding) { consider(p) }
                }
            }
            if best == nil {
                // Fallback: outside the first circle on the right.
                let c = placed[0]
                for step in 0..<36 {
                    let a = CGFloat(step) * .pi / 18
                    let d = c.radius + r + padding
                    consider(CGPoint(x: c.center.x + cos(a) * d, y: c.center.y + sin(a) * d))
                }
            }
            placed.append(Circle(center: best ?? CGPoint(x: bestDistance, y: 0), radius: r))
        }

        // Fit the cluster into the rect.
        let minX = placed.map { $0.center.x - $0.radius }.min()!, maxX = placed.map { $0.center.x + $0.radius }.max()!
        let minY = placed.map { $0.center.y - $0.radius }.min()!, maxY = placed.map { $0.center.y + $0.radius }.max()!
        let scale = min(rect.width / (maxX - minX), rect.height / (maxY - minY)) * 0.96
        let offset = CGPoint(x: rect.width / 2 - (minX + maxX) / 2 * scale, y: rect.height / 2 - (minY + maxY) / 2 * scale)
        return placed.map {
            Circle(center: CGPoint(x: $0.center.x * scale + offset.x, y: $0.center.y * scale + offset.y),
                   radius: $0.radius * scale)
        }
    }

    /// Centres of a circle of radius `r` tangent to both `a` and `b` (with padding folded into `r`).
    private static func tangentPoints(_ a: Circle, _ b: Circle, _ r: CGFloat) -> [CGPoint] {
        let ra = a.radius + r, rb = b.radius + r
        let dx = b.center.x - a.center.x, dy = b.center.y - a.center.y
        let d = hypot(dx, dy)
        guard d > 0, d <= ra + rb, d >= abs(ra - rb) else { return [] }
        let l = (ra * ra - rb * rb + d * d) / (2 * d)
        let h = sqrt(max(ra * ra - l * l, 0))
        let mx = a.center.x + dx * l / d, my = a.center.y + dy * l / d
        return [
            CGPoint(x: mx + h * dy / d, y: my - h * dx / d),
            CGPoint(x: mx - h * dy / d, y: my + h * dx / d),
        ]
    }
}
