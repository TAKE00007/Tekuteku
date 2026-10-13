import Foundation

enum DateFormatting {
    static let narrowWeekday: Date.FormatStyle = {
        var style = Date.FormatStyle.dateTime
            .weekday(.narrow)
            .locale(Locale(identifier: "ja_JP"))
        
        style.calendar = Calendar(identifier: .gregorian)
        return style
    }()
}
