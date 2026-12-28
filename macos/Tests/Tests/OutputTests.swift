import CoreAudio
import XCTest

@testable import ClickLive

final class OutputTests: XCTestCase {
  func testDanteChannelEight() {
    for widths in [[8], [2, 2, 2, 2], Array(repeating: 1, count: 8), [2]] {
      let list = AudioBufferList.allocate(maximumBuffers: widths.count)
      list.unsafeMutablePointer.pointee.mNumberBuffers = UInt32(widths.count)
      defer {
        for b in list { b.mData?.deallocate() }
        free(list.unsafeMutablePointer)
      }
      for (i, w) in widths.enumerated() {
        let data = UnsafeMutableRawPointer.allocate(byteCount: 256 * w, alignment: 4)
        data.initializeMemory(as: Float.self, repeating: 1, count: 64 * w)
        list[i] = AudioBuffer(
          mNumberChannels: UInt32(w), mDataByteSize: UInt32(256 * w), mData: data)
      }
      let r = OutputRenderer(rate: 48000, channels: 8, channel: 7)
      r.clock.set(true, 120, 4, 0, 50)
      r.render(64, list)
      XCTAssertEqual(r.invalid.load(ordering: .relaxed), widths == [2])
      var base = 0
      for b in list {
        let w = Int(b.mNumberChannels)
        let p = b.mData!.assumingMemoryBound(to: Float.self)
        for c in 0..<w {
          XCTAssertEqual((0..<64).contains { p[$0 * w + c] != 0 }, base + c == 7)
        }
        base += w
      }
    }
  }
}
