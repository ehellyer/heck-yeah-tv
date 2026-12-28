//
//  IPTVEPGDataSources.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/24/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation
import Hellfire

/// Where the Heck Yeah TV guide service lives, per environment, and the endpoints we call on it.
///
/// Hosts are resolved through Hellfire's `HostRepository`, so moving to a new server is a one-line change in `makeHosts()`.
/// There is only a `development` environment for now, used by both Debug and Release builds.
enum IPTVEPGDataSources {

    /// Defines all the environments that can be selected in hidden settings.
    static let development = Hellfire.Environment(id: "dev", description: "Development")
    
    /// The environment for this build.
    static var current: Hellfire.Environment {
        development
    }
    
    /// Header that carries `GuideSecrets.apiKey`.
    static let apiKeyHeaderName = "X-Api-Key"
    
    /// Guide service endpoints, relative to the host's base path (`/v1/`).
    enum Endpoint: String {
        /// POST `EPGProgramQuery` -> `[EPGProgram]`
        case programsQuery = "programs/query"
    }
    
    /// Every environment's host for the guide service.
    ///
    /// Dev note: add a production environment here once a production server exists.
    static func makeHosts() throws -> HostRepository {
        var hosts = try HostRepository(environments: [development])
        var guideService = try HostGroup(id: HostGroupId.guideService, environments: hosts.environments)
        let localHost = try Hellfire.Host(protocol: .http, host: "192.168.78.210", hostPort: 8080, hostPath: "v1")
        try guideService.add(localHost, for: development)
        try hosts.add(hostGroup: guideService)
        return hosts
    }
    
    /// The health check path.  Lives at the server root, not under the host's base path (`/v1/`).
    static let healthPath = "health"
    
    /// The health check URL on the current environment's host.  e.g. `http://127.0.0.1:8080/health`
    /// Returns 200 ("Healthy") when the service is up.  No API key needed.
    static func healthURL() throws -> URL {
        let host = try makeHosts().resolveHost(in: HostGroupId.guideService, for: current)
        // Same server, without the base path.  (Hellfire hosts are immutable, so build a new one.)
        let root = try Hellfire.Host(protocol: host.protocol, host: host.host, hostPort: host.hostPort)
        guard let url = URL(string: root.fullHostPath + healthPath) else {
            throw URLError(.badURL)
        }
        return url
    }
    
    /// The full URL of `endpoint` on the current environment's host.  e.g. `http://127.0.0.1:8080/v1/programs/query`
    static func url(for endpoint: Endpoint) throws -> URL {
        let host = try makeHosts().resolveHost(in: HostGroupId.guideService, for: current)
        guard let url = URL(string: host.fullHostPath + endpoint.rawValue) else {
            throw URLError(.badURL)
        }
        return url
    }
}

/// Extend Hellfires HostGroupId to add the identifier for this group of hosts.
extension HostGroupId {
    /// The guide service's host group id in the `HostRepository`.
    static let guideService: HostGroupId = "GuideService"
}
