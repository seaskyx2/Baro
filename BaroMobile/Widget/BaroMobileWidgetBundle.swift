import SwiftUI
import WidgetKit

@main
struct BaroMobileWidgetBundle: WidgetBundle {
    var body: some Widget {
        BaroVitalsWidget()
        BaroLiveActivityWidget()
    }
}

struct BaroVitalsWidget: Widget {
    let kind = "BaroVitalsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BaroWidgetProvider()) { entry in
            BaroWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Baro 晴雨表")
        .description("实时查看设备内存、存储、电量与系统热状态（纯只读、零权限）。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}
