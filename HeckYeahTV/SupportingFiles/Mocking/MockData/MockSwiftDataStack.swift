//
//  MockSwiftDataStack.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/6/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation
import Hellfire
import SwiftData

/// Errors that can occur during mock data loading
enum MockDataPersistenceError: LocalizedError {
    case fileNotFound(fileName: String, extension: String)
    case dataLoadingFailed(fileName: String, underlyingError: Error)
    case contextSaveFailed(underlyingError: Error)
    case invalidData(fileName: String, reason: String)

    var errorDescription: String? {
        switch self {
        case .fileNotFound(let fileName, let ext):
            return "File not found: \(fileName).\(ext)"
        case .dataLoadingFailed(let fileName, let error):
            return "Failed to load data from \(fileName): \(error)"
        case .contextSaveFailed(let error):
            return "Failed to save mock data context: \(error)"
        case .invalidData(let fileName, let reason):
            return "Invalid data in \(fileName): \(reason)"
        }
    }
}

/// Builds an IN-MEMORY mock SwiftDataStack for previews.
@MainActor
final class MockSwiftDataStack: SwiftDataStackProvider {

    //MARK: - Internal API - SwiftDataProvider implementation

    /// MainActor singleton instance.
    static let shared = MockSwiftDataStack()

    /// Model Container.
    let container: ModelContainer

    /// MainActor UI ModelContext.  (Autosave enabled)
    let viewContext: ModelContext

    //MARK: - Private API

    private init() {

        let schema = Schema(versionedSchema: HeckYeahSchema.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: schema, configurations: config)

        self.container = container
        self.viewContext = ModelContext(container)

        loadMockData()
    }

    /// Moves the mock programs so the guide always shows "today".
    ///
    /// The earliest start time is moved to today's date at the same local time of day, and every program is shifted by that same number of seconds.
    /// Each program keeps its duration and its position relative to the other programs.  The programs are updated in place.
    private static func shiftProgramsToToday(
        _ programs: [ChannelProgram],
        now: Date = .now
    ) {
        guard let minStartTime = programs.map(\.startTime).min() else { return }

        let calendar = Calendar.current
        let time = calendar.dateComponents(
            [.hour, .minute, .second],
            from: minStartTime
        )
        guard
            let minStartTimeToday = calendar.date(
                bySettingHour: time.hour ?? 0,
                minute: time.minute ?? 0,
                second: time.second ?? 0,
                of: now
            )
        else { return }
        let startDelta = minStartTimeToday.timeIntervalSince(minStartTime)

        for program in programs {
            let duration = program.endTime.timeIntervalSince(program.startTime)
            program.startTime = program.startTime.addingTimeInterval(startDelta)
            program.endTime = program.startTime.addingTimeInterval(duration)
        }
    }

    private func loadMockData() {
        do {
            logDebug(
                "MockDataPersistence Init starting...  (‼️ Memory Storage Only ‼️)"
            )

            let mockCountries: [Country] = try loadMockDataFromFile(
                fileName: "MockCountries",
                ext: "json"
            )
            mockCountries.forEach(viewContext.insert)
            logDebug("\(mockCountries.count) countries loaded")

            // The IPTV provider is created in code (id 1).  The tuner providers in the mock file use ids 2 and up.
            let iptvProvider = try ChannelProvider.iptvOrgProvider(
                in: viewContext
            )

            let mockTuners: [ChannelProvider] = try loadMockDataFromFile(
                fileName: "MockTunerDevices",
                ext: "json"
            )
            mockTuners.forEach(viewContext.insert)
            logDebug("\(mockTuners.count) tuners loaded")

            //Dev Note: Channel & ProgramCategory M:M relationships are setup in the MockChannels.json file.
            let mockCategories: [ProgramCategory] = try loadMockDataFromFile(
                fileName: "MockCategories",
                ext: "json"
            )
            mockCategories.forEach(viewContext.insert)
            logDebug("\(mockCategories.count) categories loaded")

            let mockChannelBundles: [ChannelBundle] = try loadMockDataFromFile(
                fileName: "MockChannelBundles",
                ext: "json"
            )
            mockChannelBundles.forEach(viewContext.insert)
            logDebug("\(mockChannelBundles.count) channel bundles loaded")

            let mockChannels: [Channel] = try loadMockDataFromFile(
                fileName: "MockChannels",
                ext: "json"
            )
            mockChannels.forEach(viewContext.insert)
            logDebug("\(mockChannels.count) channels loaded")

            let mockChannelPrograms: [ChannelProgram] =
                try loadMockDataFromFile(
                    fileName: "MockChannelPrograms",
                    ext: "json"
                )
            Self.shiftProgramsToToday(mockChannelPrograms)
            mockChannelPrograms.forEach(viewContext.insert)
            logDebug("\(mockChannelPrograms.count) channel programs loaded")

            let favorites: [String] = [
                "chan.local.002",
                "chan.local.001",
                "e19323684c285f0921bfb2cdde9efa96bfcf408b13d25a143f5d06b16e52a417",
                "6d01fee6b9c711b98dca6b59682eeda75e67e4f428abed6aa28b890d993fe82c",
                "7a9b1eebc340e54fd8e0383b3952863ba491fcb655c7bbdefa6ab2afd2e57dfd",
            ]
            let channelBundle: ChannelBundle = mockChannelBundles.first!

            // Associate the bundle with the IPTV provider and the enabled tuners so their channels are shown.  (Channels of unassociated providers are hidden)
            viewContext.insert(
                ChannelBundleProvider(
                    bundle: channelBundle,
                    provider: iptvProvider
                )
            )
            mockTuners.filter { $0.isEnabled }.forEach { tuner in
                viewContext.insert(
                    ChannelBundleProvider(
                        bundle: channelBundle,
                        provider: tuner
                    )
                )
            }
            mockChannels[0...20].forEach { channel in
                let channelId: ChannelId = channel.id

                let bundleEntry = BundleEntry(
                    channel: channel,
                    channelBundle: channelBundle,
                    isFavorite: favorites.contains(channelId)
                )
                viewContext.insert(bundleEntry)
            }

            var appState: AppStateProvider = InjectedValues[\.sharedAppState]
            appState.selectedChannelBundleId = channelBundle.id

            do {
                try viewContext.saveChangesIfNeeded()
                logDebug(
                    "MockDataPersistence Init completed: Mock data loaded into in-memory store."
                )
            } catch {
                throw MockDataPersistenceError.contextSaveFailed(
                    underlyingError: error
                )
            }
        } catch {
            logError(
                "Failed to load Mock json into SwiftData in-memory context.  Error: \(error)"
            )
        }
    }

    private func loadMockDataFromFile<T: JSONSerializable>(
        fileName: String,
        ext: String
    ) throws -> T {
        guard
            let url = Bundle.main.url(forResource: fileName, withExtension: ext)
        else {
            logDebug("Failed to load \(fileName).\(ext).  Exiting.")
            throw MockDataPersistenceError.fileNotFound(
                fileName: fileName,
                extension: ext
            )
        }

        do {
            let data = try Data(contentsOf: url)
            let models = try T.initialize(jsonData: data)
            return models
        } catch {
            throw MockDataPersistenceError.dataLoadingFailed(
                fileName: "\(fileName).\(ext)",
                underlyingError: error
            )
        }
    }
}
