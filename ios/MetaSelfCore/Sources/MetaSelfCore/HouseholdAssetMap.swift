import CoreGraphics
import Foundation

public enum HouseholdAssetMap {
    public static func frames(values: [Int], in bounds: CGRect) -> [CGRect] {
        guard !values.isEmpty, bounds.width > 0, bounds.height > 0 else { return [] }
        let maximum = Double(max(values.max() ?? 0, 1))
        // The baseline and square root keep inexpensive objects readable.
        let weights = values.map { 0.22 + 0.78 * sqrt(Double(max(0, $0)) / maximum) }
        return divide(weights[...], in: bounds)
    }

    private static func divide(_ weights: ArraySlice<Double>, in frame: CGRect) -> [CGRect] {
        guard weights.count > 1 else { return [frame] }
        let sum = weights.reduce(0, +)
        let target = sum / 2
        var split = weights.startIndex + 1
        var leading = weights[weights.startIndex]
        while split < weights.endIndex - 1 {
            let next = leading + weights[split]
            if abs(next - target) >= abs(leading - target) { break }
            leading = next
            split += 1
        }
        let ratio = CGFloat(leading / sum)
        let axis: CGRectEdge = frame.width >= frame.height ? .minXEdge : .minYEdge
        let length = (axis == .minXEdge ? frame.width : frame.height) * ratio
        let (first, second) = frame.divided(atDistance: length, from: axis)
        return divide(weights[..<split], in: first) + divide(weights[split...], in: second)
    }
}
