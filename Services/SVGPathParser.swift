import CoreGraphics
import Foundation

struct SVGPathParser {
    enum ParseError: Error {
        case unsupportedCommand(String)
        case invalidCoordinatePair
    }

    func parse(_ pathData: String) throws -> CGPath {
        let path = CGMutablePath()
        let tokens = tokenize(pathData)

        var index = 0
        var currentCommand: String?

        while index < tokens.count {
            let token = tokens[index]
            if token == "M" || token == "L" {
                currentCommand = token
                index += 1
                continue
            }

            guard let command = currentCommand else {
                throw ParseError.unsupportedCommand(token)
            }

            guard index + 1 < tokens.count,
                  let x = Double(tokens[index]),
                  let y = Double(tokens[index + 1]) else {
                throw ParseError.invalidCoordinatePair
            }

            let point = CGPoint(x: x, y: y)
            switch command {
            case "M":
                path.move(to: point)
                currentCommand = "L"
            case "L":
                path.addLine(to: point)
            default:
                throw ParseError.unsupportedCommand(command)
            }

            index += 2
        }

        return path
    }

    private func tokenize(_ pathData: String) -> [String] {
        let pattern = #"[ML]|-?\d*\.?\d+"#
        let expression = try? NSRegularExpression(pattern: pattern)
        let range = NSRange(pathData.startIndex..., in: pathData)
        return expression?.matches(in: pathData, range: range).compactMap {
            Range($0.range, in: pathData).map { String(pathData[$0]) }
        } ?? []
    }
}
