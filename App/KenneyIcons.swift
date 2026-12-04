import SwiftUI

// Controller icons from Kenney's "Input Prompts" pack (https://kenney.nl/assets/input-prompts),
// released under CC0 1.0 (public domain). Stored as their original SVG path data
// (64 x 64 viewBox) and drawn as native SwiftUI shapes, so they scale crisply and
// take any colour. Credit: Kenney (www.kenney.nl), appreciated but not required.

enum KenneyIcon {
    static let playstation5Controller = "M39.45 20.5 Q40 18 37.35 18 L26.7 18 Q24 18 24.55 20.5 L25.65 25.4 Q26 27 28 27 L36 27 Q38 27 38.35 25.4 L39.45 20.5 M42 32 Q42 30.75 41.2 29.85 40.3 29 39 29 37.75 29 36.9 29.85 36 30.75 36 32 36 33.3 36.9 34.2 37.75 35 39 35 40.3 35 41.2 34.2 42 33.3 42 32 M45 26.5 Q45 25.85 44.55 25.4 44.15 25 43.5 25 42.85 25 42.45 25.4 42 25.85 42 26.5 42 27.1 42.45 27.55 42.85 28 43.5 28 L44.55 27.55 Q45 27.1 45 26.5 M48 29.5 Q48 28.85 47.55 28.4 47.15 28 46.5 28 45.85 28 45.45 28.4 45 28.85 45 29.5 45 30.1 45.45 30.55 45.85 31 46.5 31 L47.55 30.55 48 29.5 M51 26.5 Q51 25.85 50.55 25.4 50.15 25 49.5 25 48.85 25 48.45 25.4 48 25.85 48 26.5 48 27.1 48.45 27.55 48.85 28 49.5 28 50.15 28 50.55 27.55 L51 26.5 M48 23.5 Q48 22.85 47.55 22.4 47.15 22 46.5 22 45.85 22 45.45 22.4 45 22.85 45 23.5 45 24.1 45.45 24.55 45.85 25 46.5 25 L47.55 24.55 48 23.5 M32 16.4 L43.15 17.2 43.7 17.1 43.85 16.2 46.8 16.05 Q48.55 16.35 50 17.3 L50.15 18.25 50.9 18.45 Q53.25 23.25 54.65 28.5 55.55 32.3 55.9 36.35 56.25 40.1 55.45 43.75 55.15 46.05 52.9 47.4 L49.45 48 Q48.95 47.9 48.6 47.1 L46.7 42.45 Q45.8 39.85 44.2 37.6 43.5 36.65 41.6 36.6 L40.6 36.75 40.55 36.75 37.5 36.95 26.5 36.95 23.45 36.75 23.4 36.75 22.4 36.6 Q20.5 36.65 19.8 37.6 18.2 39.85 17.3 42.45 L15.4 47.1 Q15.05 47.9 14.55 48 L11.1 47.4 Q8.85 46.05 8.55 43.75 7.75 40.1 8.1 36.35 8.45 32.3 9.35 28.5 10.75 23.25 13.1 18.45 L13.85 18.25 14 17.3 Q15.45 16.35 17.2 16.05 L20.15 16.2 20.3 17.1 20.85 17.2 32 16.4 M23 24 L21 24 19 26 21 28 23 28 23 24 M16 21 L16 23 18 25 20 23 20 21 16 21 M28 32 Q28 30.75 27.2 29.85 26.3 29 25 29 23.75 29 22.9 29.85 22 30.75 22 32 22 33.3 22.9 34.2 23.75 35 25 35 26.3 35 27.2 34.2 28 33.3 28 32 M16 31 L20 31 20 29 18 27 16 29 16 31 M13 24 L13 28 15 28 17 26 15 24 13 24"
    static let playstation4Controller = "M28 19 Q26 19 26 21 L26 25 Q26 27 28 27 L36 27 Q38 27 38 25 L38 21 Q38 19 36 19 L28 19 M43 32 Q43 30.75 42.2 29.85 41.3 29 40 29 38.75 29 37.9 29.85 37 30.75 37 32 37 33.3 37.9 34.2 38.75 35 40 35 41.3 35 42.2 34.2 43 33.3 43 32 M45 26.5 Q45 25.85 44.55 25.4 44.15 25 43.5 25 42.85 25 42.45 25.4 42 25.85 42 26.5 42 27.1 42.45 27.55 42.85 28 43.5 28 L44.55 27.55 Q45 27.1 45 26.5 M48 29.5 Q48 28.85 47.55 28.4 47.15 28 46.5 28 45.85 28 45.45 28.4 45 28.85 45 29.5 45 30.1 45.45 30.55 45.85 31 46.5 31 L47.55 30.55 48 29.5 M51 26.5 Q51 25.85 50.55 25.4 50.15 25 49.5 25 48.85 25 48.45 25.4 48 25.85 48 26.5 48 27.1 48.45 27.55 48.85 28 49.5 28 50.15 28 50.55 27.55 L51 26.5 M48 23.5 Q48 22.85 47.55 22.4 47.15 22 46.5 22 45.85 22 45.45 22.4 45 22.85 45 23.5 45 24.1 45.45 24.55 45.85 25 46.5 25 L47.55 24.55 48 23.5 M39.5 17.45 Q40.05 17.45 40.2 17.75 L41.4 17.75 Q43 17.8 43.35 17.25 L43.7 17.25 43.7 16.65 Q44.9 15.95 46.8 16 48.5 16 49.7 16.65 L49.7 17.25 50.3 17.55 Q51.9 19.65 53.05 23.05 L54.95 30.65 Q55.8 34.45 55.95 38.85 56.25 42 54.75 44.25 53.5 46.15 50.75 46 48.4 45.8 47.35 44.15 L45.35 40.5 43.75 35.8 42.85 35.25 Q41.4 36.7 39.4 36.5 37.8 36.5 36.25 35.2 L27.75 35.2 Q26.2 36.5 24.6 36.5 22.6 36.7 21.15 35.25 20.45 35.4 20.25 35.8 L18.65 40.5 16.6 44.15 Q15.6 45.8 13.25 46 10.5 46.15 9.25 44.25 7.75 42 8.05 38.85 8.2 34.45 9.05 30.65 L10.95 23.05 Q12.1 19.65 13.7 17.55 L14.3 17.25 14.3 16.65 Q15.45 16 17.2 16 19.1 15.95 20.3 16.65 L20.3 17.25 20.65 17.25 Q21 17.8 22.6 17.75 L23.8 17.75 Q23.9 17.45 24.5 17.45 L39.5 17.45 M23 24 L21 24 19 26 21 28 23 28 23 24 M16 21 L16 23 18 25 20 23 20 21 16 21 M27 32 Q27 30.75 26.2 29.85 25.3 29 24 29 22.75 29 21.9 29.85 21 30.75 21 32 21 33.3 21.9 34.2 22.75 35 24 35 25.3 35 26.2 34.2 27 33.3 27 32 M16 31 L20 31 20 29 18 27 16 29 16 31 M13 24 L13 28 15 28 17 26 15 24 13 24"
}

/// Draws one of the Kenney icons, scaled to fit its frame (aspect ratio kept).
struct KenneyIconShape: Shape {
    let pathData: String

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let scale = side / 64
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        return SVGPathParser.parse(pathData)
            .applying(CGAffineTransform(scaleX: scale, y: scale))
            .offsetBy(dx: origin.x, dy: origin.y)
    }
}

/// Minimal parser for absolute SVG path data using M, L, C, Q and Z, including
/// implicit repeated coordinates (what Kenney's icons and the converted controller art use).
enum SVGPathParser {
    private static var cache: [String: Path] = [:]

    static func parse(_ d: String) -> Path {
        if let cached = cache[d] { return cached }
        var path = Path()
        var numbers: [CGFloat] = []
        var command: Character = "M"

        func flush() {
            var i = 0
            switch command {
            case "M", "L":
                while i + 1 < numbers.count {
                    let pt = CGPoint(x: numbers[i], y: numbers[i + 1])
                    // In SVG, extra pairs after M are treated as L.
                    if command == "M" && i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    i += 2
                }
            case "C":
                while i + 5 < numbers.count {
                    path.addCurve(to: CGPoint(x: numbers[i + 4], y: numbers[i + 5]),
                                  control1: CGPoint(x: numbers[i], y: numbers[i + 1]),
                                  control2: CGPoint(x: numbers[i + 2], y: numbers[i + 3]))
                    i += 6
                }
            case "Q":
                while i + 3 < numbers.count {
                    path.addQuadCurve(to: CGPoint(x: numbers[i + 2], y: numbers[i + 3]),
                                      control: CGPoint(x: numbers[i], y: numbers[i + 1]))
                    i += 4
                }
            case "Z", "z":
                path.closeSubpath()
            default:
                break
            }
            numbers.removeAll(keepingCapacity: true)
        }

        var token = ""
        func endToken() {
            if !token.isEmpty, let v = Double(token) { numbers.append(CGFloat(v)) }
            token = ""
        }
        for ch in d {
            if ch.isLetter && ch != "e" && ch != "E" {
                endToken(); flush(); command = ch
                if ch == "Z" || ch == "z" { flush() }
            } else if ch == " " || ch == "," {
                endToken()
            } else if ch == "-" && !token.isEmpty && !token.hasSuffix("e") {
                endToken(); token = "-"
            } else {
                token.append(ch)
            }
        }
        endToken(); flush()
        cache[d] = path
        return path
    }
}
