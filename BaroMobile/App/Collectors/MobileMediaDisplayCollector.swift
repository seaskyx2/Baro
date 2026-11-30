import AVFoundation
import CoreTelephony
import Foundation
import UIKit

/// 零权限读取屏幕显示状态（亮度/色域/EDR）、音频输出路由与蜂窝无线制式
@MainActor
public final class MobileMediaDisplayCollector {
    private let telephonyInfo = CTTelephonyNetworkInfo()

    public init() {}

    public func sample() -> MobileMediaDisplaySnapshot {
        let windowScenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = windowScenes.first(where: { $0.activationState == .foregroundActive })
            ?? windowScenes.first(where: { $0.activationState == .foregroundInactive })
            ?? windowScenes.first
        let screen = activeScene?.screen

        let brightnessPct = screen.map { min(100.0, max(0.0, Double($0.brightness) * 100.0)) } ?? -1
        let maxFPS = screen?.maximumFramesPerSecond ?? 60
        let isP3 = screen?.traitCollection.displayGamut == .P3
        let currentEDR = screen.map { Double($0.currentEDRHeadroom) } ?? 1.0
        let potentialEDR = screen.map { Double($0.potentialEDRHeadroom) } ?? 1.0

        let audioSession = AVAudioSession.sharedInstance()
        let firstOutput = audioSession.currentRoute.outputs.first
        let portName = firstOutput?.portName ?? "--"
        let portType = firstOutput?.portType.rawValue ?? ""
        let volumePct = min(100.0, max(0.0, Double(audioSession.outputVolume) * 100.0))
        let sampleRate = audioSession.sampleRate

        return MobileMediaDisplaySnapshot(
            brightnessPercent: brightnessPct,
            maxRefreshRateHz: maxFPS,
            isDisplayP3: isP3,
            currentEDRHeadroom: currentEDR,
            potentialEDRHeadroom: potentialEDR,
            audioOutputName: portName,
            audioOutputPortType: portType,
            outputVolumePercent: volumePct,
            audioSampleRateHz: sampleRate
        )
    }

    public func currentCellularRadioTech() -> String? {
        guard let map = telephonyInfo.serviceCurrentRadioAccessTechnology, !map.isEmpty else {
            return nil
        }
        if let primaryID = telephonyInfo.dataServiceIdentifier,
           let tech = map[primaryID],
           let parsed = MobileNetworkCollector.classifyRadioAccessTechnology(tech) {
            return parsed
        }
        for raw in map.values {
            if let parsed = MobileNetworkCollector.classifyRadioAccessTechnology(raw) {
                return parsed
            }
        }
        return nil
    }
}
