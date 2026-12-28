//
//  IPTVEPGController.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/24/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import Hellfire

/// Fetches IPTV program guide (EPG) data from the Heck Yeah TV guide service and hands each batch to the caller to store.
/// (See `IPTVEPGImporter`, which saves off the main actor.)
///
/// Guide ids are sent in batches of `batchSize` per request, with up to `maxConcurrentRequests` requests in flight.
/// Each batch is handed off as soon as it arrives, so the guide fills in while later batches are still loading.
/// One failed batch doesn't stop the others; failures are counted in the returned `FetchSummary` under `.iptvEPGPrograms`.
///
/// Service: `POST {host}/v1/programs/query` (see `IPTVEPGDataSources`).
actor IPTVEPGController {
    
    /// - Parameters:
    ///   - batchSize: Most guide ids sent in one request.
    ///   - maxConcurrentRequests: Most requests in flight at once.
    init(batchSize: Int = 20, maxConcurrentRequests: Int = 4) {
        self.batchSize = max(1, batchSize)
        self.maxConcurrentRequests = max(1, maxConcurrentRequests)
    }
    
    deinit {
        logDebug("Deallocated")
    }
    
    //MARK: - Private API
    
    private let batchSize: Int
    private let maxConcurrentRequests: Int
    
    /// No disk cache: guide data is always fetched fresh.
    private let session = HellfireSession(configuration: .init(cacheStore: nil))
    
    /// keep-alive off.  Avoid reusing a connection after the network underneath changes (e.g. VPN on/off).
    private let defaultHeaders: [HTTPHeader] = [HTTPHeader.defaultUserAgent,
                                                HTTPHeader(name: "Accept", value: "application/json"),
                                                HTTPHeader(name: "Content-Type", value: "application/json"),
                                                HTTPHeader(name: "connection", value: "close"),
                                                HTTPHeader(name: IPTVEPGDataSources.apiKeyHeaderName, value: GuideSecrets.apiKey)]
    
    /// Fetches one batch of programs from the guide service.
    private func fetchPrograms(url: URL, guideIds: [String], from: Date, to: Date) async throws -> [EPGProgram] {
        let query = EPGProgramQuery(guideIds: guideIds, from: from, to: to)
        let request = NetworkRequest(url: url,
                                     method: .post,
                                     timeoutInterval: 10.0,
                                     body: try query.toJSONData(),
                                     headers: defaultHeaders)
        
        return try await session.decode(request, as: [EPGProgram].self).value
    }
    
    /// Fetches one batch and hands it to `save`.  Returns the number of rows stored.
    private func importBatch(url: URL,
                             guideIds: [String],
                             from: Date,
                             to: Date,
                             save: @Sendable ([EPGProgram]) async throws -> Int) async throws -> Int {
        let programs = try await fetchPrograms(url: url, guideIds: guideIds, from: from, to: to)
        guard not(programs.isEmpty) else { return 0 }
        return try await save(programs)
    }
    
    //MARK: - Internal API
    
    /// Fetches and stores the programs airing on `guideIds` between `from` and `to`.
    ///
    /// - Parameters:
    ///   - guideIds: Channel guide ids (`Channel.guideId`), e.g. "TopGear.uk".  Duplicates and empty ids are dropped.
    ///   - from: Start of the time window.
    ///   - to: End of the time window.
    ///   - save: Stores one batch of programs and returns the number of rows stored.  Called once per non-empty batch, possibly concurrently.
    /// - Returns: How it went, under `ImportStage.iptvEPGPrograms`.
    func importPrograms(guideIds: [String],
                        from: Date,
                        to: Date,
                        save: @escaping @Sendable ([EPGProgram]) async throws -> Int) async -> FetchSummary {
        var summary = FetchSummary()
        summary.startedAt = Date()
        defer { logDebug("IPTV EPG import completed. 🏁") }
        
        let uniqueGuideIds = Array(Set(guideIds.filter { not($0.isEmpty) })).sorted()
        guard not(uniqueGuideIds.isEmpty) else {
            logWarning("No guide ids to fetch IPTV programs for.")
            summary.finishedAt = Date()
            return summary
        }
        
        let url: URL
        do {
            url = try IPTVEPGDataSources.url(for: .programsQuery)
        } catch {
            let message = "Unable to resolve the guide service URL.  Error: \(error)"
            logError(message)
            summary.addFailure(forKey: .iptvEPGPrograms, value: message)
            summary.finishedAt = Date()
            return summary
        }
        
        let batches: [[String]] = stride(from: 0, to: uniqueGuideIds.count, by: batchSize).map {
            Array(uniqueGuideIds[$0 ..< min($0 + batchSize, uniqueGuideIds.count)])
        }
        logDebug("Fetching IPTV programs for \(uniqueGuideIds.count) guide ids in \(batches.count) batches, from \(from) to \(to)... 🇺🇸")
        
        var importedCount = 0
        var failedBatchCount = 0
        var lastError: Error?
        
        await withTaskGroup(of: Result<Int, Error>.self) { group in
            var nextBatchIndex = 0
            
            /// Starts the next batch, if there is one.  Returns false when all batches have been started.
            func addNextBatch() -> Bool {
                guard nextBatchIndex < batches.count else { return false }
                let batch = batches[nextBatchIndex]
                nextBatchIndex += 1
                group.addTask {
                    do {
                        return .success(try await self.importBatch(url: url, guideIds: batch, from: from, to: to, save: save))
                    } catch {
                        return .failure(error)
                    }
                }
                return true
            }
            
            // Keep at most `maxConcurrentRequests` in flight: start that many, then one more each time one finishes.
            for _ in 0 ..< maxConcurrentRequests {
                guard addNextBatch() else { break }
            }
            
            for await result in group {
                switch result {
                    case .success(let count):
                        importedCount += count
                    case .failure(let error):
                        failedBatchCount += 1
                        lastError = error
                        logError("IPTV EPG batch failed.  Error: \(error)")
                }
                _ = addNextBatch()
            }
        }
        
        if failedBatchCount > 0 {
            summary.addFailure(forKey: .iptvEPGPrograms,
                               value: "Failure: \(failedBatchCount) of \(batches.count) batches failed.  Last error: \(lastError?.localizedDescription ?? "unknown")")
        }
        if failedBatchCount < batches.count {
            summary.addSuccess(forKey: .iptvEPGPrograms,
                               value: "Success \(importedCount) programs from \(batches.count - failedBatchCount) of \(batches.count) batches")
        }
        
        summary.finishedAt = Date()
        return summary
    }
}
