{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import Foundation\
\
/// SplitMix64 deterministic PRNG so seeded flights replay identically on every device.\
public struct SeededRNG: RandomNumberGenerator, Sendable \{\
    private var state: UInt64\
\
    public init(seed: UInt64) \{\
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed\
    \}\
\
    public mutating func next() -> UInt64 \{\
        state &+= 0x9E3779B97F4A7C15\
        var z = state\
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9\
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB\
        return z ^ (z >> 31)\
    \}\
\
    public mutating func nextUnitDouble() -> Double \{\
        Double(next() >> 11) * (1.0 / Double(1 << 53))\
    \}\
\}}