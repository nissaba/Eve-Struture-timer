//
//  CharacterData.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-08-11.
//

import Foundation
import SwiftData

@Model
public final class CharacterData {
    
    /// The character's unique EVE Online ID (primary key).
    @Attribute(.unique)
    public var id: Int
    
    /// The character's name.
    @Attribute
    public var name: String
    
    /// The character's corporation ID in EVE Online (optional).
    @Attribute
    public var corporationID: Int?
    
    /// The character's corporation name (optional).
    @Attribute
    public var corporationName: String?
    
    /// The character's alliance ID in EVE Online (optional).
    @Attribute
    public var allianceID: Int?
    
    /// The character's alliance name (optional).
    @Attribute
    public var allianceName: String?
    
    /// The URL to the character's portrait (optional).
    @Attribute
    public var portraitURL: URL?
    
    @Relationship(deleteRule: .cascade, inverse: \ReinforcementTimeEvent.character)
    public var reinforcementTimeEvents: [ReinforcementTimeEvent] = []
    
    public init(
        id: Int,
        name: String,
        corporationID: Int? = nil,
        corporationName: String? = nil,
        allianceID: Int? = nil,
        allianceName: String? = nil,
        portraitURL: URL? = nil
    ) {
        self.id = id
        self.name = name
        self.corporationID = corporationID
        self.corporationName = corporationName
        self.allianceID = allianceID
        self.allianceName = allianceName
        self.portraitURL = portraitURL
    }
}
