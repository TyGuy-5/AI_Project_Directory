{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import UIKit\
\
@MainActor\
enum HapticsManager \{\
    private static let light = UIImpactFeedbackGenerator(style: .light)\
    private static let medium = UIImpactFeedbackGenerator(style: .medium)\
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)\
    private static let notify = UINotificationFeedbackGenerator()\
\
    static func partSnap() \{ light.impactOccurred() \}\
    static func ignition() \{ heavy.impactOccurred(intensity: 0.9) \}\
    static func stageSeparation() \{ medium.impactOccurred(intensity: 1.0) \}\
    static func chuteDeploy() \{ medium.impactOccurred(intensity: 0.7) \}\
    static func crash() \{ notify.notificationOccurred(.error) \}\
    static func success() \{ notify.notificationOccurred(.success) \}\
    static func warning() \{ notify.notificationOccurred(.warning) \}\
\}}