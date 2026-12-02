import Foundation
import QuartzCore

/// 基于 CADisplayLink 的按需窗口实测帧率探针（仅在显示卡片展开且 App 处于前台活跃时运行）
@MainActor
public final class MobileDisplayFPSProbe: ObservableObject {
    @Published public private(set) var currentFPS: Double = 0
    @Published public private(set) var isRunning: Bool = false

    @MainActor
    private final class DisplayLinkProxy: NSObject {
        weak var owner: MobileDisplayFPSProbe?

        @objc func onFrame(_ link: CADisplayLink) {
            guard let owner else {
                link.invalidate()
                return
            }
            owner.handleFrame(timestamp: link.timestamp)
        }
    }

    private var displayLink: CADisplayLink?
    private nonisolated(unsafe) var rawDisplayLink: CADisplayLink?
    private var proxy: DisplayLinkProxy?
    private var frameCount = 0
    private var windowStartTimestamp: CFTimeInterval = 0

    public init() {}

    deinit {
        rawDisplayLink?.invalidate()
        rawDisplayLink = nil
    }

    public func start(maxFPS: Int) {
        guard displayLink == nil else { return }
        let targetProxy = DisplayLinkProxy()
        targetProxy.owner = self
        let link = CADisplayLink(target: targetProxy, selector: #selector(DisplayLinkProxy.onFrame(_:)))
        let peak = Float(max(60, maxFPS))
        // 仅允许最高上限到屏幕峰值（不设置 preferred=peak），避免探针自身强迫 ProMotion 锁满 120Hz 造成测量失真与额外耗电
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: peak)
        link.add(to: .main, forMode: .common)

        proxy = targetProxy
        displayLink = link
        rawDisplayLink = link
        frameCount = 0
        windowStartTimestamp = 0
        currentFPS = 0
        isRunning = true
    }

    public func stop() {
        displayLink?.invalidate()
        displayLink = nil
        rawDisplayLink = nil
        proxy = nil
        frameCount = 0
        windowStartTimestamp = 0
        isRunning = false
    }

    private func handleFrame(timestamp: CFTimeInterval) {
        if windowStartTimestamp == 0 {
            windowStartTimestamp = timestamp
            frameCount = 0
            return
        }
        let elapsed = timestamp - windowStartTimestamp
        // 过滤后台切换/长时间挂起导致的异常跨帧窗口，避免除出接近 0 Hz 的错误读数
        guard elapsed > 0, elapsed <= 1.5 else {
            windowStartTimestamp = timestamp
            frameCount = 0
            return
        }
        frameCount += 1
        if elapsed >= 0.3 {
            currentFPS = Double(frameCount) / elapsed
            frameCount = 0
            windowStartTimestamp = timestamp
        }
    }
}
