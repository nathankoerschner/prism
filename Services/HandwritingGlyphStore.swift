import CoreGraphics
import Foundation

struct HandwritingGlyph {
    let character: Character
    let filename: String
    let size: CGSize
    let viewBox: CGRect
    let strokeWidth: CGFloat
    let paths: [CGPath]
}

final class HandwritingGlyphStore {
    static let shared = HandwritingGlyphStore()

    private let bundle: Bundle
    private let subdirectory: String
    private let parser = SVGPathParser()
    private let lock = NSLock()
    private var cache: [Character: HandwritingGlyph?] = [:]

    init(bundle: Bundle = .main, subdirectory: String = "HandwritingGlyphs") {
        self.bundle = bundle
        self.subdirectory = subdirectory
    }

    func glyph(for character: Character) -> HandwritingGlyph? {
        lock.lock()
        if let cached = cache[character] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let candidates = candidateFilenames(for: character)
        let glyph = candidates.lazy.compactMap { [self] in loadGlyph(filename: $0, character: character) }.first

        lock.lock()
        cache[character] = glyph
        lock.unlock()

        return glyph
    }

    private func loadGlyph(filename: String, character: Character) -> HandwritingGlyph? {
        guard let url = bundle.url(forResource: filename, withExtension: nil, subdirectory: subdirectory),
              let data = try? Data(contentsOf: url),
              let svg = String(data: data, encoding: .utf8) else {
            return nil
        }

        guard let viewBox = extractRect(attribute: "viewBox", from: svg) else {
            return nil
        }

        let size = CGSize(
            width: extractNumber(attribute: "width", from: svg) ?? viewBox.width,
            height: extractNumber(attribute: "height", from: svg) ?? viewBox.height
        )
        let strokeWidth = extractNumber(attribute: "stroke-width", from: svg) ?? 6
        let pathStrings = extractPathData(from: svg)
        guard !pathStrings.isEmpty else { return nil }

        let paths = pathStrings.compactMap { try? parser.parse($0) }
        guard paths.count == pathStrings.count else { return nil }

        return HandwritingGlyph(
            character: character,
            filename: filename,
            size: size,
            viewBox: viewBox,
            strokeWidth: strokeWidth,
            paths: paths
        )
    }

    private func candidateFilenames(for character: Character) -> [String] {
        if character.isWhitespace { return [] }

        let string = String(character)
        if string.count == 1, let scalar = string.unicodeScalars.first {
            if character.isLetter {
                if character.isUppercase {
                    return ["\(string).svg", "\(string.lowercased()) (1).svg"]
                }
                return ["\(string) (1).svg", "\(string.uppercased()).svg"]
            }

            if character.isNumber {
                return ["\(string).svg"]
            }

            return [String(format: "u%02X.svg", scalar.value)]
        }

        return []
    }

    private func extractPathData(from svg: String) -> [String] {
        let pattern = #"<path\b[^>]*\sd=\"([^\"]+)\""#
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        let range = NSRange(svg.startIndex..., in: svg)
        return expression.matches(in: svg, range: range).compactMap {
            guard $0.numberOfRanges > 1,
                  let matchRange = Range($0.range(at: 1), in: svg) else {
                return nil
            }
            return String(svg[matchRange])
        }
    }

    private func extractNumber(attribute: String, from svg: String) -> CGFloat? {
        let pattern = #"\b"# + NSRegularExpression.escapedPattern(for: attribute) + #"=\"([0-9.]+)\""#
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: svg, range: NSRange(svg.startIndex..., in: svg)),
              let range = Range(match.range(at: 1), in: svg),
              let value = Double(svg[range]) else {
            return nil
        }
        return CGFloat(value)
    }

    private func extractRect(attribute: String, from svg: String) -> CGRect? {
        let pattern = #"\b"# + NSRegularExpression.escapedPattern(for: attribute) + #"=\"([^\"]+)\""#
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: svg, range: NSRange(svg.startIndex..., in: svg)),
              let range = Range(match.range(at: 1), in: svg) else {
            return nil
        }

        let values = svg[range]
            .split(whereSeparator: { $0.isWhitespace || $0 == "," })
            .compactMap { Double($0) }

        guard values.count == 4 else { return nil }
        return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
    }
}

private extension Character {
    var isLetter: Bool {
        unicodeScalars.allSatisfy(CharacterSet.letters.contains)
    }

    var isNumber: Bool {
        unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains)
    }

    var isUppercase: Bool {
        String(self) == String(self).uppercased() && String(self) != String(self).lowercased()
    }
}
