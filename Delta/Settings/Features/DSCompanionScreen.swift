//
//  DSCompanionScreen.swift
//  Delta
//
//  Options for streaming the DS bottom screen to a second iPhone.
//

import DeltaFeatures

struct DSCompanionScreenOptions
{
    /// Host: advertise to nearby iPhones while a DS game is running.
    @Option
    var isSharingEnabled: Bool = false
    
    /// Host: hide the local bottom screen while a companion iPhone is connected.
    @Option
    var hidesBottomScreenWhileConnected: Bool = true
}
