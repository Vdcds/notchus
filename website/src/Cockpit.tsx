import { useEffect, useState } from 'react'
import {
  ArrowCounterClockwiseIcon, CaretLeftIcon, CheckIcon, ChecksIcon, CpuIcon,
  PauseIcon, PlayIcon, SquaresFourIcon, TimerIcon,
} from '@phosphor-icons/react'
import { Bars, clock, type Media } from './Media'
import { modes, type Navigate } from './modes'
import { spaces } from './Panels'

const tasks = ['Review the new Home layout', 'Record a walkthrough', 'Send the release notes']
const duration = 25 * 60

export function useFocus() {
  const [done, setDone] = useState<number[]>([])
  const [remaining, setRemaining] = useState(duration)
  const [running, setRunning] = useState(false)
  useEffect(() => {
    if (!running) return
    const end = Date.now() + remaining * 1000
    const timer = window.setInterval(() => {
      const left = Math.max(0, Math.ceil((end - Date.now()) / 1000))
      setRemaining(left)
      if (!left) setRunning(false)
    }, 1000)
    return () => clearInterval(timer)
  }, [running])
  return {
    done, remaining, running,
    reset: () => { setRunning(false); setRemaining(duration) },
    toggle: () => { if (!remaining) setRemaining(duration); setRunning(!running) },
    check: (i: number) => setDone(done.includes(i) ? done.filter((id) => id !== i) : [...done, i]),
  }
}
type Focus = ReturnType<typeof useFocus>

function Dial({ fraction, space }: { fraction: number; space?: number }) {
  return (
    <span className="dial" aria-hidden>
      <svg viewBox="0 0 100 100">
        {Array.from({ length: 49 }, (_, i) => (
          <path key={i} d={i % 6 ? 'M50 4v5' : 'M50 4v10'}
            stroke={i / 48 <= fraction ? 'currentColor' : '#ffffff38'}
            strokeWidth={i % 6 ? 1.5 : 2.5} strokeLinecap="round"
            transform={'rotate(' + (i * 270 / 48 - 135) + ' 50 50)'} />
        ))}
        <circle cx="50" cy="4" r="3.6" fill="currentColor"
          transform={'rotate(' + (fraction * 270 - 135) + ' 50 50)'} />
      </svg>
      {space === undefined ? <TimerIcon /> : <span>0{space + 1}<b>SPACE</b></span>}
    </span>
  )
}

export function Cockpit({ media, go, space, focus }: {
  media: Media; go: Navigate; space: number; focus: Focus
}) {
  const [tools, showTools] = useState(false)
  const open = tasks.length - focus.done.length
  const currentSpace = spaces[space] ?? spaces[0]
  const sameDisplayCount = spaces.filter((s) => s.display === currentSpace.display).length
  return (
    <div className="home">
      {tools ? (
        <div className="tool-grid">
          {modes.filter(({ id }) => id !== 'home' && id !== 'idle').map(({ name, icon: Icon, id }) => (
            <button key={id} onClick={() => go(id)}><Icon />{name}</button>
          ))}
        </div>
      ) : (
        <div className="cluster">
          <svg className="contours" viewBox="0 0 260 110" preserveAspectRatio="none" aria-hidden>
            {Array.from({ length: 19 }, (_, i) => (
              <path key={i} d={'M-5 ' + (69 + i * 3) + ' Q50 ' + (115 + i * 2) + ' 100 ' + (84 + i * 2) +
                ' T190 ' + (83 + i * 3) + ' T270 ' + (60 + i * 2)} />
            ))}
          </svg>
          {focus.running ? (
            <button className="readout-main timed" onClick={() => go('clock')}>
              <Dial fraction={focus.remaining / duration} />
              <span><small>Focus timer</small>{clock(focus.remaining)}</span>
            </button>
          ) : (
            <button className="readout-main" onClick={() => go('spaces')} aria-label={'Space ' + currentSpace.index + ', ' + currentSpace.app}>
              <Dial fraction={currentSpace.index / sameDisplayCount} space={currentSpace.index - 1} />
              <span><small>{currentSpace.display} · {currentSpace.full ? 'Full screen' : 'Desktop'}</small>{currentSpace.app}</span>
            </button>
          )}
          <div className="status">
            <button onClick={() => go('agents')}>
              <span><CpuIcon />Threads<em>2 active</em></span>
              <small>Build SwiftUI panel</small>
            </button>
            <button onClick={() => go('tasks')}>
              <span><ChecksIcon />Tasks<em>{open ? open + ' open' : 'Clear'}</em></span>
            </button>
          </div>
        </div>
      )}
      <div className="home-strip">
        <button className="quick-play" aria-label={media.playing ? 'Pause' : 'Play'} onClick={media.toggle}>
          {media.playing ? <PauseIcon weight="fill" /> : <PlayIcon weight="fill" />}
        </button>
        <button onClick={() => go('media')}><Bars count={3} active={media.playing} />{media.track.name} · {media.track.artist}</button>
        <button aria-expanded={tools} onClick={() => showTools(!tools)}>
          {tools ? <><CaretLeftIcon />Back</> : <><SquaresFourIcon />All tools</>}
        </button>
      </div>
    </div>
  )
}

export function FocusClock({ focus }: { focus: Focus }) {
  return (
    <div className="focus-demo">
      <Dial fraction={focus.remaining / duration} />
      <div>
        <small>Focus timer</small>
        <strong>{clock(focus.remaining)}</strong>
        <button onClick={focus.toggle}>{focus.running ? 'Pause' : focus.remaining === duration ? 'Start' : focus.remaining ? 'Resume' : 'Restart'}</button>
        <button aria-label="Reset timer" onClick={focus.reset}><ArrowCounterClockwiseIcon /></button>
      </div>
    </div>
  )
}

export function Tasks({ focus, go }: { focus: Focus; go: Navigate }) {
  return (
    <div className="task-demo">
      <div className="between"><strong>Today’s tasks</strong><button onClick={() => go('clock')}><TimerIcon />Focus timer</button></div>
      {tasks.map((task, i) => (
        <button key={task} onClick={() => focus.check(i)} aria-pressed={focus.done.includes(i)}>
          <span>{focus.done.includes(i) && <CheckIcon weight="bold" />}</span>{task}
        </button>
      ))}
    </div>
  )
}
