import AVFoundation
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let kind = CommandLine.arguments[2]
let fmt = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
var settings: [String: Any]
switch kind {
case "aac": settings = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100.0, AVNumberOfChannelsKey: 1]
case "pcm16k": settings = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000.0, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false]
default: settings = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100.0, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false]
}
let file = try! AVAudioFile(forWriting: out, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 4410)!
buf.frameLength = 4410
var t = 0.0
for _ in 0..<40 { // 4 seconds
  for i in 0..<4410 { buf.floatChannelData![0][i] = Float(sin(t)) * 0.3; t += 0.06 }
  try! file.write(from: buf)
}
print("written"); fflush(stdout)
kill(getpid(), SIGKILL)
