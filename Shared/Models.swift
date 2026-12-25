import Foundation
struct Cue: Codable, Identifiable { var id=UUID(); var start: Double; var end: Double; var text: String; var kind: String }
func fmtTime(_ s: Double) -> String { let h=Int(s)/3600,m=(Int(s)%3600)/60,sec=Int(s)%60; return h>0 ? String(format:"%d:%02d:%02d",h,m,sec) : String(format:"%d:%02d",m,sec) }
func srtTime(_ s: Double) -> String { let ms=Int((s.truncatingRemainder(dividingBy:1))*1000); return String(format:"%02d:%02d:%02d,%03d",Int(s)/3600,(Int(s)%3600)/60,Int(s)%60,ms) }
func makeSRT(_ cues:[Cue])->String{ cues.enumerated().map{"\($0.offset+1)\n\(srtTime($0.element.start)) --> \(srtTime($0.element.end))\n\($0.element.text)\n"}.joined(separator:"\n") }
func makeVTT(_ cues:[Cue])->String{ "WEBVTT\n\n"+cues.map{"\(srtTime($0.start).replacingOccurrences(of:",",with:".")) --> \(srtTime($0.end).replacingOccurrences(of:",",with:"."))\n\($0.text)\n"}.joined(separator:"\n") }
func makeTXT(_ cues:[Cue])->String{ cues.map{"[\(fmtTime($0.start))] \($0.text)"}.joined(separator:"\n") }
