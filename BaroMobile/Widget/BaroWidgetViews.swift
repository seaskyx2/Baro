import AppIntents
import SwiftUI
import WidgetKit

struct BaroWidgetEntryView: View {
    let entry: BaroWidgetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            case .systemLarge:
                largeView
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryRectangular:
                accessoryRectangularView
            case .accessoryInline:
                accessoryInlineView
            default:
                mediumView
            }
        }
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }

    @ViewBuilder
    private var widgetBackground: some View {
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            Color.clear
        default:
            let topColor: Color = {
                switch entry.health.level {
                case .calm:
                    return colorScheme == .dark
                        ? Color(red: 0.06, green: 0.16, blue: 0.28)
                        : Color(red: 0.88, green: 0.94, blue: 0.99)
                case .moderate:
                    return colorScheme == .dark
                        ? Color(red: 0.21, green: 0.14, blue: 0.06)
                        : Color(red: 0.99, green: 0.94, blue: 0.87)
                case .elevated:
                    return colorScheme == .dark
                        ? Color(red: 0.24, green: 0.08, blue: 0.09)
                        : Color(red: 0.99, green: 0.90, blue: 0.90)
                }
            }()
            let bottomColor = colorScheme == .dark
                ? Color(red: 0.05, green: 0.07, blue: 0.12)
                : Color(red: 0.96, green: 0.97, blue: 0.99)

            LinearGradient(
                colors: [topColor, bottomColor],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var refreshTimeString: String {
        entry.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }

    private var refreshButton: some View {
        Button(intent: RefreshBaroWidgetIntent()) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(Color.primary.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain)
    }

    private var networkBadgeLabel: String {
        let net = entry.snapshot.network
        if !net.isConnected {
            return MobileL10n.t("离线", "Offline", lang: entry.language)
        }
        let base = MobileL10n.networkTypeTitle(net.connectionType, lang: entry.language)
        return net.isVPNActive ? "\(base) · VPN" : base
    }

    private func batteryBadgeLabel(_ bat: MobileBatteryThermalSnapshot) -> String {
        switch bat.batteryState {
        case .simulator: return "SIM"
        case .unknown: return "--"
        default: return "\(Int(bat.batteryPercent.rounded()))%"
        }
    }

    private func storageFreeLabel(_ storage: MobileStorageSnapshot, lang: MobileResolvedLanguage, compact: Bool = false) -> String {
        guard storage.totalBytes > 0 else { return "--" }
        let size = MobileByteFormatter.storageSize(storage.importantAvailableBytes)
        if compact {
            return MobileL10n.t("余 \(size)", "\(size) Free", lang: lang)
        }
        return MobileL10n.t("剩余 \(size)", "\(size) Free", lang: lang)
    }

    // MARK: - Small

    private var smallView: some View {
        let mem = entry.snapshot.memory
        let storage = entry.snapshot.storage
        let bat = entry.snapshot.batteryThermal
        let lang = entry.language

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                BarometerDialGlyph(stress: entry.health.needleStress, level: entry.health.level)
                    .frame(width: 20, height: 20)
                    .widgetAccentable()
                Text("Baro")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                refreshButton
            }

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                MobileCircularGaugeView(
                    progress: mem.usedPercent / 100.0,
                    tint: BaroMobilePalette.memoryApp,
                    lineWidth: 5,
                    centerLabel: "\(Int(mem.usedPercent.rounded()))%",
                    centerFontSize: 12
                )
                .frame(width: 48, height: 48)
                .widgetAccentable()

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(MobileL10n.t("内存", "RAM", lang: lang))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(MobileByteFormatter.memorySize(mem.usedBytes))
                        .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(BaroMobilePalette.thermalColor(for: bat.thermalLevel))
                            .frame(width: 6, height: 6)
                        Text(MobileL10n.thermalShortName(bat.thermalLevel, lang: lang))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(BaroMobilePalette.thermalColor(for: bat.thermalLevel))
                    }
                }
            }

            Spacer(minLength: 0)

            HStack {
                Text(storageFreeLabel(storage, lang: lang, compact: true))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(storageAccentColor(for: storage))
                    .lineLimit(1)
                Spacer()
                Text(batteryBadgeLabel(bat))
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(refreshTimeString)
                    .font(.system(size: 9.5).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(2)
    }

    // MARK: - Medium

    private var mediumView: some View {
        let mem = entry.snapshot.memory
        let storage = entry.snapshot.storage
        let bat = entry.snapshot.batteryThermal
        let lang = entry.language

        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    BarometerDialGlyph(stress: entry.health.needleStress, level: entry.health.level)
                        .frame(width: 22, height: 22)
                        .widgetAccentable()
                    Text(entry.spec.deviceModelName)
                        .font(.system(size: 12, weight: .bold))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                MobileCircularGaugeView(
                    progress: mem.usedPercent / 100.0,
                    tint: BaroMobilePalette.memoryApp,
                    lineWidth: 6,
                    centerLabel: "\(Int(mem.usedPercent.rounded()))%",
                    centerFontSize: 14
                )
                .frame(width: 56, height: 56)
                .widgetAccentable()

                Spacer(minLength: 0)

                HStack(spacing: 4) {
                    Circle()
                        .fill(BaroMobilePalette.healthColor(for: entry.health.level))
                        .frame(width: 6, height: 6)
                    Text(networkBadgeLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .privacySensitive()
                }
            }
            .frame(width: 112, alignment: .leading)

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(entry.health.message)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Text(refreshTimeString)
                        .font(.system(size: 9.5).monospacedDigit())
                        .foregroundStyle(.tertiary)
                    refreshButton
                }

                metricBarRow(
                    title: MobileL10n.t("内存", "RAM", lang: lang),
                    value: "\(MobileByteFormatter.memorySize(mem.usedBytes)) / \(MobileByteFormatter.memorySize(mem.totalBytes))",
                    ratio: mem.usedPercent / 100.0,
                    tint: BaroMobilePalette.memoryApp
                )
                metricBarRow(
                    title: MobileL10n.t("存储", "Storage", lang: lang),
                    value: storageFreeLabel(storage, lang: lang, compact: true),
                    ratio: storage.usedPercent / 100.0,
                    tint: storageBarColor(for: storage)
                )
                metricBarRow(
                    title: MobileL10n.t("电量热态", "Power", lang: lang),
                    value: "\(batteryBadgeLabel(bat)) · \(MobileL10n.thermalShortName(bat.thermalLevel, lang: lang))",
                    ratio: bat.batteryState == .unknown ? 0 : bat.batteryPercent / 100.0,
                    tint: BaroMobilePalette.thermalColor(for: bat.thermalLevel)
                )
            }
        }
        .padding(2)
    }

    // MARK: - Large

    private var largeView: some View {
        let mem = entry.snapshot.memory
        let storage = entry.snapshot.storage
        let bat = entry.snapshot.batteryThermal
        let lang = entry.language
        let totalMem = max(1.0, Double(mem.totalBytes))

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                BarometerDialGlyph(stress: entry.health.needleStress, level: entry.health.level)
                    .frame(width: 30, height: 30)
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(entry.spec.deviceModelName) · \(entry.spec.chipName)")
                        .font(.system(size: 13.5, weight: .bold))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(BaroMobilePalette.healthColor(for: entry.health.level))
                            .frame(width: 6.5, height: 6.5)
                        Text(entry.health.message)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Text(refreshTimeString)
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.tertiary)
                refreshButton
            }

            Divider().opacity(0.3)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(MobileL10n.t("统一内存", "Memory", lang: lang), systemImage: "memorychip")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(MobileByteFormatter.memorySize(mem.usedBytes)) / \(MobileByteFormatter.memorySize(mem.totalBytes))")
                        .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                }
                MobileSegmentedBarView(
                    segments: [
                        MobileMemorySegment(id: "app", ratio: Double(mem.appBytes) / totalMem, color: BaroMobilePalette.memoryApp),
                        MobileMemorySegment(id: "wired", ratio: Double(mem.wiredBytes) / totalMem, color: BaroMobilePalette.memoryWired),
                        MobileMemorySegment(id: "comp", ratio: Double(mem.compressedBytes) / totalMem, color: BaroMobilePalette.memoryCompressed)
                    ],
                    height: 8
                )
                Text(MobileL10n.t(
                    "活跃 \(MobileByteFormatter.memorySize(mem.appBytes)) · 联动 \(MobileByteFormatter.memorySize(mem.wiredBytes)) · 压缩 \(MobileByteFormatter.memorySize(mem.compressedBytes))",
                    "App \(MobileByteFormatter.memorySize(mem.appBytes)) · Wired \(MobileByteFormatter.memorySize(mem.wiredBytes)) · Comp \(MobileByteFormatter.memorySize(mem.compressedBytes))",
                    lang: lang
                ))
                .font(.system(size: 10.5).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(MobileL10n.t("本机存储", "Storage", lang: lang), systemImage: "internaldrive")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(storageFreeLabel(storage, lang: lang, compact: false))
                        .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(storageAccentColor(for: storage))
                }
                MobileThinProgressBar(ratio: storage.usedPercent / 100.0, tint: storageBarColor(for: storage), height: 7)
                Text(
                    storage.totalBytes > 0
                    ? "\(MobileByteFormatter.storageSize(storage.usedBytes)) / \(MobileByteFormatter.storageSize(storage.totalBytes)) (\(Int(storage.usedPercent.rounded()))%)"
                    : "--"
                )
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            // 4 级热状态条 + 网络通道
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(MobileL10n.t("机身热态", "Thermal", lang: lang) + ": " + MobileL10n.thermalDisplayName(bat.thermalLevel, lang: lang))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(BaroMobilePalette.thermalColor(for: bat.thermalLevel))
                    Spacer()
                    Text(networkBadgeLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .privacySensitive()
                }
                thermalScaleBar(level: bat.thermalLevel)
            }

            Spacer(minLength: 0)

            HStack(spacing: 12) {
                HStack(spacing: 5) {
                    Image(systemName: bat.batteryState == .charging ? "battery.100percent.bolt" : "battery.75percent")
                        .foregroundStyle(BaroMobilePalette.batteryHealthy)
                    Text(bat.batteryState == .simulator ? "Simulator" : batteryBadgeLabel(bat))
                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                }
                if bat.isLowPowerMode {
                    Text(MobileL10n.t("低电量模式", "Low Power", lang: lang))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
                }
                Spacer()
                Text("Up \(MobileByteFormatter.uptime(entry.snapshot.uptimeSeconds))")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .privacySensitive()
            }
        }
        .padding(4)
    }

    // MARK: - Lock Screen Accessories

    private var accessoryCircularView: some View {
        let pct = entry.snapshot.memory.usedPercent
        return Gauge(value: pct, in: 0...100) {
            Text("RAM")
        } currentValueLabel: {
            Text("\(Int(pct.rounded()))%")
                .font(.system(size: 11, weight: .bold).monospacedDigit())
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
    }

    private var accessoryRectangularView: some View {
        let mem = entry.snapshot.memory
        let storage = entry.snapshot.storage
        let bat = entry.snapshot.batteryThermal
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "barometer")
                    .widgetAccentable()
                Text("Baro · \(MobileL10n.thermalShortName(bat.thermalLevel, lang: entry.language))")
                    .font(.system(size: 12, weight: .bold))
            }
            Text("RAM \(MobileByteFormatter.memorySize(mem.usedBytes)) (\(Int(mem.usedPercent.rounded()))%)")
                .font(.system(size: 11).monospacedDigit())
            Text("\(storageFreeLabel(storage, lang: entry.language, compact: true)) · \(batteryBadgeLabel(bat))")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .privacySensitive()
    }

    private var accessoryInlineView: some View {
        let memPct = Int(entry.snapshot.memory.usedPercent.rounded())
        let freeStr = entry.snapshot.storage.totalBytes > 0
            ? MobileByteFormatter.storageSize(entry.snapshot.storage.importantAvailableBytes)
            : "--"
        return Label("RAM \(memPct)% · \(freeStr)", systemImage: "barometer")
            .privacySensitive()
    }

    private func metricBarRow(title: String, value: String, ratio: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value)
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .lineLimit(1)
            }
            MobileThinProgressBar(ratio: ratio, tint: tint, height: 5.5)
        }
    }

    private func thermalScaleBar(level: MobileThermalLevel) -> some View {
        let tiers: [(MobileThermalLevel, Color)] = [
            (.nominal, BaroMobilePalette.thermalColor(for: .nominal)),
            (.fair, BaroMobilePalette.thermalColor(for: .fair)),
            (.serious, BaroMobilePalette.thermalColor(for: .serious)),
            (.critical, BaroMobilePalette.thermalColor(for: .critical))
        ]
        return HStack(spacing: 4) {
            ForEach(tiers, id: \.0.rawValue) { tier, color in
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(tier <= level ? color : Color.primary.opacity(0.10))
                    .frame(height: 5.5)
            }
        }
    }

    private func storageBarColor(for storage: MobileStorageSnapshot) -> Color {
        guard storage.totalBytes > 0 else { return BaroMobilePalette.storage }
        if storage.importantAvailableBytes < 8_000_000_000 || storage.usedPercent >= 95.0 {
            return BaroMobilePalette.healthColor(for: .elevated)
        }
        if storage.importantAvailableBytes < 15_000_000_000 || storage.usedPercent >= 90.0 {
            return BaroMobilePalette.healthColor(for: .moderate)
        }
        return BaroMobilePalette.storage
    }

    private func storageAccentColor(for storage: MobileStorageSnapshot) -> Color {
        guard storage.totalBytes > 0 else { return .secondary }
        if storage.importantAvailableBytes < 8_000_000_000 || storage.usedPercent >= 95.0 {
            return BaroMobilePalette.healthColor(for: .elevated)
        }
        if storage.importantAvailableBytes < 15_000_000_000 || storage.usedPercent >= 90.0 {
            return BaroMobilePalette.healthColor(for: .moderate)
        }
        return .secondary
    }
}
