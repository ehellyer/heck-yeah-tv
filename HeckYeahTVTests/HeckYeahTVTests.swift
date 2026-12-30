//
//  HeckYeahTVTests.swift
//  Heck Yeah TVTests
//
//  Created by Ed Hellyer on 8/18/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation
import Testing
import SwiftData
import CryptoKit
import Hellfire

@testable import HeckYeahTV

@MainActor
struct HeckYeahTVTests {

//    var swiftDataStack = SwiftDataStack.shared
//        
//    var fetchChannelProgramsDescriptor: FetchDescriptor<ChannelProgram> {
//        FetchDescriptor<ChannelProgram>(
//            sortBy: [
//                SortDescriptor(\.channelId),
//                SortDescriptor(\.startTime)
//            ]
//        )
//    }
    
    @Test func lastGuideFetch() async throws {
//        var appState: AppStateProvider = SharedAppState.shared
//        let currentState = appState.dateLastHomeRunChannelProgramFetch
//        
//        let testDate = Date()
//        appState.dateLastHomeRunChannelProgramFetch = testDate
//        #expect(appState.dateLastHomeRunChannelProgramFetch == testDate)
//        
//        //Return previous state
//        appState.dateLastHomeRunChannelProgramFetch = currentState
    }
    
    @Test @MainActor func example() async throws {
//        let swiftDataController = MockSwiftDataController()
//        let totalCount = swiftDataController.channelBundleMap.mapCount
//        #expect(totalCount != 0)
    }

    @Test @MainActor func testGuideFetch() async throws {
        
//        let modelContext = self.swiftDataStack.viewContext
//        let descriptor = self.fetchChannelProgramsDescriptor
//        let fetchedPrograms: [ChannelProgram] = try modelContext.fetch(descriptor)
//
//        let jsonString = try fetchedPrograms.toJSONString()
//        
//        
//        #expect(jsonString.isEmpty == false)
    }
    
    @Test func testHDHomeRunProbeUnicast() async throws {
        print("=== Starting HDHomeRun Probe Unicast Test ===")
        let probe = HDHomeRunProbe()
        
        do {
            let devices: [HDHomeRunProbe.DiscoveredDevice] = try await probe.discoverDevices(targetIP: "192.168.78.220")
            print("✅ Found \(devices.count) device(s)")
            
            for device in devices {
                print("Device ID: \(device.deviceID)")
                print("Device Type: \(device.deviceType)")
                print("Base URL: \(device.baseURL)")
                print("IP Address: \(device.ipAddress)")
            }
            
            #expect(devices.count > 0, "Expected to find at least one device")
        } catch {
            print("❌ Error: \(error)")
            throw error
        }
    }
    
    @Test func testHDHomeRunProbeBroadcast() async throws {
        print("=== Starting HDHomeRun Probe Broadcast Test ===")
        let probe = HDHomeRunProbe()
        
        do {
            let devices: [HDHomeRunProbe.DiscoveredDevice] = try await probe.discoverDevices()
            print("✅ Found \(devices.count) device(s) via broadcast")
            
            for device in devices {
                print("Device ID: \(device.deviceID)")
                print("Device Type: \(device.deviceType)")
                print("Base URL: \(device.baseURL)")
                print("IP Address: \(device.ipAddress)")
            }
            
            #expect(devices.count > 0, "Expected to find at least one device")
        } catch {
            print("❌ Error: \(error)")
            throw error
        }
    }
    
}

@Suite("Mock channel program date shifting")
@MainActor
struct MockChannelProgramShiftTests {

    /// Loads the bundled mock programs the same way MockSwiftDataStack does.
    private func loadMockChannelPrograms() throws -> [ChannelProgram] {
        let url = try #require(Bundle.main.url(forResource: "MockChannelPrograms", withExtension: "json"))
        let data = try Data(contentsOf: url)
        return try [ChannelProgram].initialize(jsonData: data)
    }

    @Test("Earliest program moves to today at the same wall-clock time; offsets and durations are preserved")
    func shiftsMockProgramsToToday() throws {
        let calendar = Calendar.current
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 15, minute: 42)))

        let programs = try loadMockChannelPrograms()
        try #require(programs.isEmpty == false)

        // Capture originals before shifting.  ChannelProgram is a class, so the shift mutates these same instances.
        let originalMinStart = try #require(programs.map(\.startTime).min())
        let originals: [ChannelProgramId: (start: Date, end: Date)] = Dictionary(
            programs.map { ($0.id, (start: $0.startTime, end: $0.endTime)) },
            uniquingKeysWith: { first, _ in first }
        )

        MockSwiftDataStack.shiftProgramsToToday(programs, now: now)

        // The earliest start is now on today's date with the same time of day.
        let newMinStart = try #require(programs.map(\.startTime).min())
        #expect(newMinStart != originalMinStart)
        #expect(calendar.isDate(newMinStart, inSameDayAs: now))
        let originalTime = calendar.dateComponents([.hour, .minute, .second], from: originalMinStart)
        let newTime = calendar.dateComponents([.hour, .minute, .second], from: newMinStart)
        #expect(newTime == originalTime)

        // Every program keeps its offset from the earliest start and its duration.
        for program in programs {
            let original = try #require(originals[program.id])
            #expect(program.startTime.timeIntervalSince(newMinStart) == original.start.timeIntervalSince(originalMinStart))
            #expect(program.endTime.timeIntervalSince(program.startTime) == original.end.timeIntervalSince(original.start))
        }
    }
}

@Suite("StreamQuality parsing")
struct StreamQualityParsingTests {
    
    @Test("Line counts land in the right tier", arguments: [
        ("480i", StreamQuality.sd),
        ("576i", .sd),
        (" 720p", .fhd),
        ("720p", .fhd),
        ("1080i", .fhd),
        ("2160p", .uhd4k),
        ("4320p", .uhd8k),
    ])
    func lineCounts(format: String, expected: StreamQuality) {
        #expect(StreamQuality.convertToStreamQuality(format) == expected)
    }
    
    @Test("Frame rates after the line count are ignored", arguments: [
        ("1080p60", StreamQuality.fhd),
        ("2160p50", .uhd4k),
    ])
    func frameRatesIgnored(format: String, expected: StreamQuality) {
        #expect(StreamQuality.convertToStreamQuality(format) == expected)
    }
    
    @Test("Marketing names are recognized regardless of case", arguments: [
        ("4K", StreamQuality.uhd4k),
        ("4k", .uhd4k),
        ("8K", .uhd8k),
        ("8k", .uhd8k),
    ])
    func marketingNames(format: String, expected: StreamQuality) {
        #expect(StreamQuality.convertToStreamQuality(format) == expected)
    }
    
    @Test("Unparseable or missing formats are unknown", arguments: ["HD", "", "p1080"] as [String?] + [nil])
    func unknownFormats(format: String?) {
        #expect(StreamQuality.convertToStreamQuality(format) == .unknown)
    }
}

@Suite("HDHomeRunProgram isNew coding")
struct HDHomeRunProgramIsNewCodingTests {

    /// Builds a minimal HDHomeRun guide program payload.  Pass `nil` for `first` to leave the "First" key out entirely.
    private func programJSON(first: Int?) throws -> Data {
        var object: [String: Any] = [
            "StartTime": 1767798000,
            "EndTime": 1767799800,
            "Title": "Test Program",
            "SeriesID": "C123456"
        ]
        if let first {
            object["First"] = first
        }
        return try JSONSerialization.data(withJSONObject: object)
    }

    private func makeProgram(isNew: Bool?) -> HDHomeRunProgram {
        HDHomeRunProgram(startTime: Date(timeIntervalSince1970: 1767798000),
                         endTime: Date(timeIntervalSince1970: 1767799800),
                         isNew: isNew,
                         title: "Test Program",
                         episodeNumber: nil,
                         episodeTitle: nil,
                         synopsis: nil,
                         originalAirdate: nil,
                         seriesId: "C123456",
                         imageURL: nil,
                         recordingRule: nil,
                         filter: nil)
    }

    @Test("\"First\" decodes to isNew: positive is true, zero is false", arguments: [
        (1, true),
        (2, true),
        (0, false),
    ])
    func decodesFirst(first: Int, expected: Bool) throws {
        let program = try HDHomeRunProgram.initialize(jsonData: programJSON(first: first))
        #expect(program.isNew == expected)
    }

    @Test("Missing \"First\" decodes as false, not nil")
    func missingFirstDecodesAsFalse() throws {
        let program = try HDHomeRunProgram.initialize(jsonData: programJSON(first: nil))
        #expect(program.isNew == false)
    }

    @Test("isNew encodes to \"First\" as 1 or 0; nil encodes as 0", arguments: [
        (true as Bool?, 1),
        (false, 0),
        (nil, 0),
    ])
    func encodesFirst(isNew: Bool?, expected: Int) throws {
        let object = try makeProgram(isNew: isNew).toJSONObject()
        #expect(object["First"] as? Int == expected)
        #expect(object["isNew"] == nil)
    }

    @Test("isNew survives an encode/decode round trip", arguments: [true, false])
    func roundTrip(isNew: Bool) throws {
        let data = try makeProgram(isNew: isNew).toJSONData()
        let decoded = try HDHomeRunProgram.initialize(jsonData: data)
        #expect(decoded.isNew == isNew)
    }
}

@Suite("ChannelProgram isNew coding")
@MainActor
struct ChannelProgramIsNewCodingTests {

    private func makeProgram(isNew: Bool?) -> ChannelProgram {
        ChannelProgram(id: "program-id",
                       channelId: "channel-id",
                       startTime: Date(timeIntervalSince1970: 1767798000),
                       endTime: Date(timeIntervalSince1970: 1767799800),
                       isNew: isNew,
                       title: "Test Program",
                       episodeNumber: nil,
                       episodeTitle: nil,
                       synopsis: nil,
                       originalAirDate: nil,
                       programImageURL: nil,
                       recordingRule: nil,
                       categories: [])
    }

    @Test("isNew round trips through JSON, including nil", arguments: [true as Bool?, false, nil])
    func roundTrip(isNew: Bool?) throws {
        let data = try makeProgram(isNew: isNew).toJSONData()
        let decoded = try ChannelProgram.initialize(jsonData: data)
        #expect(decoded.isNew == isNew)
    }

    @Test("nil isNew is left out of the encoded JSON")
    func nilIsNewIsOmitted() throws {
        let object = try makeProgram(isNew: nil).toJSONObject()
        #expect(object.keys.contains("isNew") == false)
    }

    @Test("JSON without an isNew key decodes to nil")
    func missingIsNewDecodesToNil() throws {
        // Start from a fully valid payload so date formats match the coder configuration, then drop the key.
        var object = try makeProgram(isNew: true).toJSONObject()
        object.removeValue(forKey: "isNew")
        let data = try JSONSerialization.data(withJSONObject: object)
        let decoded = try ChannelProgram.initialize(jsonData: data)
        #expect(decoded.isNew == nil)
    }

    @Test("Bundled mock programs carry isNew values")
    func mockProgramsCarryIsNew() throws {
        let url = try #require(Bundle.main.url(forResource: "MockChannelPrograms", withExtension: "json"))
        let programs = try [ChannelProgram].initialize(jsonData: Data(contentsOf: url))
        try #require(programs.isEmpty == false)
        #expect(programs.contains { $0.isNew == true })
    }
}

@Suite("ProgramCategory mapping")
struct ProgramCategoryMapperTests {

    @Test("iptv-org ids map to the fixed list; renamed ids follow, unmapped ids drop out")
    func iptvOrg() {
        #expect(ProgramCategoryMapper.fromIPTVOrg(["news", "sports"]) == [.news, .sports])
        #expect(ProgramCategoryMapper.fromIPTVOrg(["culture", "classic"]) == [.arts, .movies])
        #expect(ProgramCategoryMapper.fromIPTVOrg(["general", "entertainment", "public", "interactive", "series", "relax", "xxx"]) == [])
        #expect(ProgramCategoryMapper.fromIPTVOrg(["movies", "classic"]) == [.movies])
        #expect(ProgramCategoryMapper.fromIPTVOrg(nil) == [])
    }

    @Test("Every HDHomeRun Filter value seen so far maps, ignoring case", arguments: [
        ("Comedy", ProgramCategory.comedy),
        ("Drama", .drama),
        ("Kids", .kids),
        ("Movies", .movies),
        ("News", .news),
        ("Sports", .sports),
        ("SPORTS", .sports),
    ])
    func hdHomeRunValue(value: String, expected: ProgramCategory) {
        #expect(ProgramCategoryMapper.fromHDHomeRun([value]) == [expected])
    }

    @Test("HDHomeRun repeats are dropped, order kept, unknown values reported")
    func hdHomeRunRepeatsAndUnknowns() {
        #expect(ProgramCategoryMapper.fromHDHomeRun(["Movies", "Drama", "Drama"]) == [.movies, .drama])
        #expect(ProgramCategoryMapper.fromHDHomeRun(["Entertainment"]) == [])
        #expect(ProgramCategoryMapper.unmappedHDHomeRun(["News", "Entertainment"]) == ["Entertainment"])
        #expect(ProgramCategoryMapper.fromHDHomeRun(nil) == [])
    }

    @Test("Guide service raw values this app doesn't know are dropped")
    func guideService() {
        #expect(ProgramCategoryMapper.fromGuideService(["movies", "comedy", "movies"]) == [.movies, .comedy])
        #expect(ProgramCategoryMapper.fromGuideService(["sci-fi", "news"]) == [.news])
        #expect(ProgramCategoryMapper.fromGuideService(nil) == [])
    }
}

@Suite("Category lists never repeat")
@MainActor
struct ProgramCategoryUniquenessTests {

    @Test("ChannelProgram keeps each category once, in order")
    func channelProgram() {
        let program = ChannelProgram(id: "program-id",
                                     channelId: "channel-id",
                                     startTime: Date(timeIntervalSince1970: 1767798000),
                                     endTime: Date(timeIntervalSince1970: 1767799800),
                                     isNew: nil,
                                     title: "Test Program",
                                     episodeNumber: nil,
                                     episodeTitle: nil,
                                     synopsis: nil,
                                     originalAirDate: nil,
                                     programImageURL: nil,
                                     recordingRule: nil,
                                     categories: [.movies, .drama, .movies])
        #expect(program.categories == [.movies, .drama])
    }

    @Test("Channel keeps each category once, in order")
    func channel() throws {
        let channel = Channel(id: "channel-id",
                              guideId: nil,
                              sortHint: "0001",
                              title: "Test Channel",
                              number: nil,
                              country: "US",
                              categories: [.news, .weather, .news],
                              languages: [],
                              url: try #require(URL(string: "http://example.com/stream")),
                              logoURL: nil,
                              quality: .fhd,
                              hasDRM: false,
                              providerId: 1)
        #expect(channel.categories == [.news, .weather])
    }

    @Test("Decoding drops repeats too")
    func decoding() throws {
        let json = #"[{"id":"p","channelId":"c","startTime":"2026-01-07T10:00:00-0500","endTime":"2026-01-07T10:30:00-0500","title":"T","categories":["news","news","sports"]}]"#
        let programs = try [ChannelProgram].initialize(jsonData: Data(json.utf8))
        #expect(programs.first?.categories == [.news, .sports])
    }
}
