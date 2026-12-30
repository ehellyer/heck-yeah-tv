//
//  CategoryPickerView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 2/8/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Choose Channels' category filter: "All Categories" first, then the list.  Picking one logs it and closes.
struct CategoryPickerView: View {
    @Binding var selectedCategory: ProgramCategory?
    let categories: [ProgramCategory]
    
    @Environment(\.dismiss) private var dismiss
    @Injected(\.analytics) private var analytics
    @FocusState private var focusedCategory: String?
    
    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    Button {
                        selectedCategory = nil
                        analytics.log(.categoryFilterApplied(categoryId: "all", categoryName: "All Categories"))
                        dismiss()
                    } label: {
                        HStack {
                            Text("All Categories")
                            Spacer()
                            if selectedCategory == nil {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(GuideColors.accent)
                            }
                        }
                        .foregroundStyle(.primary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .id("all_categories")
                    .focused($focusedCategory, equals: "all_categories")
                    
                    ForEach(categories) { category in
                        Button {
                            selectedCategory = category
                            analytics.log(.categoryFilterApplied(categoryId: category.rawValue, categoryName: category.displayName))
                            dismiss()
                        } label: {
                            HStack {
                                Text(category.localizedName)
                                Spacer()
                                if selectedCategory == category {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(GuideColors.accent)
                                }
                            }
                            .foregroundStyle(.primary)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(category.rawValue)
                        .focused($focusedCategory, equals: category.rawValue)
                    }
                } header: {
                    Text("Select Category")
                } footer: {
                    Text("Choose a category to filter available channels, or select 'All Categories' to show all.")
                }
                .settingsRowBackground()
            }
            .settingsFocusRoom()
            .settingsScreenBackground()
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    let targetId = selectedCategory?.rawValue ?? "all_categories"
                    proxy.scrollTo(targetId, anchor: .center)
#if os(tvOS)
                    focusedCategory = targetId
#endif
                }
            }
        }
        .settingsNavigationTitle("Category")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

// MARK: - Preview

#Preview {

    InjectedValues[\.analytics] = MockAnalyticsService()
    
    let categories = ProgramCategory.allCases.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    
    return TVPreviewView() {
        NavigationStack {
            CategoryPickerView(
                selectedCategory: .constant(nil),
                categories: categories
            )
        }
    }
}
