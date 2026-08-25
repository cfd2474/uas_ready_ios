//
//  Components.swift
//  UASready
//
//  Reusable presentation components (status banner, metric card, rule audit card).
//

import SwiftUI

/// Large headline verdict banner shown at the top of the assessment.
struct StatusBanner: View {
    let status: AssessmentStatus
    let headline: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: status.systemImage)
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 4) {
                Text(status.shortLabel)
                    .font(.title.bold())
                    .foregroundStyle(.white)
                Text(headline)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(status.color.gradient, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// Compact metric summary card used in the telemetry grid.
struct MetricSummaryCard: View {
    let title: String
    let value: String
    let subtitle: String
    let systemImage: String
    var status: AssessmentStatus? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: systemImage)
                    .foregroundStyle(status?.color ?? .accentColor)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let status {
                    Circle().fill(status.color).frame(width: 10, height: 10)
                }
            }
            Text(value)
                .font(.title3.bold())
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Category summary row (tappable to reveal the full rule audit).
struct CategoryRow: View {
    let assessment: CategoryAssessment

    var body: some View {
        HStack(spacing: 14) {
            CategoryIconView(category: assessment.category, size: 20)
                .foregroundStyle(assessment.status.color)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(assessment.category.displayName)
                    .font(.subheadline.weight(.semibold))
                Text(assessment.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Text(assessment.status.shortLabel)
                .font(.caption2.bold())
                .foregroundStyle(assessment.status.color)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(assessment.status.color.opacity(0.15), in: Capsule())
        }
        .padding(.vertical, 4)
    }
}

/// Detailed transparent audit card for a single evaluated rule.
struct RuleAuditCard: View {
    let rule: RuleResult

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: rule.status.systemImage)
                    .foregroundStyle(rule.status.color)
                Text(rule.title)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                if rule.isForecastDerived {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 12) {
                labeled("Measured", rule.inputValueFormatted)
                Divider().frame(height: 28)
                labeled("Threshold", rule.thresholdFormatted)
            }
            Text(rule.explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .leading) {
            Rectangle().fill(rule.status.color)
                .frame(width: 4)
                .clipShape(RoundedRectangle(cornerRadius: 2))
        }
    }

    private func labeled(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.caption.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
