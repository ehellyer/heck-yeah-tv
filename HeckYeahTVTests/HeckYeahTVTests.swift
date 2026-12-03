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
