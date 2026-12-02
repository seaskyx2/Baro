import AVFoundation
import CoreMedia
import CoreTelephony
import Foundation
import GameController
import UIKit
import VideoToolbox

/// 零权限读取屏幕显示状态（亮度/色域/EDR）、音频链路与编解码、外接外设与蜂窝无线制式
@MainActor
public final class MobileMediaDisplayCollector {
    private let telephonyInfo = CTTelephonyNetworkInfo()
    private static let cachedCodecSupport: MobileCodecSupport = {
        let av1Codec = CMVideoCodecType(0x61763031) // 'av01'
        return MobileCodecSupport(
            av1: VTIsHardwareDecodeSupported(av1Codec),
            hevc: VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC),
            proRes: VTIsHardwareDecodeSupported(kCMVideoCodecType_AppleProRes422)
        )
    }()

    public init() {}

    public func sampleConnectedPeripherals() -> MobileConnectedPeripheralsSnapshot {
        let controllers = GCController.controllers().enumerated().map { idx, ctrl in
            let batteryPct: Int? = {
                guard let bat = ctrl.battery, bat.batteryLevel >= 0 else { return nil }
                return min(100, max(0, Int((Double(bat.batteryLevel) * 100.0).rounded())))
            }()
            let name = ctrl.vendorName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = (name?.isEmpty == false ? name! : ctrl.productCategory)
            return MobileGameControllerInfo(
                id: "ctrl-\(idx)-\(displayName)",
                name: displayName,
                batteryPercent: batteryPct
            )
        }
        return MobileConnectedPeripheralsSnapshot(
            hasKeyboard: GCKeyboard.coalesced != nil,
            hasMouse: GCMouse.current != nil,
            controllers: controllers
        )
    }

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
        let channels = max(1, audioSession.outputNumberOfChannels)
        let ioBufferMs = max(0, audioSession.ioBufferDuration * 1_000.0)
        let outputLatencyMs = max(0, audioSession.outputLatency * 1_000.0)

        return MobileMediaDisplaySnapshot(
            brightnessPercent: brightnessPct,
            maxRefreshRateHz: maxFPS,
            isDisplayP3: isP3,
            currentEDRHeadroom: currentEDR,
            potentialEDRHeadroom: potentialEDR,
            audioOutputName: portName,
            audioOutputPortType: portType,
            outputVolumePercent: volumePct,
            audioSampleRateHz: sampleRate,
            audioOutputChannels: channels,
            audioIOBufferDurationMs: ioBufferMs,
            audioOutputLatencyMs: outputLatencyMs,
            codecSupport: Self.cachedCodecSupport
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
