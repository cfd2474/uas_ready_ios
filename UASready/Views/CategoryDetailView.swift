//
//  CategoryDetailView.swift
//  UASready
//
//  Full transparent rule audit for a single assessment category.
//

import SwiftUI

struct CategoryDetailView: View {
    let assessment: CategoryAssessment

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 14) {
                    CategoryIconView(category: assessment.category, size: 34)
                        .foregroundStyle(assessment.status.color)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(assessment.status.shortLabel)
                            .font(.title2.bold())
                            .foregroundStyle(assessment.status.color)
                        Text(assessment.summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(assessment.status.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))

                ForEach(assessment.ruleResults) { rule in
                    RuleAuditCard(rule: rule)
                }
            }
            .padding(16)
        }
        .navigationTitle(assessment.category.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}
