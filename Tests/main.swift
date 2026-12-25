import Foundation
let cues=[Cue(start:0,end:5,text:"Hello",kind:"scene")]
assert(makeSRT(cues).contains("00:00:00,000 --> 00:00:05,000"))
assert(makeVTT(cues).hasPrefix("WEBVTT"))
assert(makeTXT(cues).contains("[0:00] Hello"))
assert(modelCatalog.count>=3)
assert(modelVerdict(modelCatalog[0],ramGB:8,ios:18,freeMB:10000).contains("Recommended"))
assert(modelVerdict(modelCatalog[0],ramGB:2,ios:18,freeMB:10000).contains("Not recommended"))
print("tests passed")
