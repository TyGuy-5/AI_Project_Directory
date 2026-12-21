{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import SwiftUI\
import RocketCore\
\
struct PartPalette: View \{\
    @Environment(AppState.self) private var appState\
    @State private var selectedCategory: PartCategory = .engine\
    @State private var finSymmetry: Int = 4\
\
    var body: some View \{\
        VStack(spacing: 10) \{\
            ScrollView(.horizontal, showsIndicators: false) \{\
                HStack(spacing: 6) \{\
                    ForEach(PartCategory.allCases) \{ category in\
                        Button \{\
                            selectedCategory = category\
                        \} label: \{\
                            Text(category.displayName)\
                                .font(.caption.bold())\
                                .padding(.horizontal, 10)\
                                .padding(.vertical, 6)\
                                .background(selectedCategory == category ? BlueprintTheme.accentCyan : BlueprintTheme.panel)\
                                .foregroundStyle(selectedCategory == category ? .black : BlueprintTheme.textPrimary)\
                                .clipShape(Capsule())\
                        \}\
                    \}\
                \}\
                .padding(.horizontal, 12)\
            \}\
\
            if selectedCategory == .fin \{\
                HStack \{\
                    Text("Fin Symmetry")\
                        .font(.caption.bold())\
                        .foregroundStyle(BlueprintTheme.textSecondary)\
                    Spacer()\
                    Picker("Symmetry", selection: $finSymmetry) \{\
                        Text("2x").tag(2)\
                        Text("3x").tag(3)\
                        Text("4x").tag(4)\
                    \}\
                    .pickerStyle(.segmented)\
                    .frame(width: 140)\
                \}\
                .padding(.horizontal, 12)\
            \}\
\
            ScrollView \{\
                LazyVStack(spacing: 8) \{\
                    ForEach(appState.catalog.parts(in: selectedCategory)) \{ part in\
                        Button \{\
                            appState.addPart(part, symmetry: finSymmetry)\
                        \} label: \{\
                            VStack(alignment: .leading, spacing: 4) \{\
                                HStack \{\
                                    Text(part.name)\
                                        .font(.subheadline.bold())\
                                        .foregroundStyle(BlueprintTheme.textPrimary)\
                                    Spacer()\
                                    Text("$\\(part.cost)")\
                                        .font(.caption.monospaced().bold())\
                                        .foregroundStyle(BlueprintTheme.comYellow)\
                                \}\
                                Text(part.description)\
                                    .font(.caption)\
                                    .foregroundStyle(BlueprintTheme.textSecondary)\
                                    .multilineTextAlignment(.leading)\
                                HStack(spacing: 10) \{\
                                    Text("Mass: \\(Int(part.dryMass))kg")\
                                    if part.fuelMass > 0 \{ Text("Fuel: \\(Int(part.fuelMass))kg") \}\
                                    if part.thrust > 0 \{ Text("Thrust: \\(Int(part.thrust / 1000))kN") \}\
                                    if part.chuteDragArea > 0 \{ Text("Drag: \\(Int(part.chuteDragArea))m\'b2") \}\
                                \}\
                                .font(.caption2.monospaced())\
                                .foregroundStyle(BlueprintTheme.accentCyan)\
                            \}\
                            .frame(maxWidth: .infinity, alignment: .leading)\
                            .blueprintCard()\
                        \}\
                        .buttonStyle(.plain)\
                    \}\
                \}\
                .padding(.horizontal, 12)\
            \}\
        \}\
        .padding(.top, 8)\
        .background(BlueprintTheme.background)\
    \}\
\}}