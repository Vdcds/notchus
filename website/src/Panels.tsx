import { useState, useEffect, useRef, type CSSProperties } from 'react'
import {
  ArrowClockwiseIcon,
  CaretRightIcon,
  CheckIcon,
  CodeIcon,
  CopyIcon,
  CubeIcon,
  CursorClickIcon,
  DesktopIcon,
  FigmaLogoIcon,
  FolderIcon,
  GithubLogoIcon,
  GlobeIcon,
  KeyboardIcon,
  LaptopIcon,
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
import { Bars, clock, Slider } from './Media'
import { modes, type Navigate } from './modes'

export const spaces = [
  { id: 0, app: 'Finder', icon: FolderIcon, display: 'Built-in', pos: 'Bottom', index: 1, full: false, bg: 0 },
  { id: 1, app: 'T3 Code', icon: TerminalIcon, display: 'Built-in', pos: 'Bottom', index: 2, full: true, bg: 1 },
  { id: 2, app: 'Figma', icon: FigmaLogoIcon, display: 'Built-in', pos: 'Bottom', index: 3, full: true, bg: 2 },
  { id: 3, app: 'Chrome', icon: GlobeIcon, display: 'EK240Y G0', pos: 'Top', index: 1, full: false, bg: 1 },
  { id: 4, app: 'YouTube', icon: DesktopIcon, display: 'EK240Y G0', pos: 'Top', index: 2, full: true, bg: 2 },
] as const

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
        <strong>T3 Code usage <small className="low">16% left</small></strong>
        {[
          [84, '5h', '#ffb638', clock(reset)],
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

export function Spaces({
  space,
  switchSpace,
}: {
  space: number
  switchSpace: (id: number) => void
}) {
  const [filter, setFilter] = useState<'all' | 'Built-in' | 'EK240Y G0'>('all')
  const groups = [
    { name: 'Built-in' as const, pos: 'BOTTOM', builtIn: true, color: '#9ce9cc', items: spaces.filter((s) => s.display === 'Built-in') },
    { name: 'EK240Y G0' as const, pos: 'TOP', builtIn: false, color: '#5ca9ff', items: spaces.filter((s) => s.display === 'EK240Y G0') },
  ].filter((g) => filter === 'all' || g.name === filter)

  return (
    <div className="spaces-multi">
      <div className="between spaces-bar">
        <div>
          {(['all', 'Built-in', 'EK240Y G0'] as const).map((key) => (
            <button
              key={key}
              aria-pressed={filter === key}
              onClick={() => setFilter(key)}
            >
              {key === 'all' ? 'All (5)' : key}
            </button>
          ))}
        </div>
        <small>
          <CursorClickIcon /> Click to jump cursor
        </small>
      </div>
      <div className="display-groups">
        {groups.map((group) => (
          <div
            key={group.name}
            className="display-group"
            style={{ '--grp': group.color } as CSSProperties}
          >
            <div className="group-head">
              {group.builtIn ? <LaptopIcon weight="bold" /> : <DesktopIcon weight="bold" />}
              <strong>{group.name}</strong>
              <em>{group.pos}</em>
            </div>
            <div className="group-cards">
              {group.items.map((item) => {
                const Icon = item.icon
                const active = space === item.id
                return (
                  <button
                    key={item.id}
                    aria-pressed={active}
                    onClick={() => switchSpace(item.id)}
                  >
                    <span className={'mini bg-' + item.bg}>
                      <b>{item.index}</b>
                      {active && <i>LIVE</i>}
                      <span>
                        <Icon weight="fill" />
                      </span>
                    </span>
                    <strong>{item.app}</strong>
                    <small>{item.full ? 'Full' : 'Desk'}</small>
                  </button>
                )
              })}
            </div>
          </div>
        ))}
      </div>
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
