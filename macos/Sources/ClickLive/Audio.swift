import AudioToolbox
import CoreAudio
import Foundation
import Synchronization

struct Device: Identifiable {
  let id: String, name: String, raw: AudioDeviceID, channels: Int
  static func list() -> [Device] {
    var a = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0
    )
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(1, &a, 0, nil, &size) == 0 else { return [] }
    var ids = [UInt32](repeating: 0, count: Int(size) / 4)
    guard AudioObjectGetPropertyData(1, &a, 0, nil, &size, &ids) == 0 else { return [] }
    return ids.compactMap { id in
      func string(_ key: UInt32) -> String? {
        var p = AudioObjectPropertyAddress(
          mSelector: key, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var s: Unmanaged<CFString>?
        var len = UInt32(MemoryLayout.size(ofValue: s))
        guard AudioObjectGetPropertyData(id, &p, 0, nil, &len, &s) == 0 else { return nil }
        return s?.takeRetainedValue() as String?
      }
      var p = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyStreamConfiguration, mScope: kAudioDevicePropertyScopeOutput,
        mElement: 0)
      guard AudioObjectGetPropertyDataSize(id, &p, 0, nil, &size) == 0 else { return nil }
      let buf = AudioBufferList.allocate(
        maximumBuffers: Int(size) / MemoryLayout<AudioBuffer>.stride + 1)
      defer { free(buf.unsafeMutablePointer) }
      guard AudioObjectGetPropertyData(id, &p, 0, nil, &size, buf.unsafeMutablePointer) == 0 else {
        return nil
      }
      let n = buf.reduce(0) { $0 + Int($1.mNumberChannels) }
      guard n > 0, let uid = string(kAudioDevicePropertyDeviceUID),
        let name = string(kAudioObjectPropertyName)
      else { return nil }
      return Device(id: uid, name: name, raw: id, channels: n)
    }
  }
}

struct AudioFailure: LocalizedError {
  let errorDescription: String?
  init(_ reason: String) { errorDescription = reason }
}

final class OutputRenderer {
  let clock: Transport
  let channel: Int, channels: Int
  let invalid = Atomic<Bool>(false)
  let active = Atomic<Bool>(false)
  init(rate: Int, channels: Int, channel: Int) {
    clock = Transport(rate)
    self.channels = channels
    self.channel = channel
  }
  func render(_ frames: Int, _ list: UnsafeMutableAudioBufferListPointer) {
    var base = 0
    var stride = 0
    var target: UnsafeMutablePointer<Float>?
    var valid = true
    for buffer in list {
      let width = Int(buffer.mNumberChannels)
      if let data = buffer.mData {
        memset(data, 0, Int(buffer.mDataByteSize))
        if Int(buffer.mDataByteSize) < frames * width * 4 {
          valid = false
        } else if channel >= base && channel < base + width && frames > 0 {
          target = data.assumingMemoryBound(to: Float.self).advanced(by: channel - base)
          stride = width
        }
      } else {
        valid = false
      }
      base += width
    }
    guard frames > 0 else { return }
    guard valid, base == channels, let target else {
      invalid.store(true, ordering: .relaxed)
      return
    }
    guard !invalid.load(ordering: .relaxed) else { return }
    clock.render(frames) { target[$0 * stride] = $1 }
    active.store(true, ordering: .relaxed)
  }
}

final class Audio {
  let device: Device
  private let unit: AudioUnit
  private let renderer: OutputRenderer
  var clock: Transport { renderer.clock }
  private var missed = 0

  static func check(_ status: OSStatus, _ stage: String) throws {
    guard status == noErr else { throw AudioFailure("\(stage) · Core Audio \(status)") }
  }
  private static func format(_ unit: AudioUnit) throws -> AudioStreamBasicDescription {
    var f = AudioStreamBasicDescription()
    var size = UInt32(MemoryLayout.size(ofValue: f))
    try check(
      AudioUnitGetProperty(
        unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &f, &size), "Leer formato"
    )
    return f
  }
  init(_ d: Device, _ channel: Int) throws {
    guard (0..<d.channels).contains(channel) else {
      throw AudioFailure("Canal fuera de rango. Elegí entre 1 y \(d.channels).")
    }
    var desc = AudioComponentDescription(
      componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_HALOutput,
      componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
    guard let component = AudioComponentFindNext(nil, &desc) else {
      throw AudioFailure("AUHAL no disponible")
    }
    var instance: AudioUnit?
    try Self.check(AudioComponentInstanceNew(component, &instance), "Crear salida")
    guard let u = instance else { throw AudioFailure("No se pudo crear AUHAL") }
    device = d
    unit = u
    var context: OutputRenderer?
    do {
      var id = d.raw
      try Self.check(
        AudioUnitSetProperty(
          u, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &id, 4),
        "Seleccionar dispositivo")
      let f = try Self.format(u)
      guard (8000...768000).contains(f.mSampleRate), Int(f.mChannelsPerFrame) == d.channels else {
        throw AudioFailure(
          "Formato inesperado · \(f.mChannelsPerFrame) canales a \(f.mSampleRate) Hz")
      }
      var input = AudioStreamBasicDescription(
        mSampleRate: f.mSampleRate, mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: kAudioFormatFlagsNativeFloatPacked | kAudioFormatFlagIsNonInterleaved,
        mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
        mChannelsPerFrame: f.mChannelsPerFrame, mBitsPerChannel: 32, mReserved: 0)
      try Self.check(
        AudioUnitSetProperty(
          u, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &input,
          UInt32(MemoryLayout.size(ofValue: input))),
        "Configurar \(d.channels) canales a \(Int(f.mSampleRate)) Hz")
      let r = OutputRenderer(rate: Int(f.mSampleRate), channels: d.channels, channel: channel)
      context = r
      var callback = AURenderCallbackStruct(
        inputProc: { ref, _, _, _, frames, data in
          guard let data else { return kAudio_ParamError }
          Unmanaged<OutputRenderer>.fromOpaque(ref).takeUnretainedValue().render(
            Int(frames), UnsafeMutableAudioBufferListPointer(data))
          return noErr
        }, inputProcRefCon: Unmanaged.passUnretained(r).toOpaque())
      try Self.check(
        AudioUnitSetProperty(
          u, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &callback,
          UInt32(MemoryLayout.size(ofValue: callback))), "Conectar audio")
      try Self.check(AudioUnitInitialize(u), "Inicializar salida")
      try Self.check(AudioOutputUnitStart(u), "Iniciar salida")
      renderer = r
    } catch {
      withExtendedLifetime(context) { Self.close(u) }
      throw error
    }
  }
  func validate() throws {
    var id: AudioDeviceID = 0
    var size: UInt32 = 4
    try Self.check(
      AudioUnitGetProperty(
        unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &id, &size),
      "Verificar salida")
    guard id == device.raw else { throw AudioFailure("Cambió el dispositivo de salida") }
    var running: UInt32 = 0
    try Self.check(
      AudioUnitGetProperty(
        unit, kAudioOutputUnitProperty_IsRunning, kAudioUnitScope_Global, 0, &running, &size),
      "Verificar motor")
    guard running != 0 else { throw AudioFailure("El motor de audio se detuvo") }
    if renderer.invalid.load(ordering: .relaxed) {
      throw AudioFailure("Distribución de canales incompatible")
    }
    let f = try Self.format(unit)
    guard f.mSampleRate == Double(clock.rate), Int(f.mChannelsPerFrame) == device.channels else {
      throw AudioFailure("Cambió el formato de la salida")
    }
    let received = renderer.active.exchange(false, ordering: .relaxed)
    let playing = clock.command.load(ordering: .relaxed) & 1 != 0
    missed = playing && !received ? missed + 1 : 0
    if missed >= 3 { throw AudioFailure("Core Audio dejó de pedir audio") }
  }
  private static func close(_ u: AudioUnit) {
    AudioOutputUnitStop(u)
    AudioUnitUninitialize(u)
    AudioComponentInstanceDispose(u)
  }
  deinit { withExtendedLifetime(renderer) { Self.close(unit) } }
}
