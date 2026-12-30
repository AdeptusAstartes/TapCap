//
//  FingerScriptGuide.swift
//  TapCap
//
//  Created on 12/30/26.
//

/// How an AI agent writes touches that Maestro's own commands can't make: fast taps, exact scrolls, and pinches. The MCP
/// server's `finger_script_guide` and `tapcap guide finger-scripts` both give it. It's apart from the preview guide,
/// which says when to read it, because most flows don't need it.
enum FingerScriptGuide {
    static let text = """
    # Moving the finger from a script

    A Maestro flow can run a script that moves the finger itself. TapCap draws those touches like any others. For iOS \
    simulators only, in a Maestro flow, with Maestro 2.6.0 or later. TapCap starts what the script needs when the flow \
    uses `TAPCAP_TOUCH_PORT`, so record or preview the flow with TapCap: plain `maestro test` stops at the script.

    ## When to use it
    Write the flow with Maestro's own commands first. Replace only the steps that need it:

    - **A tap is slow.** Maestro waits for the screen to stop moving before and after each tap, up to 3 seconds each time. \
    Next to an animation, a few taps can take 10 seconds. From a script they take as long as you say.
    - **A scroll has to stop in an exact place,** such as with a card's top at the top of the screen: use `drag`. Maestro's \
    swipes glide on, and stop somewhere a little different each time.
    - **Swipes have to follow each other quickly:** use `swipe`.
    - **Pinching:** use `pinch`. Maestro can't.
    - **They want the video to have a rhythm,** or to put it to music: see "On a beat".

    **Don't use `drag` on a carousel that snaps to its cards.** The card slides back, stops, and then snaps. Use `swipe`: \
    it lifts while still moving, so the card glides into place.

    ## How to add it
    1. Save the script at the end of this guide as `scripts/touches.js`, beside the flow. Don't change its timing.
    2. Run it from the flow, once for each group of touches. Put touches that follow each other in the same step, since an \
    ordinary tapOn after it waits for the screen again:

    ```yaml
    - runScript:
        file: scripts/touches.js
        env:
          SCREEN: "402x874"
          TOUCHES: "tap 52,812; wait 0.5; drag 201,700 up 300; wait 0.5; tap 201,400"
    - extendedWaitUntil:
        visible:
          id: "detail-title"
        timeout: 5000
    ```

    3. **Check after every script that it worked,** with extendedWaitUntil and something that's only on the screen it should \
    lead to, not on the one before as well. A script taps a position without looking: if the screen isn't ready, it misses, and the flow goes on. If \
    something has to load first, wait for it the same way before the script.

    ## Finding the numbers
    - **Everything is in points,** with the device held upright. Divide pixels in a screenshot or a TapCap recording by 3, or \
    by 2 on an iPad or iPhone SE. SCREEN is the whole screen's size in points.
    - **The numbers fit one screen size.** Tell the person: on another device they have to be measured again.
    - **For `drag`,** the distance is how far the screen scrolls: from where the thing is to where it should stop. Leave room \
    for 18 points more, and stay well inside the screen, away from its edges. For a long way, use several drags with \
    `wait 0.1` between them.
    - **After a tap,** wait 0.5 for a new screen, and 1 or more if there's something to read. Without waits, nobody can \
    follow the video.
    - **A `swipe`** through a carousel is about 0.25 seconds long, with 0.4 between swipes. Leave more before a tap: while \
    the screen is still moving, the tap misses.

    ## On a beat
    Only if they want it. Set the tempo once, at the top of the flow, above the `---`. Every script gets it:

    ```yaml
    env:
      BPM: "120"
      TAP_EARLY: "0.15"
      DRAG_EARLY: "0.25"
      SWIPE_EARLY: "0.3"
    ```

    Then write one touch to a beat, with no `wait`: `drag 201,700 up 300; drag 201,700 up 300; tap 52,812; rest; tap 201,400`.

    - The beat carries on through the whole flow. If the flow has to wait for something, the next touch is on the next beat.
    - 120 is about the fastest: a drag takes half a second.
    - Use `rest` where a screen is still moving, or people need a moment to see something. Use as few as you can, because \
    the rhythm drops at each one.
    - The `EARLY` values start touches a little before their beat, in seconds, so that what moves on the screen is on it. If \
    one screen opens slowly and looks late, start its touch earlier: `tap 201,373 early 0.4`.
    - **To check the timing by ear,** the person can have a click on each beat in the combined video: change_style with \
    clickTrack, then render. For the clicks to be right, the flow's first two touches have to be one beat apart, and the \
    second can't have an `early` of its own. The App Store preview never has clicks.
    - Every touch has to come from a script. Maestro's own taps, and typing, aren't on the beat.

    ## Checking it
    Record a take, and look at a frame after each touch. If a drag is off, change its distance by that much: it stops in \
    the same place every time. The finger goes back a little at the end of each drag, which shows in the video. That's \
    what makes it stop exactly, and it looks natural. Leave it in.

    If the script says TAPCAP_TOUCH_PORT isn't set, the flow wasn't run by TapCap.

    ## The script

    ```js
    \(Self.script)
    ```
    """

    /// The same as TestBed/maestro/scripted/touches.js, which the tests record. A test checks that they match.
    static let script = #"""
    // Moves one or two fingers itself, exactly when and where it's told, without Maestro's waits before and after each touch.
    //
    // SCREEN is the device's size in points, held upright: "440x956". TOUCHES is what to do, in order, with a semicolon
    // between steps. Positions are x,y in points, and times are in seconds:
    //
    //   tap 220,500                       a quick tap
    //   wait 0.5                          nothing, for this long
    //   drag 220,700 up 200               scrolls exactly 200 points: up, down, left, or right is the way the finger goes
    //   swipe 340,500 100,500 0.25        a quick swipe, and the screen glides on after it
    //   pinch 220,500 80 240 0.5          two fingers around a point, from 80 points apart to 240: apart zooms in
    //
    // BPM, if the flow sets it, puts the touches on a beat: "120" is one every half second, from one script of the flow to
    // the next. TAP_EARLY, DRAG_EARLY, and SWIPE_EARLY are how many seconds before its beat each kind of touch starts. Then
    // "rest" skips a beat, and "early 0.4" after a touch replaces the usual number.

    if (typeof TAPCAP_TOUCH_PORT === 'undefined') {
      throw new Error('TAPCAP_TOUCH_PORT is not set. Run this flow with TapCap, which sets it.')
    }

    const [width, height] = SCREEN.split('x').map(Number)

    // How long a tap is held.
    const HOLD = 0.08

    // How a drag starts, a move at a time. The screen follows the finger once it's gone 10 points, so it goes up to that
    // slowly and waits there. Going straight on, it's sometimes farther by the time the screen follows, which stops short.
    const DRAG_START = [4, 7, 9, 10, 10, 10, 10, 10]
    const SLACK = 10

    // How far a drag goes back before the finger lifts, so the screen doesn't coast.
    const BACK = 8

    function waitUntil(time) {
      while (Date.now() < time) {
      }
    }

    // Down, Move, or Up, with one finger or two.
    function touch(kind, fingers) {
      const points = fingers.map(([x, y]) => (x / width).toFixed(6) + ',' + (y / height).toFixed(6))
      const response = http.post('http://127.0.0.1:' + TAPCAP_TOUCH_PORT + '/api/device/input', {
        body: 'touch ' + kind + ' ' + points.join(' ')
      })

      if (!response.ok) {
        throw new Error('Maestro did not take the touch: ' + response.status + ' ' + response.body)
      }
    }

    // Puts the fingers down in the first position, moves them through the rest, 60 a second, and lifts them.
    function move(positions) {
      const start = Date.now()
      touch('Down', positions[0])

      positions.slice(1).forEach((fingers, index) => {
        waitUntil(start + (index + 1) * 1000 / 60)
        touch('Move', fingers)
      })

      touch('Up', positions[positions.length - 1])
    }

    // The numbers from one to another, evenly spaced, for moves that take this many seconds.
    function steps(from, to, seconds) {
      const count = Math.max(2, Math.round(seconds * 60))
      return Array.from({ length: count + 1 }, (_, index) => from + (to - from) * index / count)
    }

    function point(text) {
      return text.split(',').map(Number)
    }

    const actions = {
      wait(seconds) {
        waitUntil(Date.now() + Number(seconds) * 1000)
      },

      tap(at) {
        touch('Down', [point(at)])
        waitUntil(Date.now() + HOLD * 1000)
        touch('Up', [point(at)])
      },

      drag(from, direction, distance) {
        const [x, y] = point(from)
        const [stepX, stepY] = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] }[direction]
        const farthest = SLACK + Number(distance) + BACK
        const offsets = [0, ...DRAG_START, ...steps(SLACK, farthest, 0.2).slice(1)]

        for (let step = 1; step <= BACK; step++) {
          offsets.push(farthest - step)
        }

        // Still for one more move before it lifts.
        offsets.push(farthest - BACK)
        move(offsets.map((offset) => [[x + stepX * offset, y + stepY * offset]]))
      },

      swipe(from, to, seconds) {
        const [startX, startY] = point(from)
        const [endX, endY] = point(to)
        move(steps(0, 1, Number(seconds)).map((part) => [[startX + (endX - startX) * part, startY + (endY - startY) * part]]))
      },

      pinch(around, from, to, seconds) {
        const [x, y] = point(around)
        move(steps(Number(from) / 2, Number(to) / 2, Number(seconds)).map((half) => [[x - half, y], [x + half, y]]))
      }
    }

    // The screen moves a moment after the finger does, and that's what people see. So with a beat, touches start early.
    const EARLY = {
      tap: typeof TAP_EARLY === 'undefined' ? 0 : TAP_EARLY,
      drag: typeof DRAG_EARLY === 'undefined' ? 0 : DRAG_EARLY,
      swipe: typeof SWIPE_EARLY === 'undefined' ? 0 : SWIPE_EARLY
    }

    const beat = typeof BPM === 'undefined' ? null : 60000 / Number(BPM)
    let nextBeat = 0

    // Waits for the next beat this touch can be on. The flow's first one starts the count, which the flow keeps in "output"
    // for its other scripts.
    function waitForBeat(early) {
      if (output.firstBeat === undefined) {
        // The first request is slow. This one lifts a finger that isn't down, which does nothing.
        touch('Up', [[0, 0]])
        output.firstBeat = Date.now() + early + 50
      }

      nextBeat = Math.max(nextBeat, Math.ceil((Date.now() + early - output.firstBeat) / beat))
      waitUntil(output.firstBeat + nextBeat * beat - early)
      nextBeat += 1
    }

    TOUCHES.split(';').map((step) => step.trim()).filter(Boolean).forEach((step) => {
      const [touchStep, early] = step.split(/\s+early\s+/)
      const [name, ...values] = touchStep.split(/\s+/)

      if (name === 'rest' && beat) {
        waitForBeat(0)
        return
      }

      if (!actions[name]) {
        throw new Error('There is no touch called "' + name + '", in "' + step + '"')
      }

      if (beat && name !== 'wait') {
        waitForBeat(Number(early ?? EARLY[name] ?? 0) * 1000)
      }

      actions[name](...values)
    })
    """#
}
