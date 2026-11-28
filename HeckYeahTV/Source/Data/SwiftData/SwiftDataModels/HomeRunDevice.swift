//
//  HomeRunDevice.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/30/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData
import Hellfire

extension SchemaV1 {

    /// HDHomeRun specific attributes of a `ChannelProvider`.  (1:1 detail model)
    ///
    /// The common attributes (name, base URL, enabled/offline state, bundle associations) live on the `ChannelProvider`.  This model keeps the hardware nerd stuff.
    @Model final class HomeRunDevice: JSONSerializable {
        #Unique<HomeRunDevice>([\.deviceId])
        #Index<HomeRunDevice>([\.deviceId])

        init(deviceId: HDHomeRunDeviceId,
             modelNumber: String,
             firmwareName: String,
             firmwareVersion: String,
             deviceAuth: String,
             lineupURL: URL,
             tunerCount: Int,
             provider: ChannelProvider?) {
            self.deviceId = deviceId
            self.modelNumber = modelNumber
            self.firmwareName = firmwareName
            self.firmwareVersion = firmwareVersion
            self.deviceAuth = deviceAuth
            self.lineupURL = lineupURL
            self.tunerCount = tunerCount
            self.provider = provider
        }

        /// The HomeRun unique device identifier. e.g. "21BC22D88"
        var deviceId: HDHomeRunDeviceId

        /// The HomeRun model number.  e.g.  "HDFX-4K"
        var modelNumber: String

        /// The HomeRun firmware name. e.g. "hdhomerun_dvr_atsc3"
        var firmwareName: String

        /// The HomeRun firmware version. e.g. "20250815"
        var firmwareVersion: String

        /// The devices guide authorization string.  e.g. "fC5B4yXmTHYaiYecEOrFDWkY"
        var deviceAuth: String

        /// The URL for the devices channel lineup. e.g. "http://192.168.1.210/lineup.json"
        var lineupURL: URL

        /// The number of tuners available in this device.  This equates to the number of concurrent TV channels this device can serve.
        var tunerCount: Int

        /// The provider this detail belongs to.  (Inverse of `ChannelProvider.homeRunDevice`)
        var provider: ChannelProvider?


        // MARK: - JSONSerializable Implementation (added for mock data)
        //
        // JSONSerializable implementation not automatically synthesized due to a conflict with SwiftData @Model automatic synthesis of certain behaviors.
        //
        // JSONSerializable has been added to support mock data used in previews.  Where we create an in-memory SwiftData context and load mock data from
        // a JSON file into the context.

        enum CodingKeys: String, CodingKey {
            case deviceId
            case modelNumber
            case firmwareName
            case firmwareVersion
            case deviceAuth
            case lineupURL
            case tunerCount
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(deviceId, forKey: .deviceId)
            try container.encode(modelNumber, forKey: .modelNumber)
            try container.encode(firmwareName, forKey: .firmwareName)
            try container.encode(firmwareVersion, forKey: .firmwareVersion)
            try container.encode(deviceAuth, forKey: .deviceAuth)
            try container.encode(lineupURL, forKey: .lineupURL)
            try container.encode(tunerCount, forKey: .tunerCount)
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.deviceId = try container.decode(HDHomeRunDeviceId.self, forKey: .deviceId)
            self.modelNumber = try container.decode(String.self, forKey: .modelNumber)
            self.firmwareName = try container.decode(String.self, forKey: .firmwareName)
            self.firmwareVersion = try container.decode(String.self, forKey: .firmwareVersion)
            self.deviceAuth = try container.decode(String.self, forKey: .deviceAuth)
            self.lineupURL = try container.decode(URL.self, forKey: .lineupURL)
            self.tunerCount = try container.decode(Int.self, forKey: .tunerCount)
        }
    }
}
