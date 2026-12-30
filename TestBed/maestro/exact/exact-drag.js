// Drags the screen so that it stops exactly where it should, every time. Maestro's own swipes coast when the finger
// lifts. This one goes back a little before it lifts, so there's nothing left to coast with.
//
// Everything is in points, with the phone upright:
//   SCREEN      the screen's size: "440x956"
//   START       where the finger goes down: "220,700"
//   DIRECTION   which way the finger moves: up, down, left, or right
//   DISTANCES   how far the screen scrolls in each drag, one after another: "200,200"

// Between drags, in milliseconds.
const PAUSE = 100

// How the finger starts, a position every 1/60 s. The screen follows it once it's gone 10 points, so it goes up to that
// slowly and waits there. Going straight on, it's sometimes farther by the time the screen follows, which stops short.
const START_OFFSETS = [4, 7, 9, 10, 10, 10, 10, 10]

// How far it's gone by then, which the screen doesn't scroll.
const SLACK = 10

// How far the finger goes back.
const BACK = 8

if (typeof TAPCAP_TOUCH_PORT === 'undefined') {
  throw new Error('TAPCAP_TOUCH_PORT is not set. Record this flow with TapCap, or start "maestro mcp --viewer-port=7011" and add "-e TAPCAP_TOUCH_PORT=7011".')
}

const [width, height] = SCREEN.split('x').map(Number)
const [startX, startY] = START.split(',').map(Number)
const [stepX, stepY] = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] }[DIRECTION]

// Down, Move, or Up, this far from where the finger started.
function touch(kind, offset) {
  const x = (startX + stepX * offset) / width
  const y = (startY + stepY * offset) / height
  const response = http.post('http://127.0.0.1:' + TAPCAP_TOUCH_PORT + '/api/device/input', {
    body: 'touch ' + kind + ' ' + x.toFixed(6) + ',' + y.toFixed(6)
  })

  if (!response.ok) {
    throw new Error('Maestro did not take the touch: ' + response.status + ' ' + response.body)
  }
}

function waitUntil(time) {
  while (Date.now() < time) {
  }
}

function drag(distance) {
  const farthest = distance + SLACK + BACK
  const offsets = [...START_OFFSETS]

  for (let step = 1; step <= 12; step++) {
    offsets.push(SLACK + (farthest - SLACK) * step / 12)
  }

  for (let step = 1; step <= BACK; step++) {
    offsets.push(farthest - step)
  }

  // 60 moves a second.
  const start = Date.now()
  touch('Down', 0)

  offsets.forEach((offset, index) => {
    waitUntil(start + (index + 1) * 1000 / 60)
    touch('Move', offset)
  })

  waitUntil(start + (offsets.length + 1) * 1000 / 60)
  touch('Up', farthest - BACK)
}

DISTANCES.split(',').map(Number).forEach((distance, index) => {
  if (index > 0) {
    waitUntil(Date.now() + PAUSE)
  }

  drag(distance)
})
