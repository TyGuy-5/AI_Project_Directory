{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import SwiftUI\
import SwiftData\
\
struct RootView: View \{\
    @Environment(AppState.self) private var appState\
    @Environment(\\.modelContext) private var modelContext\
\
    var body: some View \{\
        @Bindable var state = appState\
\
        TabView(selection: $state.selectedTab) \{\
            BuildView()\
                .tabItem \{ Label(AppTab.build.rawValue, systemImage: AppTab.build.systemImage) \}\
                .tag(AppTab.build)\
\
            PadView()\
                .tabItem \{ Label(AppTab.launch.rawValue, systemImage: AppTab.launch.systemImage) \}\
                .tag(AppTab.launch)\
\
            ReportView()\
                .tabItem \{ Label(AppTab.report.rawValue, systemImage: AppTab.report.systemImage) \}\
                .tag(AppTab.report)\
\
            MissionListView()\
                .tabItem \{ Label(AppTab.missions.rawValue, systemImage: AppTab.missions.systemImage) \}\
                .tag(AppTab.missions)\
        \}\
        .tint(BlueprintTheme.accentCyan)\
        .preferredColorScheme(.dark)\
        .task \{\
            appState.seedInitialDesignsIfNeeded(context: modelContext)\
        \}\
    \}\
\}}