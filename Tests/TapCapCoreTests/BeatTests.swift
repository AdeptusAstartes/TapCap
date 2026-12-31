//
//  BeatTests.swift
//  TapCap
//
//  Created on 12/30/26.
//

import Foundation
import Testing
@testable import TapCapCore

/// The beat a flow says it has, and the clicks it makes.
struct BeatTests {
    @Test func onlyTheFlowsOwnEnvGivesItABeat() {
        let flow = """
        # BPM: 90
        appId: com.example.app
        env:
          # The tempo
          BPM: "120"
          TAP_EARLY: 0.15 # seconds
          DRAG_EARLY: "0.25"
        name: Preview
        ---
        - runScript:
            file: beat.js
            env:
              SWIPE_EARLY: "0.3"
        """

        #expect(Beat.read(flow: flow) == Beat(tempo: 120, tapEarly: 0.15, dragEarly: 0.25, swipeEarly: 0))
        #expect(Beat.read(flow: "appId: com.example.app\n---\n- runScript:\n    env:\n      BPM: \"120\"") == nil)
        #expect(Beat.read(flow: "appId: com.example.app\nenv:\n  BPM: \"0\"\n---\n") == nil)
    }

    /// The first touch lands late, so the second decides. A drag that goes back starts earlier than a tap or a swipe.
    @Test func theSecondTouchPlacesTheBeat() throws {
        let beat = Beat(tempo: 120, tapEarly: 0.15, dragEarly: 0.25, swipeEarly: 0.3)
        let tap = self.touch(kind: .tap, start: 0.79, path: [])

        #expect(try #require(beat.first(touches: [self.touch(kind: .swipe, start: 1.25, path: [0, 218, 200]), tap])).isNear(value: 1.0))
        #expect(try #require(beat.first(touches: [tap, self.touch(kind: .swipe, start: 1.25, path: [0, 100, 200])])).isNear(value: 1.05))
        #expect(try #require(beat.first(touches: [tap])).isNear(value: 0.94))
        #expect(beat.first(touches: []) == nil)
    }

    /// Clicks go both ways from the first beat, and every fourth is higher.
    @Test func clicksAreSteadyThroughTheVideo() {
        let clicks = ClickTrack(firstBeat: 1, interval: 0.5)
        let quarterOfHigh = 1 / 1600.0 / 4
        let quarterOfLow = 1 / 1000.0 / 4

        for beat in 0..<20 {
            let time = Double(beat) * 0.5
            let isHigh = (beat - 2) % 4 == 0
            #expect(clicks.level(at: time + (isHigh ? quarterOfHigh : quarterOfLow)) > 0.65)
            #expect(clicks.level(at: time + 0.1) == 0)

            // Half of a high click's wave is only partway through a low one's.
            #expect((abs(clicks.level(at: time + 2 * quarterOfHigh)) < 0.01) == isHigh)
        }
    }

    private func touch(kind: Touch.Kind, start: Double, path: [Double]) -> Touch {
        let last = path.last ?? 0
        var touch = Touch(kind: kind, start: start, from: VideoPoint(x: 0, y: 0), to: VideoPoint(x: last, y: 0), move: 0.4)
        touch.path = path.map { x in
            return PathPoint(time: 0, point: VideoPoint(x: x, y: 0))
        }
        return touch
    }
}

private extension Double {
    func isNear(value: Double) -> Bool {
        return abs(self - value) < 0.0001
    }
}
