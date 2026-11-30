import AppIntents
import Foundation
import WidgetKit

/// iOS 17+ 小组件交互式原地刷新按钮（零权限、零 App Group，直接触发 WidgetKit 刷新当前设备状态）
public struct RefreshBaroWidgetIntent: AppIntent {
    public static let title: LocalizedStringResource = "刷新 Baro 状态"
    public static let description = IntentDescription("立即重新采集设备内存、存储、电量与热状态。")
    public static let isDiscoverable: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadTimelines(ofKind: "BaroVitalsWidget")
        return .result()
    }
}
