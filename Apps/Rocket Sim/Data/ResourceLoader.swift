{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import Foundation\
import RocketCore\
\
enum ResourceLoader \{\
    static func loadPartCatalog() -> PartCatalog \{\
        guard let url = Bundle.main.url(forResource: "parts", withExtension: "json"),\
              let data = try? Data(contentsOf: url),\
              let defs = try? JSONDecoder().decode([PartDefinition].self, from: data),\
              !defs.isEmpty else \{\
            return .default\
        \}\
        return PartCatalog(parts: defs)\
    \}\
\
    static func loadMissions() -> [Mission] \{\
        guard let url = Bundle.main.url(forResource: "missions", withExtension: "json"),\
              let data = try? Data(contentsOf: url),\
              let missions = try? JSONDecoder().decode([Mission].self, from: data) else \{\
            return []\
        \}\
        return missions\
    \}\
\}}