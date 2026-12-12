import SwiftUI
import SquadCore

/// Compact dual circular progress rings rendered inside the left sidebar footer.
/// Hovering either ring reveals a HUD popover with horizontal bars for every real metric.
struct SidebarSubscriptionRingsView: View {
    @ObservedObject var viewModel: WorkspaceViewModel
    @State private var hoveredProvider: ProviderKind?
    @State private var hoverDismissWork: DispatchWorkItem?

    var body: some View {
        let theme = viewModel.activeTheme
        let snapshot = viewModel.usageSnapshot

        HStack(spacing: 8) {
            compactRing(
                provider: .claude,
                summary: snapshot.summaries[.claude],
                defaultGradient: LinearGradient(
                    colors: [Color(hex: "#D97757"), Color(hex: "#F59E0B")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                accentHex: "#D97757",
                theme: theme
            )

            compactRing(
                provider: .gemini,
                summary: snapshot.summaries[.gemini],
                defaultGradient: LinearGradient(
                    colors: [Color(hex: "#4285F4"), Color(hex: "#A855F7")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                accentHex: "#4285F4",
                theme: theme
            )
        }
    }

    private func compactRing(
        provider: ProviderKind,
        summary: ProviderUsageSummary?,
        defaultGradient: LinearGradient,
        accentHex: String,
        theme: AppTheme
    ) -> some View {
        let s = summary ?? fallbackSummary(for: provider)
        let usedFraction = s.primaryUsedFraction
        let isHovered = hoveredProvider == provider
        let ringStroke: AnyShapeStyle = {
            if usedFraction >= 0.90 {
                return AnyShapeStyle(Color(hex: "#EF4444"))
            }
            if usedFraction >= 0.75 {
                return AnyShapeStyle(Color(hex: "#F59E0B"))
            }
            return AnyShapeStyle(defaultGradient)
        }()

        return ZStack(alignment: .topTrailing) {
            ZStack {
                Circle()
                    .stroke(theme.borderColor.opacity(0.65), lineWidth: 3)

                if s.isLiveQuota || usedFraction > 0 {
                    Circle()
                        .trim(from: 0, to: CGFloat(max(0.03, usedFraction)))
                        .stroke(ringStroke, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }

                ProviderLogoView(
                    provider: provider,
                    size: 11,
                    tint: Color(hex: accentHex)
                )
            }
            .frame(width: 26, height: 26)

            if s.statusBanner != nil && !s.isLiveQuota {
                Circle()
                    .fill(Color(hex: "#F59E0B"))
                    .frame(width: 6, height: 6)
                    .overlay(Circle().stroke(theme.sidebarColor, lineWidth: 1))
                    .offset(x: 1, y: -1)
            }
        }
        .scaleEffect(isHovered ? 1.08 : 1.0)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .contentShape(Circle())
        .help("\(provider.displayName): \(s.primaryDisplayLabel)")
        .onHover { hovering in
            hoverDismissWork?.cancel()
            if hovering {
                hoveredProvider = provider
            } else {
                let work = DispatchWorkItem {
                    if hoveredProvider == provider {
                        hoveredProvider = nil
                    }
                }
                hoverDismissWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
            }
        }
        .popover(isPresented: Binding(
            get: { hoveredProvider == provider },
            set: { newValue in
                if !newValue && hoveredProvider == provider {
                    hoveredProvider = nil
                }
            }
        ), arrowEdge: .top) {
            AgentMetricsHoverHUD(
                provider: provider,
                summary: s,
                accentHex: accentHex,
                theme: theme,
                onHoverInside: { inside in
                    hoverDismissWork?.cancel()
                    if !inside {
                        let work = DispatchWorkItem {
                            if hoveredProvider == provider {
                                hoveredProvider = nil
                            }
                        }
                        hoverDismissWork = work
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
                    }
                },
                onRefresh: {
                    viewModel.refreshUsageMetrics(forceLive: true)
                },
                onLaunch: {
                    if let profile = viewModel.settings.subscriptionProfiles.first(where: { $0.provider == provider && $0.isEnabled })
                        ?? viewModel.settings.subscriptionProfiles.first(where: { $0.provider == .antigravity && $0.isEnabled }) {
                        hoveredProvider = nil
                        viewModel.launchSubscriptionProfile(profile)
                    }
                }
            )
        }
    }

    private func fallbackSummary(for provider: ProviderKind) -> ProviderUsageSummary {
        ProviderUsageSummary(
            provider: provider,
            fiveHourTokens: 0,
            fiveHourMessages: 0,
            fiveHourMessageLimit: provider == .claude ? 45 : 120,
            sevenDayTokens: 0,
            sevenDayTokenLimit: provider == .claude ? 5_000_000 : 10_000_000,
            thirtyDayTokens: 0,
            thirtyDayCostUSD: 0,
            thirtyDaySessionCount: 0,
            monthlyBudgetUSD: provider == .claude ? 100 : 25,
            hasLocalData: false,
            primaryUsedFraction: 0,
            primaryDisplayLabel: "--",
            metricBars: [],
            isLiveQuota: false,
            statusBanner: nil,
            sourceDescription: "Syncing..."
        )
    }
}

private struct AgentMetricsHoverHUD: View {
    let provider: ProviderKind
    let summary: ProviderUsageSummary
    let accentHex: String
    let theme: AppTheme
    let onHoverInside: (Bool) -> Void
    let onRefresh: () -> Void
    let onLaunch: () -> Void

    var body: some View {
        let accent = Color(hex: accentHex)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ProviderLogoView(provider: provider, size: 16, tint: accent)
                Text("\(provider.displayName) Usage")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(theme.fgColor)
                Spacer()
                Text(summary.isLiveQuota ? "LIVE" : "LOCAL")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .foregroundColor(summary.isLiveQuota ? Color(hex: "#22C55E") : theme.mutedFgColor)
                    .background(
                        Capsule().fill((summary.isLiveQuota ? Color(hex: "#22C55E") : theme.mutedFgColor).opacity(0.16))
                    )
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5))
                        .foregroundColor(theme.mutedFgColor)
                }
                .buttonStyle(.plain)
                .help("Refresh live quota")
            }

            if let banner = summary.statusBanner, !banner.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundColor(Color(hex: "#F59E0B"))
                    Text(banner)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(theme.fgColor)
                        .lineLimit(2)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(hex: "#F59E0B").opacity(0.14))
                )
            }

            Divider().overlay(theme.borderColor)

            if summary.metricBars.isEmpty {
                Text("No usage data detected yet for \(provider.displayName).")
                    .font(.system(size: 11))
                    .foregroundColor(theme.mutedFgColor)
                    .padding(.vertical, 6)
            } else {
                ForEach(summary.metricBars) { bar in
                    metricBarRow(bar: bar)
                }
            }

            Divider().overlay(theme.borderColor)

            HStack(spacing: 8) {
                Text(summary.sourceDescription.isEmpty ? "Local telemetry" : summary.sourceDescription)
                    .font(.system(size: 9.5))
                    .foregroundColor(theme.subtleFgColor)
                    .lineLimit(1)

                Spacer()

                Button("Start Session", action: onLaunch)
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.mini)
            }
        }
        .padding(12)
        .frame(width: 280)
        .background(theme.panelColor)
        .onHover(perform: onHoverInside)
    }

    private func metricBarRow(bar: ProviderMetricBar) -> some View {
        let barColor: Color = {
            if bar.progress >= 0.90 { return Color(hex: "#EF4444") }
            if bar.progress >= 0.75 { return Color(hex: "#F59E0B") }
            return Color(hex: bar.accentHex)
        }()

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(bar.label)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(theme.mutedFgColor)
                    .lineLimit(1)
                Spacer()
                Text(bar.valueText)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(theme.fgColor)
                    .lineLimit(1)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(theme.borderColor.opacity(0.55))
                    Capsule()
                        .fill(barColor)
                        .frame(width: max(bar.progress > 0 ? 4 : 0, geo.size.width * CGFloat(bar.progress)))
                }
            }
            .frame(height: 6)

            if let subtitle = bar.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 9.5))
                    .foregroundColor(theme.subtleFgColor)
            }
        }
    }
}
