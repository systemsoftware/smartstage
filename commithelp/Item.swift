//
//  Item.swift
//  commithelp
//
//  Created by Bryce Agostini on 12/30/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
