//
//  VideoSettingsView.swift
//  Delta
//
//  Created by Caroline Moore on 3/30/26.
//  Copyright © 2026 Riley Testut. All rights reserved.
//

import SwiftUI
import DeltaCore

struct VideoSettingsView: View
{
    @AppStorage(Settings.Name.supportsExternalDisplays.rawValue)
    private var supportsExternalDisplays: Bool = true
    
    @AppStorage(Settings.Name.dsAirPlayTopScreenOnly.rawValue)
    private var topScreenOnly: Bool = true
    
    @SwiftUI.State // State instead of AppStorage since value is derived
    private var layoutHorizontally: Bool = Settings.features.dsAirPlay.layoutAxis == .horizontal
    
    @AppStorage(Settings.Name.dsCompanionScreenSharing.rawValue)
    private var shareBottomScreen: Bool = false
    
    @AppStorage(Settings.Name.dsCompanionScreenHidesBottomScreen.rawValue)
    private var hideBottomScreenWhileConnected: Bool = true
    
    @SwiftUI.State
    private var isPresentingCompanionScreen = false

    var body: some View {
        Form {
            Section {
                Toggle("Display Full Screen", isOn: $supportsExternalDisplays)
                    .onChange(of: supportsExternalDisplays) { _, newValue in
                        Settings.supportsExternalDisplays = newValue
                    }

                if supportsExternalDisplays
                {
                    Toggle("Top Screen Only", isOn: $topScreenOnly)
                        .onChange(of: topScreenOnly) { _, newValue in
                            Settings.features.dsAirPlay.topScreenOnly = newValue
                        }

                    if !topScreenOnly
                    {
                        Toggle("Layout Screens Horizontally", isOn: $layoutHorizontally)
                            .onChange(of: layoutHorizontally) { _, newValue in
                                Settings.features.dsAirPlay.layoutAxis = newValue ? .horizontal : .vertical
                            }
                    }
                }
            } header: {
                Text(UIDevice.current.userInterfaceIdiom == .pad ? "AirPlay / External Displays" : "AirPlay")
            } footer: {
                Text(airPlayFooter)
            }
            
            Section {
                Toggle("Share Bottom Screen", isOn: $shareBottomScreen)
                    .onChange(of: shareBottomScreen) { _, newValue in
                        Settings.features.dsCompanionScreen.isSharingEnabled = newValue
                    }
                
                if shareBottomScreen
                {
                    Toggle("Hide Bottom Screen While Connected", isOn: $hideBottomScreenWhileConnected)
                        .onChange(of: hideBottomScreenWhileConnected) { _, newValue in
                            Settings.features.dsCompanionScreen.hidesBottomScreenWhileConnected = newValue
                        }
                }
                
                Button("Use This iPhone as Bottom Screen") {
                    isPresentingCompanionScreen = true
                }
            } header: {
                Text("DS Second iPhone")
            } footer: {
                Text("Play DS games across two iPhones. On the iPhone running the game, turn on Share Bottom Screen. On the other iPhone, tap Use This iPhone as Bottom Screen. Touches on the second iPhone are sent back to the game.")
            }
        }
        .fullScreenCover(isPresented: $isPresentingCompanionScreen) {
            CompanionScreenView()
        }
        .tint(.accentColor)
        .navigationTitle("Video")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var airPlayFooter: String {
        switch (supportsExternalDisplays, topScreenOnly, Settings.features.dsAirPlay.layoutAxis)
        {
        case (false, _, _):
            return NSLocalizedString("Games will not take over the entire display when AirPlaying.", comment: "")
            
        case (true, true, _):
            return NSLocalizedString("When AirPlaying DS games, only the top screen will appear on the external display.", comment: "")
            
        case (true, false, .vertical):
            return NSLocalizedString("When AirPlaying DS games, both screens will be stacked vertically on the external display.", comment: "")
            
        case (true, false, .horizontal):
            return NSLocalizedString("When AirPlaying DS games, both screens will be placed side-by-side on the external display.", comment: "")
        }
    }
}

#Preview {
    NavigationStack {
        VideoSettingsView()
    }
}
