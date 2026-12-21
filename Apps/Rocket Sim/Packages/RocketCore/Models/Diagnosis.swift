{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import Foundation\
\
public enum SuggestedFixAction: Codable, Hashable, Sendable \{\
    case addFins(partId: String, symmetry: Int)\
    case upgradeEngine(fromPartId: String?, toPartId: String)\
    case addParachute(partId: String)\
    case addDrogueChute\
    case reduceFuelMass\
    case moveFinsToTail\
\}\
\
public struct SuggestedFix: Codable, Identifiable, Hashable, Sendable \{\
    public let id: String\
    public let buttonTitle: String\
    public let previewDetail: String\
    public let action: SuggestedFixAction\
\
    public init(id: String, buttonTitle: String, previewDetail: String, action: SuggestedFixAction) \{\
        self.id = id\
        self.buttonTitle = buttonTitle\
        self.previewDetail = previewDetail\
        self.action = action\
    \}\
\}\
\
public struct Diagnosis: Codable, Hashable, Sendable \{\
    public enum Severity: String, Codable, Sendable \{\
        case success\
        case warning\
        case failure\
    \}\
\
    public let severity: Severity\
    public let headline: String\
    public let explanation: String\
    public let keyMetricSummary: String\
    public let anomalyTime: Double?\
    public let suggestedFixes: [SuggestedFix]\
\
    public init(\
        severity: Severity,\
        headline: String,\
        explanation: String,\
        keyMetricSummary: String,\
        anomalyTime: Double? = nil,\
        suggestedFixes: [SuggestedFix] = []\
    ) \{\
        self.severity = severity\
        self.headline = headline\
        self.explanation = explanation\
        self.keyMetricSummary = keyMetricSummary\
        self.anomalyTime = anomalyTime\
        self.suggestedFixes = suggestedFixes\
    \}\
\}}