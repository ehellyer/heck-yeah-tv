//
//  CountryPickerView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 2/8/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Choose Channels' country filter, flags and all.  There's no "All Countries": a country is required, so nobody
/// accidentally loads the entire planet.  Picking one logs it and closes.
struct CountryPickerView: View {
    @Binding var selectedCountry: CountryCodeId
    let countries: [Country]
    
    @Environment(\.dismiss) private var dismiss
    @Injected(\.analytics) private var analytics
    @FocusState private var focusedCountry: CountryCodeId?
    
    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    ForEach(countries, id: \.code) { country in
                        Button {
                            selectedCountry = country.code
                            analytics.log(.countryFilterApplied(countryCode: country.code, countryName: country.name))
                            dismiss()
                        } label: {
                            HStack {
                                Text("\(country.flag) \(country.name)")
                                Spacer()
                                if selectedCountry == country.code {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(GuideColors.accent)
                                }
                            }
                            .foregroundStyle(.primary)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(country.code)
                        .focused($focusedCountry, equals: country.code)
                    }
                } header: {
                    Text("Select Country")
                } footer: {
                    Text("Choose a country to filter available channels.")
                }
                .settingsRowBackground()
            }
            .settingsFocusRoom()
            .settingsScreenBackground()
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    proxy.scrollTo(selectedCountry, anchor: .center)
#if os(tvOS)
                    focusedCountry = selectedCountry
#endif
                }
            }
        }
        .settingsNavigationTitle("Country")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
    }
}

#Preview {

    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    InjectedValues[\.analytics] = MockAnalyticsService()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let countries = swiftDataController.countries()
    
    return TVPreviewView() {
        NavigationStack {
            CountryPickerView(
                selectedCountry: .constant("US"),
                countries: countries
            )
        }
    }
}
