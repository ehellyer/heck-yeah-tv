//
//  HomeRunDevice+HDHomeRunDiscovery.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 4/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

extension HomeRunDevice {
    
    var homeRunDiscovery: HDHomeRunDiscovery? {
        
        guard let baseURL = self.provider?.sourceURL, let ip = baseURL.host() else { return nil }
        
        let discoveryType = HDHomeRunDiscovery(deviceId: self.deviceId,
                                               localIP: ip,
                                               baseURL: baseURL,
                                               discoverURL: baseURL.appendingPathComponent("discover.json"),
                                               lineupURL: self.lineupURL)
        
        return discoveryType
    }
}
