import { useState, useEffect, useRef, type CSSProperties } from 'react'
import {
  ArrowClockwiseIcon,
  CaretRightIcon,
  CheckIcon,
  CodeIcon,
  CopyIcon,
  CubeIcon,
  DesktopIcon,
  FigmaLogoIcon,
  FolderIcon,
  GithubLogoIcon,
  KeyboardIcon,
  MagnifyingGlassIcon,
  MicrophoneIcon,
  MoonStarsIcon,
  PauseIcon,
  PencilSimpleIcon,
  PlayIcon,
  SunIcon,
  TerminalIcon,
  VideoCameraIcon,
} from '@phosphor-icons/react'
import { Bars, clock, Cover, Slider, Transport, Volume, type Media } from './Media'
import { modes, type Navigate } from './modes'

export const spaces = [
  { app: 'Finder', icon: FolderIcon },
  { app: 'T3 Code', icon: TerminalIcon },
  { app: 'Figma', icon: FigmaLogoIcon },
]

export function Ring({ value, color }: { value: number; color: string }) {
  return (
    <span className="ring" style={{ '--tint': color } as CSSProperties}>
      <svg viewBox="0 0 44 44" aria-hidden>
        <circle cx="22" cy="22" r="19" pathLength="100" />
        <circle cx="22" cy="22" r="19" pathLength="100" strokeDasharray={value + ' 100'} />
      </svg>
      {value}%
    </span>
  )
}
type Light = { light: number; setLight: (n: number) => void }
function Brightness({ light, setLight }: Light) {
  return (
    <div className="brightness">
      <SunIcon weight="fill" />
      <Slider label="Brightness" value={light} set={setLight} />
    </div>
  )
}

export function Home({
  media,
  go,
  space,
  ...light
}: Light & { media: Media; go: Navigate; space: number }) {
  return (
    <div className="home">
      <div className="split">
        <div>
          <button className="now" onClick={() => go('media')}>
            <Cover media={media} />
            <span>
              {media.track.name}
              <small>{media.track.artist}</small>
            </span>
          </button>
          <Transport media={media} />
        </div>
        <button className="summary" onClick={() => go('agents')}>
          <Ring value={64} color="#ffab38" />
          <span>
            T3 Code <small>2 active</small>
            <small>1 approval</small>
          </span>
        </button>
      </div>
      <button className="home-spaces between" onClick={() => go('spaces')}>
        {spaces.map(({ icon: Icon }, i) => (
          <span key={i} className={space === i ? 'current' : ''}>
            <Icon />
            Space {i + 1}
          </span>
        ))}
        <CaretRightIcon />
      </button>
      <div className="between">
        <Volume media={media} />
        <Brightness {...light} />
        <button onClick={() => go('tray')}>
          TUCK <CaretRightIcon />
        </button>
      </div>
    </div>
  )
}

export function Agents() {
  const [selected, select] = useState(false)
  const [reset, setReset] = useState(2354)
  useEffect(() => {
    const timer = window.setInterval(() => setReset((t) => (t > 0 ? t - 1 : 18000)), 1000)
    return () => clearInterval(timer)
  }, [])
  return (
    <div className="agents split">
      <div>
        <strong>T3 Code usage</strong>
        {[
          [64, '5h', '#ffb638', clock(reset)],
          [38, 'Week', '#4cda8a', '3d 4h'],
        ].map(([value, span, color, until]) => (
          <div key={span} className="quota">
            <Ring color={String(color)} value={Number(value)} />
            <div>
              <span>
                {span} <small>↻ {until}</small>
              </span>
              <meter min="0" max="100" value={value} style={{ color: String(color) }} />
            </div>
          </div>
        ))}
      </div>
      <div className="runs">
        <strong>
          <i />2 active agents
        </strong>
        <small>
          <CodeIcon /> Build SwiftUI panel
        </small>
        <small>
          <CodeIcon /> Run unit tests
        </small>
        <button onClick={() => select(!selected)} aria-expanded={selected}>
          {selected ? 'Run build script?' : '1 approval pending'}
          <CaretRightIcon />
        </button>
      </div>
    </div>
  )
}

type Motion = { reduced: boolean; visible: boolean }

export function Dictation({ reduced, visible }: Motion) {
  const words = 'Send the latest build to the design team before our call this afternoon.'.split(' ')
  const [count, setCount] = useState(reduced ? words.length : 3)
  const [live, setLive] = useState(!reduced)
  useEffect(() => {
    if (!live || !visible) return
    const timer = window.setTimeout(
      () => setCount((n) => (n === words.length ? 1 : n + 1)),
      count === words.length ? 2700 : 480,
    )
    return () => clearTimeout(timer)
  }, [live, count, words.length, visible])

  return (
    <div className="dictation">
      <div className="between">
        <strong>
          <MicrophoneIcon weight="fill" />
          {live ? 'Listening' : 'Transcript'}
        </strong>
        <Bars active={live} count={9} />
        <button onClick={() => setLive(!live)}>{live ? 'Stop' : 'Resume'}</button>
      </div>
      <p>
        {words.slice(0, count).join(' ')}
        {live && <i />}
      </p>
      <small>Sample voice · Microphone off</small>
    </div>
  )
}

const scriptText =
  'Look right here.\nJust below the camera.\nYou can read the next line\nwithout looking away.\nSlow it down, take a breath,\nand keep talking.'
export function Prompter({ reduced, visible }: Motion) {
  const [text, edit] = useState(scriptText)
  const [editing, setEditing] = useState(false)
  const [playing, setPlaying] = useState(!reduced)
  const [size, setSize] = useState(1)
  const [speed, setSpeed] = useState(1)
  const [slim, setSlim] = useState(false)
  const scroll = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const element = scroll.current
    if (!element || !playing || editing || !visible) return
    let frame: number
    let last = performance.now()
    let distance = element.scrollTop
    function advance(now: number) {
      if (!element) return
      distance += Math.min(now - last, 100) * speed * 0.016
      if (distance >= element.scrollHeight - element.clientHeight) distance = 0
      element.scrollTop = distance
      last = now
      frame = requestAnimationFrame(advance)
    }
    frame = requestAnimationFrame(advance)
    return () => cancelAnimationFrame(frame)
  }, [playing, editing, speed, visible])

  return (
    <div className={'prompter' + (slim && !editing ? ' slim' : '')}>
      {editing ? (
        <textarea autoFocus aria-label="Edit script" value={text} onChange={(e) => edit(e.target.value)} />
      ) : (
        <div className="script" ref={scroll} style={{ fontSize: size + 'em' }}>
          {text}
        </div>
      )}
      <div className="between">
        <button
          aria-label={playing ? 'Pause script' : 'Play script'}
          disabled={editing}
          onClick={() => setPlaying(!playing)}
        >
          {playing ? <PauseIcon weight="fill" /> : <PlayIcon weight="fill" />}
        </button>
        <button
          aria-label="Restart script"
          onClick={() => {
            setPlaying(false)
            scroll.current?.scrollTo(0, 0)
          }}
          disabled={editing}
        >
          <ArrowClockwiseIcon />
        </button>
        <button aria-label="Scroll speed" onClick={() => setSpeed(speed === 2 ? 0.5 : speed + 0.5)}>
          {speed}×
        </button>
        <button aria-label="Font size" onClick={() => setSize(size >= 1.3 ? 0.85 : size + 0.15)}>
          Aa
        </button>
        <button
          aria-label="Eye-line strip"
          aria-pressed={slim}
          disabled={editing}
          onClick={() => setSlim(!slim)}
        >
          <VideoCameraIcon />
        </button>
        <button
          aria-label={editing ? 'Save script' : 'Edit script'}
          disabled={editing && !text.trim()}
          onClick={() => setEditing(!editing)}
        >
          {editing ? <CheckIcon /> : <PencilSimpleIcon />}
        </button>
      </div>
    </div>
  )
}

export function Spaces({ space, switchSpace }: { space: number; switchSpace: (id: number) => void }) {
  return (
    <div className="spaces">
      {spaces.map(({ app, icon: Icon }, i) => (
        <button key={app} aria-pressed={space === i} onClick={() => switchSpace(i)}>
          <span className={'mini bg-' + i}>
            <span>
              <Icon weight="fill" />
            </span>
          </span>
          Space {i + 1}
          <small>{app}</small>
        </button>
      ))}
    </div>
  )
}

export const apps = [
  { app: 'TUCK', icon: CubeIcon },
  { app: 'GitHub', icon: GithubLogoIcon },
  { app: 'Keyboard', icon: KeyboardIcon },
  { app: 'Clipboard', icon: CopyIcon },
]
export function Tray({
  night,
  toggleNight,
  app,
  selectApp,
  ...light
}: Light & {
  night: boolean
  toggleNight: () => void
  app: string
  selectApp: (app: string) => void
}) {
  return (
    <div className="tray">
      <div className="between">
        <strong>
          <DesktopIcon />
          Display
        </strong>
        {[25, 60, 100].map((step, i) => (
          <button key={step} onClick={() => light.setLight(step)}>
            {['Dim', 'Mid', 'Max'][i]}
          </button>
        ))}
        <button aria-label="Night Shift" aria-pressed={night} onClick={toggleNight}>
          <MoonStarsIcon weight="fill" />
        </button>
      </div>
      <div className="between">
        <Brightness {...light} />
        {light.light}%
      </div>
      <div className="between apps">
        <span>
          Menu bar<small>{app || 'Choose an app'}</small>
        </span>
        {apps.map(({ app: name, icon: Icon }) => (
          <button
            key={name}
            aria-pressed={name === app}
            aria-label={name}
            title={name}
            onClick={() => selectApp(name)}
          >
            <Icon weight="fill" />
          </button>
        ))}
      </div>
    </div>
  )
}

export function Search({
  go,
  openApp,
  switchSpace,
}: {
  go: Navigate
  openApp: (app: string) => void
  switchSpace: (id: number) => void
}) {
  const [query, setQuery] = useState('')
  const results = [
    ...modes.map((m) => ({ name: m.name, run: () => go(m.id) })),
    ...apps.map((a) => ({ name: a.app, run: () => openApp(a.app) })),
    ...spaces.map((s, i) => ({ name: 'Space ' + (i + 1) + ' · ' + s.app, run: () => switchSpace(i) })),
    { name: 'T3 · Build SwiftUI panel', run: () => go('agents') },
    { name: 'T3 · Run unit tests', run: () => go('agents') },
    { name: 'Display brightness', run: () => go('tray') },
  ].filter((item) => item.name.toLowerCase().includes(query.trim().toLowerCase()))
  return (
    <div className="lookup">
      <label>
        <MagnifyingGlassIcon />
        <input
          aria-label="Quick Lookup"
          placeholder="Quick Lookup"
          autoFocus
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter') results[0]?.run()
          }}
        />
      </label>
      <div>
        {results.map(({ name, run }) => (
          <button className="between" key={name} onClick={run}>
            {name}
            <CaretRightIcon />
          </button>
        ))}
        {!results.length && <small>No matches for “{query}”</small>}
      </div>
    </div>
  )
}
