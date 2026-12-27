// Films one window and Nacre, and nothing else of the screen: other windows,
// the menu bar, notifications and the desktop are left out of the picture.
//
//     filme OUT.mp4 STOP_FILE X Y WIDTH HEIGHT BUNDLE_ID[,ANOTHER] WINDOW_ID
//
// It films until STOP_FILE exists. Window 0: Nacre alone. Windows these apps
// open during the take are filmed too, those they had before are not, except
// the one whose title is in FILME_KEEPS.
import AppKit
import ScreenCaptureKit

final class Film: NSObject, SCStreamDelegate, SCRecordingOutputDelegate {
    var over: CheckedContinuation<Void, Never>?
    func recordingOutputDidStartRecording(_ output: SCRecordingOutput) { print("start \(Date().timeIntervalSince1970)"); fflush(stdout) }
    func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) { over?.resume(); over = nil }
    func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: Error) { print("failed: \(error)"); exit(1) }
    func stream(_ stream: SCStream, didStopWithError error: Error) { print("stopped: \(error)"); exit(1) }
}

let a = CommandLine.arguments
guard a.count == 9, let x = Double(a[3]), let y = Double(a[4]), let width = Double(a[5]), let height = Double(a[6]), let number = UInt32(a[8]) else {
    print("filme OUT.mp4 STOP_FILE X Y WIDTH HEIGHT BUNDLE_ID WINDOW_ID"); exit(2)
}
_ = NSApplication.shared
let keeps = ProcessInfo.processInfo.environment["FILME_KEEPS"]?.precomposedStringWithCanonicalMapping
let named = a[7].split(separator: ",").map(String.init)
let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
let apps = content.applications.filter { (["local.survol"] + named).contains($0.bundleIdentifier) }
let others = content.windows.filter { named.contains($0.owningApplication?.bundleIdentifier ?? "") && $0.windowID != number && !(keeps != nil && $0.title?.precomposedStringWithCanonicalMapping == keeps) }
guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }), !apps.isEmpty else { print("no display or no app"); exit(1) }
let filter = SCContentFilter(display: display, including: apps, exceptingWindows: others)
let set = SCStreamConfiguration()
set.sourceRect = CGRect(x: x, y: y, width: width, height: height)
(set.width, set.height) = (Int(width * 2), Int(height * 2))
set.minimumFrameInterval = CMTime(value: 1, timescale: 60)
set.showsCursor = true
let sky = CGColor(srgbRed: 0.24, green: 0.61, blue: 0.97, alpha: 1)
set.backgroundColor = sky
let film = Film()
let stream = SCStream(filter: filter, configuration: set, delegate: film)
let out = SCRecordingOutputConfiguration()
(out.outputURL, out.outputFileType, out.videoCodecType) = (URL(fileURLWithPath: a[1]), .mp4, .h264)
try stream.addRecordingOutput(SCRecordingOutput(configuration: out, delegate: film))
try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
    stream.startCapture { error in if let error { done.resume(throwing: error) } else { done.resume() } }
}
while !FileManager.default.fileExists(atPath: a[2]) { try await Task.sleep(for: .milliseconds(200)) }
await withCheckedContinuation { film.over = $0; stream.stopCapture { _ in } }
withExtendedLifetime(sky) {}
print("end \(Date().timeIntervalSince1970)")
