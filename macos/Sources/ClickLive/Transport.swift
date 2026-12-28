import Foundation
import Synchronization

final class Transport {
  // One atomic snapshot per buffer. Generation changes on every start.
  let command = Atomic<UInt64>(0)
  let preview = Atomic<Bool>(false)
  var testing = false
  let position = Atomic<Int>(0)
  let rate: Int
  let bank: [[Float]]
  var generation: UInt64 = 0
  var interval = 0
  var phase = 0, index = 0, count = 4, sample = Int.max, voice = 0
  var gain: Float = 0
  init(_ rate: Int) {
    self.rate = rate
    bank = (0..<6).map { i in
      var seed: UInt32 = 123
      return (0..<(rate / 16)).map { n -> Float in
        seed = seed &* 1_664_525 &+ 1_013_904_223
        let t = Double(n) / Double(rate)
        let x = t * 2 * Double.pi * (i % 2 == 1 ? 1.45 : 1)
        let noise = Double(seed) / 2_147_483_648 - 1
        let tone: Double
        switch i / 2 {
        case 0: tone = sin(1100 * x)
        case 1: tone = 0.7 * sin(760 * x) + 0.3 * sin(1860 * x)
        default: tone = 0.55 * noise + 0.45 * sin(1730 * x)
        }
        return Float(tone * exp(-120 * t) * min(1, t * 5000) * (i % 2 == 1 ? 0.9 : 0.65))
      }
    }
  }
  func set(_ run: Bool, _ bpm: Int, _ beats: Int, _ sound: Int, _ volume: Int, dotted: Bool = false)
  {
    let old = command.load(ordering: .relaxed)
    var gen = old >> 32
    if run && old & 1 == 0 { gen += 1 }
    var word = UInt64(bpm * 2 + beats * 1024 + sound * 16384 + volume * 65536)
    if dotted { word |= 1 << 23 }
    word |= gen << 32
    command.store(word | (run ? 1 : 0), ordering: .releasing)
  }
  @inline(__always) func render(_ frames: Int, _ write: (Int, Float) -> Void) {
    let w = command.load(ordering: .acquiring)
    let running = w & 1 == 1
    if preview.exchange(false, ordering: .relaxed) && !running {
      testing = true
      voice = Int((w >> 14) & 3) * 2 + 1
      sample = 0
    }
    if running { testing = false }
    let target = running || testing ? Float((w >> 16) & 127) / 100 : 0
    let bpm = Int((w >> 1) & 511)
    let period = rate * 60
    if generation != w >> 32 {
      generation = w >> 32
      interval = period
      phase = period
      index = 0
    }
    if !running { position.store(0, ordering: .relaxed) }
    for n in 0..<frames {
      if running {
        if phase >= interval {
          phase -= interval
          if index == 0 {
            count = Int((w >> 10) & 15)
            interval = period * (w & (1 << 23) == 0 ? 1 : 3)
          }
          voice = Int((w >> 14) & 3) * 2 + (index == 0 ? 1 : 0)
          sample = 0
          position.store(count * 16 + index + 1, ordering: .relaxed)
          index = (index + 1) % count
        }
        phase += bpm
      }
      gain += max(-0.01, min(0.01, target - gain))
      var value: Float = 0
      if sample < bank[voice].count {
        value = bank[voice][sample] * gain
        sample += 1
        if sample == bank[voice].count { testing = false }
      }
      write(n, value)
    }
  }
}
