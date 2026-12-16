import SwiftUI
import Charts

/// Daily activity bars (estimate) for the last seven days.
struct DailyBarsChart: View {
    var days: [DailyUsage]
    var budget: Double?
    var compact: Bool = false

    var body: some View {
        Chart {
            ForEach(days) { d in
                BarMark(x: .value("Day", d.day, unit: .day),
                        y: .value("% of weekly", d.consumedPercent))
                    .foregroundStyle(LinearGradient(colors: PulseTheme.dailyColors, startPoint: .bottom, endPoint: .top))
                    .cornerRadius(compact ? 2 : 6)
            }
            if let budget, budget > 0 {
                RuleMark(y: .value("Even pace", budget))
                    .foregroundStyle(Color.secondary.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .trailing) {
                        if !compact {
                            Text("even pace").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: compact ? 2 : 4)) { v in
                AxisGridLine().foregroundStyle(Color.secondary.opacity(0.2))
                AxisValueLabel { if let d = v.as(Double.self) { Text("\(Int(d))%") } }
            }
        }
    }
}

/// Utilisation over time for one window (server-reported values).
struct UtilizationLineChart: View {
    var points: [SeriesPoint]
    var colors: [Color]
    var compact: Bool = false

    var body: some View {
        Chart {
            ForEach(points) { p in
                AreaMark(x: .value("Time", p.date), y: .value("Used", p.value))
                    .foregroundStyle(LinearGradient(colors: [colors[1].opacity(0.35), colors[1].opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", p.date), y: .value("Used", p.value))
                    .foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .lineStyle(StrokeStyle(lineWidth: compact ? 1.4 : 1.8, lineCap: .round))
                    .interpolationMethod(.monotone)
            }
            if let last = points.last, !compact {
                PointMark(x: .value("Time", last.date), y: .value("Used", last.value))
                    .foregroundStyle(Color.primary)
                    .symbolSize(40)
            }
        }
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 50, 100]) { v in
                AxisGridLine().foregroundStyle(Color.secondary.opacity(0.2))
                AxisValueLabel { if let d = v.as(Double.self) { Text("\(Int(d))%") } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: compact ? 3 : 6)) { _ in
                AxisValueLabel(format: compact ? .dateTime.weekday(.abbreviated) : .dateTime.weekday(.abbreviated).hour())
            }
        }
    }
}
