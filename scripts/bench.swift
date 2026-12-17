// Launches KeepMySound fresh for each run and measures what the goal's rungs name: launch to the right
// default output, switch-back after another device takes the output, idle CPU while audio plays, memory
// and binary size. It writes the default output itself, so it needs two outputs that are not HDMI or
// DisplayPort, and it puts the original default back at the end. Usage: bench <runs> <idle seconds> <executable>
import CoreAudio
import Darwin
import Foundation

let runs = Int(CommandLine.arguments[1])!
let idle = Double(CommandLine.arguments[2])!
let exe = CommandLine.arguments[3]
let system = AudioObjectID(kAudioObjectSystemObject)
let quiet = ["-loginItemConfigured", "YES", "-bench", "YES"]

func now() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e6 }

func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal)
  -> AudioObjectPropertyAddress
{
  AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

func uid(_ id: AudioObjectID) -> String? {
  var a = address(kAudioDevicePropertyDeviceUID)
  var value: Unmanaged<CFString>?
  var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
  guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr else { return nil }
  return value.map { $0.takeRetainedValue() as String }
}

func defaultOutput() -> String? {
  var a = address(kAudioHardwarePropertyDefaultOutputDevice)
  var id = AudioObjectID(kAudioObjectUnknown)
  var size = UInt32(MemoryLayout<AudioObjectID>.size)
  guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &id) == noErr else { return nil }
  return uid(id)
}

func id(ofUID value: String) -> AudioObjectID? {
  var a = address(kAudioHardwarePropertyTranslateUIDToDevice)
  var qualifier = value as CFString
  var id = AudioObjectID(kAudioObjectUnknown)
  var size = UInt32(MemoryLayout<AudioObjectID>.size)
  let status = withUnsafeMutablePointer(to: &qualifier) {
    AudioObjectGetPropertyData(system, &a, UInt32(MemoryLayout<CFString>.size), $0, &size, &id)
  }
  return status == noErr && id != AudioObjectID(kAudioObjectUnknown) ? id : nil
}

@discardableResult
func setDefaultOutput(_ value: String) -> Bool {
  guard var device = id(ofUID: value) else { return false }
  var a = address(kAudioHardwarePropertyDefaultOutputDevice)
  return AudioObjectSetPropertyData(system, &a, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &device) == noErr
}

func quietOutputs() -> [String] {
  var a = address(kAudioHardwarePropertyDevices)
  var size: UInt32 = 0
  guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr else { return [] }
  var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
  guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &ids) == noErr else { return [] }
  return ids.compactMap { id in
    var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
    var bytes: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr, bytes > 0 else { return nil }
    var transportAddress = address(kAudioDevicePropertyTransportType)
    var transport: UInt32 = 0
    var transportSize = UInt32(MemoryLayout<UInt32>.size)
    _ = AudioObjectGetPropertyData(id, &transportAddress, 0, nil, &transportSize, &transport)
    let display = [UInt32(kAudioDeviceTransportTypeHDMI), UInt32(kAudioDeviceTransportTypeDisplayPort)].contains(transport)
    return display ? nil : uid(id)
  }
}

func waitForOutput(_ wanted: String, timeoutMs: Double) -> Double? {
  let start = now()
  while now() - start < timeoutMs {
    if defaultOutput() == wanted { return now() - start }
    usleep(200)
  }
  return nil
}

func usage(_ pid: pid_t) -> rusage_info_v4 {
  var info = rusage_info_v4()
  withUnsafeMutablePointer(to: &info) {
    $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { _ = proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
  }
  return info
}

func cpuMs(_ u: rusage_info_v4) -> Double {
  var tb = mach_timebase_info()
  mach_timebase_info(&tb)
  return Double(u.ri_user_time + u.ri_system_time) * Double(tb.numer) / Double(tb.denom) / 1e6
}

func median(_ xs: [Double]) -> Double { xs.isEmpty ? .nan : xs.sorted()[xs.count / 2] }

let outputs = quietOutputs()
guard let original = defaultOutput(), let other = outputs.first(where: { $0 != original }) else {
  print("KeepMySound")
  print("  skipped=needs_two_outputs_that_are_not_hdmi_or_displayport")
  exit(0)
}

let audio = Process()
audio.executableURL = URL(fileURLWithPath: "/bin/sh")
audio.arguments = ["-c", "while :; do afplay -v 0.01 /System/Library/Sounds/Submarine.aiff; done"]
try! audio.run()

var launchMs: [Double] = [], backMs: [Double] = [], footprint: [Double] = [], idleCpu: [Double] = []
for _ in 0..<runs {
  setDefaultOutput(other)
  usleep(300_000)
  let app = Process()
  app.executableURL = URL(fileURLWithPath: exe)
  app.arguments = ["-benchOutput", original] + quiet
  app.standardError = FileHandle.nullDevice
  let t0 = now()
  try! app.run()
  _ = waitForOutput(original, timeoutMs: 5000)
  launchMs.append(now() - t0)
  usleep(1_000_000)
  setDefaultOutput(other)
  backMs.append(waitForOutput(original, timeoutMs: 2000) ?? 2000)
  sleep(3)
  let a = usage(app.processIdentifier)
  usleep(useconds_t(idle * 1e6))
  let b = usage(app.processIdentifier)
  footprint.append(Double(b.ri_phys_footprint) / 1_048_576)
  idleCpu.append(cpuMs(b) - cpuMs(a))
  app.terminate()
  app.waitUntilExit()
  usleep(300_000)
}
audio.terminate()
Process.launchedProcess(launchPath: "/usr/bin/pkill", arguments: ["-x", "afplay"]).waitUntilExit()
setDefaultOutput(original)

let size = ((try? FileManager.default.attributesOfItem(atPath: exe)[.size]) as? Int ?? 0) / 1024
print("KeepMySound")
print(String(format: "  launch_to_output_ms=%.1f switch_back_ms=%.1f footprint_mb=%.1f idle_cpu_ms_per_%.0fs=%.1f binary_kb=%d runs=%d",
  median(launchMs), median(backMs), median(footprint), idle, median(idleCpu), size, runs))
