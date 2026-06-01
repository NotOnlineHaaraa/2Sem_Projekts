import WidgetKit
import SwiftUI

// ⚠️ This file belongs to the CharExtension target only
@main
struct CharBundle: WidgetBundle {
    var body: some Widget {
        Char()
        CharLiveActivity()
    }
}
