//
//  ChannelProgram+TimeSlotFormat.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

extension ChannelProgram {
    
    var formattedDayTimeSlot: String {
        ChannelProgramDateFormatter.dayTimeFormat(startTime: startTime, endTime: endTime)
    }
    
    /// Returns a formatted time slot string for this program
    var formattedTimeSlot: String {
        ChannelProgramDateFormatter.format(startTime: startTime, endTime: endTime)
    }
    
    var formattedOriginalAirDate: String? {
        guard let originalAirDate else {
            return nil
        }
        return ChannelProgramDateFormatter.originalAirDateFormat(originalAirDate: originalAirDate)
    }
}
