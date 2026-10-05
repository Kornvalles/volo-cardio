import WidgetKit
import SwiftUI

@main
struct VO2MaxWidgetBundle: WidgetBundle {
    var body: some Widget {
        VO2MaxComplication()
        if #available(watchOS 26.0, *) {
            VO2MaxControl()
        }
    }
}
