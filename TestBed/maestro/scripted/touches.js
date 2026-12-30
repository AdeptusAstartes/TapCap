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
