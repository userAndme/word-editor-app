import SwiftUI

enum AppTheme {
    static let blue = Color(red: 0.07, green: 0.34, blue: 0.92)
    static let deepBlue = Color(red: 0.04, green: 0.16, blue: 0.42)
    static let ink = Color(red: 0.06, green: 0.08, blue: 0.14)
    static let muted = Color(red: 0.42, green: 0.47, blue: 0.56)
    static let line = Color(red: 0.88, green: 0.91, blue: 0.95)
    static let surface = Color.white
    static let background = LinearGradient(
        colors: [
            Color(red: 0.95, green: 0.98, blue: 1.0),
            Color(red: 0.99, green: 1.0, blue: 0.98)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}
