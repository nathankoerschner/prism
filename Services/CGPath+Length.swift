import CoreGraphics

extension CGPath {
    var estimatedLength: CGFloat {
        var length: CGFloat = 0
        var currentPoint: CGPoint = .zero
        var subpathStart: CGPoint = .zero

        applyWithBlock { elementPointer in
            let element = elementPointer.pointee
            switch element.type {
            case .moveToPoint:
                currentPoint = element.points[0]
                subpathStart = currentPoint
            case .addLineToPoint:
                let point = element.points[0]
                length += hypot(point.x - currentPoint.x, point.y - currentPoint.y)
                currentPoint = point
            case .closeSubpath:
                length += hypot(subpathStart.x - currentPoint.x, subpathStart.y - currentPoint.y)
                currentPoint = subpathStart
            case .addQuadCurveToPoint:
                let end = element.points[1]
                length += hypot(end.x - currentPoint.x, end.y - currentPoint.y)
                currentPoint = end
            case .addCurveToPoint:
                let end = element.points[2]
                length += hypot(end.x - currentPoint.x, end.y - currentPoint.y)
                currentPoint = end
            @unknown default:
                break
            }
        }

        return length
    }
}
