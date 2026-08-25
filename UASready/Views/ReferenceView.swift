//
//  ReferenceView.swift
//  UASready
//
//  Ported from ui/screens/ReferenceScreen.kt — aviation-standard read-only checklists
//  with custom department SOP items, plus the 10-step Emergency Procedures SOP.
//

import SwiftUI

private enum ReferenceTab: String, CaseIterable, Identifiable {
    case checklists = "Checklists"
    case emergency = "Emergency Procedures"
    var id: String { rawValue }
}

/// Persists user-added checklist items (department-specific SOP additions).
@MainActor
@Observable
final class CustomChecklistStore {
    private static let storageKey = "uasready_custom_checklist_items"

    /// Custom items keyed by checklist category.
    private(set) var itemsByCategory: [ChecklistCategory: [ChecklistItem]] = [:]

    init() {
        load()
    }

    func addItem(title: String, description: String, isCritical: Bool, to category: ChecklistCategory) {
        let item = ChecklistItem(
            id: "custom_\(UUID().uuidString)",
            title: title,
            description: description,
            isCritical: isCritical)
        itemsByCategory[category, default: []].append(item)
        save()
    }

    func removeItem(id: String, from category: ChecklistCategory) {
        itemsByCategory[category]?.removeAll { $0.id == id }
        save()
    }

    func customItems(for category: ChecklistCategory) -> [ChecklistItem] {
        itemsByCategory[category] ?? []
    }

    private func save() {
        let raw = itemsByCategory.reduce(into: [String: [ChecklistItem]]()) { $0[$1.key.rawValue] = $1.value }
        if let data = try? JSONEncoder().encode(raw) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let raw = try? JSONDecoder().decode([String: [ChecklistItem]].self, from: data) else { return }
        itemsByCategory = raw.reduce(into: [:]) { result, entry in
            if let category = ChecklistCategory(rawValue: entry.key) {
                result[category] = entry.value
            }
        }
    }
}

struct ReferenceView: View {
    @State private var store = CustomChecklistStore()
    @State private var selectedTab: ReferenceTab = .checklists
    @State private var showAddItemSheet = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $selectedTab) {
                    ForEach(ReferenceTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                switch selectedTab {
                case .checklists:
                    ChecklistsSection(store: store)
                case .emergency:
                    EmergencySection()
                }
            }
            .navigationTitle("Reference")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if selectedTab == .checklists {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showAddItemSheet = true
                        } label: {
                            Label("Add Checklist Item", systemImage: "plus.circle.fill")
                        }
                    }
                }
            }
            .sheet(isPresented: $showAddItemSheet) {
                AddChecklistItemSheet(store: store)
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

// MARK: - Checklists

private struct ChecklistsSection: View {
    let store: CustomChecklistStore

    var body: some View {
        List {
            ForEach(ChecklistGroup.defaultChecklists) { group in
                Section {
                    ForEach(group.items) { item in
                        ChecklistItemRow(item: item, isCustom: false)
                    }
                    ForEach(store.customItems(for: group.category)) { item in
                        ChecklistItemRow(item: item, isCustom: true)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    store.removeItem(id: item.id, from: group.category)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    Text(group.title)
                } footer: {
                    if group.category == .postflight {
                        Text("Read-only operational checklist reference. Swipe custom items to delete.")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

private struct ChecklistItemRow: View {
    let item: ChecklistItem
    let isCustom: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.isCritical ? "exclamationmark.circle.fill" : "checkmark.circle")
                .foregroundStyle(item.isCritical ? .red : .secondary)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                    if item.isCritical {
                        Text("CRITICAL")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.red, in: Capsule())
                    }
                    if isCustom {
                        Text("CUSTOM")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.blue, in: Capsule())
                    }
                }
                if !item.description.isEmpty {
                    Text(item.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Add Custom Item

private struct AddChecklistItemSheet: View {
    let store: CustomChecklistStore
    @Environment(\.dismiss) private var dismiss

    @State private var category: ChecklistCategory = .preflight
    @State private var title = ""
    @State private var itemDescription = ""
    @State private var isCritical = false

    private let categories: [ChecklistCategory] = [.preflight, .launch, .postflight]

    var body: some View {
        NavigationStack {
            Form {
                Section("Checklist") {
                    Picker("Category", selection: $category) {
                        ForEach(categories, id: \.self) { cat in
                            Text(cat.title).tag(cat)
                        }
                    }
                }
                Section("Item") {
                    TextField("Title", text: $title)
                    TextField("Description (optional)", text: $itemDescription, axis: .vertical)
                        .lineLimit(2...4)
                    Toggle("Critical Item", isOn: $isCritical)
                }
                Section {
                    Text("Custom items are department-specific SOP additions and are saved on this device.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Add Checklist Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        store.addItem(
                            title: title.trimmingCharacters(in: .whitespaces),
                            description: itemDescription.trimmingCharacters(in: .whitespaces),
                            isCritical: isCritical,
                            to: category)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Emergency Procedures

private struct EmergencySection: View {
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Emergency Procedures SOP")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("10-step protocol. Review before every mission.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
                .padding(.vertical, 6)
                .listRowBackground(Rectangle().fill(Color.red.gradient))
            }

            Section {
                ForEach(EmergencyProcedure.defaultProcedures) { proc in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(proc.stepNumber)")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(proc.isCriticalWarning ? Color.red : Color.accentColor, in: Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(proc.title)
                                    .font(.subheadline.weight(.semibold))
                                if proc.isCriticalWarning {
                                    Text("CRITICAL")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(.red, in: Capsule())
                                }
                            }
                            Text(proc.description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

#Preview("Checklists") {
    ReferenceView()
}

#Preview("Emergency") {
    NavigationStack { EmergencySection() }
}
