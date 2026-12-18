//
//  GuideCircleIcon.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// A round, icon-only button face, as in the mocks (the hero's favorite, menu and close buttons).  The visible circle is
/// `diameter` wide; the tap area is at least 44pt.
struct GuideCircleIcon: View {
    
    let systemName: String
    var color: Color = GuideColors.text
    var diameter: CGFloat = 32
    /// Where the circle sits in its 44pt tap area.  `.topLeading` lines its edges up with neighboring content.
    var alignment: Alignment = .center
    
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: diameter * 0.44, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(GuideColors.heroButton))
            .overlay(Circle().strokeBorder(GuideColors.heroButtonStroke))
            .frame(minWidth: 44, minHeight: 44, alignment: alignment)
            .contentShape(Rectangle())
    }
}
