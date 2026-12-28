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
///
/// The job succeeds only if every batch succeeds.  A batch that fails for its own reasons (e.g. a bad response) doesn't stop
/// the others, but the job is reported as a failure.  If the service itself becomes unavailable (can't connect, timed out,
/// 502/503/504...), the whole job stops: in-flight batches are cancelled, no more are started, and it's reported as a failure.
///
/// Service: `GET {host}/health` (no auth, no params), `POST {host}/v1/programs/query` (see `IPTVEPGDataSources`).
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
    
    /// URL loading errors that mean the service can't be reached, as opposed to one bad request.
    private static let unavailableURLErrorCodes: Set<URLError.Code> = [.cannotConnectToHost,
                                                                         .cannotFindHost,
                                                                         .dnsLookupFailed,
                                                                         .timedOut,
                                                                         .networkConnectionLost,
                                                                         .notConnectedToInternet,
                                                                         .secureConnectionFailed]
    
    /// HTTP status codes that mean the service is down or overloaded.  (Bad Gateway, Service Unavailable, Gateway Timeout)
    private static let unavailableStatusCodes: Set<StatusCode> = [502, 503, 504]
    
    /// True when `error` means the service is unavailable, so there's no point sending more batches.
    private static func isServiceUnavailable(_ error: Error) -> Bool {
        guard let serviceError = error as? ServiceError else { return false }
        if let statusCode = serviceError.statusCode, unavailableStatusCodes.contains(statusCode) {
            return true
        }
        if let urlError = serviceError.error as? URLError {
            return unavailableURLErrorCodes.contains(urlError.code)
        }
        return false
    }
    
    //MARK: - Internal API
    
    /// Calls the guide service health check, `GET /health` (no auth, no params).  Healthy means a 2xx response.
    func isServiceHealthy() async -> Bool {
        do {
            let request = NetworkRequest(url: try IPTVEPGDataSources.healthURL(),
                                         method: .get,
                                         timeoutInterval: 5.0,
                                         headers: [HTTPHeader.defaultUserAgent,
                                                   HTTPHeader(name: "connection", value: "close")])
            _ = try await session.data(for: request)
            return true
        } catch {
            logWarning("Guide service health check failed.  Error: \(error)")
            return false
        }
    }
    
    /// Fetches and stores the programs airing on `guideIds` between `from` and `to`.
    ///
    /// - Parameters:
    ///   - guideIds: Channel guide ids (`Channel.guideId`), e.g. "TopGear.uk".  Duplicates and empty ids are dropped.
    ///   - from: Start of the time window.
    ///   - to: End of the time window.
    ///   - save: Stores one batch of programs and returns the number of rows stored.  Called once per non-empty batch, possibly concurrently.
    ///   - progress: Called with (finished batches, total batches) once the batches are known, then after each batch finishes (success or failure).
    /// - Returns: How it went, under `ImportStage.iptvEPGPrograms`.
    func importPrograms(guideIds: [String],
                        from: Date,
                        to: Date,
                        save: @escaping @Sendable ([EPGProgram]) async throws -> Int,
                        progress: @Sendable (_ finished: Int, _ total: Int) async -> Void = { _, _ in }) async -> FetchSummary {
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
        
        // Don't start a few hundred requests at a service that isn't there.
        guard await isServiceHealthy() else {
            summary.addFailure(forKey: .iptvEPGPrograms, value: "The guide service is unavailable.  Nothing was fetched.")
            summary.finishedAt = Date()
            return summary
        }
        
        var importedCount = 0
        var failedBatchCount = 0
        var finishedBatchCount = 0
        var lastErrorDescription: String?
        /// Set when the service becomes unavailable mid-job.  Stops new batches.  (A String, not the Error, so it's Sendable.)
        var unavailableErrorDescription: String?
        
        await progress(0, batches.count)
        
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
                        finishedBatchCount += 1
                    case .failure(let error):
                        // Batches cancelled because the job was stopped aren't failures of their own.
                        if unavailableErrorDescription != nil, (error as? ServiceError)?.isRequestCancelled == true || error is CancellationError {
                            continue
                        }
                        failedBatchCount += 1
                        finishedBatchCount += 1
                        lastErrorDescription = error.localizedDescription
                        logError("IPTV EPG batch failed.  Error: \(error)")
                        
                        // The service went away: stop the whole job.
                        if unavailableErrorDescription == nil, Self.isServiceUnavailable(error) {
                            unavailableErrorDescription = error.localizedDescription
                            logError("Guide service became unavailable.  Stopping the IPTV EPG import.")
                            group.cancelAll()
                        }
                }
                // Once stopped, nothing new starts.  Just drain the cancelled batches.
                if unavailableErrorDescription == nil {
                    _ = addNextBatch()
                    await progress(finishedBatchCount, batches.count)
                }
            }
        }
        
        // All or nothing: the job succeeds only if every batch succeeded.  (Programs from batches that did succeed stay saved.)
        if let unavailableErrorDescription {
            summary.addFailure(forKey: .iptvEPGPrograms,
                               value: "The guide service became unavailable.  Stopped after \(finishedBatchCount - failedBatchCount) of \(batches.count) batches.  Error: \(unavailableErrorDescription)")
        } else if failedBatchCount > 0 {
            summary.addFailure(forKey: .iptvEPGPrograms,
                               value: "\(failedBatchCount) of \(batches.count) batches failed.  Last error: \(lastErrorDescription ?? "unknown")")
        } else {
            summary.addSuccess(forKey: .iptvEPGPrograms,
                               value: "Updated \(importedCount.formatted()) programs from \(batches.count.formatted()) batches.")
        }
        
        summary.finishedAt = Date()
        return summary
    }
}
