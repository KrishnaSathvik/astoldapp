import AVFoundation
let u = URL(fileURLWithPath: CommandLine.arguments[1])
let size = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? -1
var r = "bytes=\(size)"
if let f = try? AVAudioFile(forReading: u) { r += " avaudiofile frames=\(f.length) secs=\(Double(f.length)/f.fileFormat.sampleRate)" } else { r += " avaudiofile=UNREADABLE" }
let a = AVURLAsset(url: u)
let sem = DispatchSemaphore(value: 0)
Task { let d = try? await a.load(.duration); r += " asset=\(d.map{String($0.seconds)} ?? "nil")"; sem.signal() }
sem.wait(); print(r)
