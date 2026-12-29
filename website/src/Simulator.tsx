import { useEffect, useRef, useState, type CSSProperties } from 'react'
import {
  AppleLogoIcon,
  BatteryFullIcon,
  CaretUpIcon,
  CursorClickIcon,
  MagnifyingGlassIcon,
  MicrophoneIcon,
  SlidersHorizontalIcon,
  WifiHighIcon,
} from '@phosphor-icons/react'
import { modes, type Mode } from './modes'
import { Bars, Cover, Deck, FullScreenStage, useMedia, type MediaStage } from './Media'
import { Agents, Dictation, Prompter, Search, Spaces, spaces, Tray } from './Panels'
import { Cockpit, FocusClock, Tasks, useFocus } from './Cockpit'
import { SystemPanel } from './SystemPanel'
import './simulator.css'

function MenuBar({ space }: { space: number }) {
  const current = spaces[space] ?? spaces[0]
  return (
    <div aria-hidden className="menu-bar between">
      <div>
        <AppleLogoIcon weight="fill" />
        <strong>{current.app}</strong>
        <span>File</span>
        <span>Edit</span>
        <span>View</span>
        <span>Go</span>
        <span>Window</span>
        <span>Help</span>
      </div>
      <div>
        <BatteryFullIcon weight="fill" />
        <WifiHighIcon weight="bold" />
        <MagnifyingGlassIcon weight="bold" />
        <SlidersHorizontalIcon weight="fill" />
        <span>Mon Dec 29</span>9:41 AM
      </div>
    </div>
  )
}

function useReducedMotion() {
  const [reduced, setReduced] = useState(() => matchMedia('(prefers-reduced-motion: reduce)').matches)
  useEffect(() => {
    const query = matchMedia('(prefers-reduced-motion: reduce)')
    const change = () => setReduced(query.matches)
    query.addEventListener('change', change)
    return () => query.removeEventListener('change', change)
  }, [])
  return reduced
}

export function Simulator({
  mode,
  setMode,
  mediaStage,
  setMediaStage,
}: {
  mode: Mode
  setMode: (mode: Mode) => void
  mediaStage: MediaStage
  setMediaStage: (stage: MediaStage) => void
}) {
  const [peek, setPeek] = useState(false)
  const [space, setSpace] = useState(1)
  const [jumpToast, setJumpToast] = useState<string | null>(null)
  const [app, selectApp] = useState('')
  const [night, setNight] = useState(false)
  const [light, setLight] = useState(85)
  const [visible, setVisible] = useState(true)
  const stage = useRef<HTMLElement>(null)
  const notch = useRef<HTMLDivElement>(null)
  const toastTimer = useRef<number | undefined>(undefined)
  const reduced = useReducedMotion()
  const media = useMedia(visible)
  const focus = useFocus()
  const active = peek && mode === 'idle' ? 'home' : mode
  const currentSpace = spaces[space] ?? spaces[0]

  function go(id: Mode) {
    setPeek(false)
    setMediaStage(null)
    setMode(id)
  }

  function switchSpace(id: number) {
    const target = spaces[id]
    if (!target) return
    setSpace(id)
    setJumpToast(`Cursor jumped → ${target.display} · Space ${target.index} (${target.app})`)
    window.clearTimeout(toastTimer.current)
    toastTimer.current = window.setTimeout(() => setJumpToast(null), 2400)
  }

  useEffect(() => {
    // The wings unmount as the pointer enters. Listen on the persistent shell
    // so a quick exit still closes the preview after the target is replaced.
    const shell = notch.current!
    const closePeek = () => setPeek(false)
    shell.addEventListener('pointerleave', closePeek)
    return () => shell.removeEventListener('pointerleave', closePeek)
  }, [])

  useEffect(() => {
    const observer = new IntersectionObserver(([entry]) => setVisible(entry.isIntersecting))
    observer.observe(stage.current!)
    return () => observer.disconnect()
  }, [])

  useEffect(() => {
    function onKey(e: KeyboardEvent) {
      if (!visible) return
      if (mediaStage) {
        if (e.key === 'Escape') {
          e.preventDefault()
          setMediaStage(null)
          return
        }
        if (e.key.toLowerCase() === 'l') {
          e.preventDefault()
          setMediaStage(mediaStage === 'artwork' ? 'lyrics' : 'artwork')
          return
        }
        if (e.code === 'Space' && stage.current?.contains(document.activeElement)) {
          e.preventDefault()
          media.toggle()
          return
        }
      }
      if (e.key === 'Escape' && stage.current?.contains(document.activeElement)) {
        go('idle')
        return
      }
      if (!e.ctrlKey || !e.altKey || e.repeat) return
      if (e.code === 'KeyN' || e.code === 'KeyD') {
        e.preventDefault()
        const target = e.code === 'KeyD' ? 'dictation' : 'home'
        go(mode === target ? 'idle' : target)
      }
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [mode, visible, setMode, mediaStage, setMediaStage, media])

  const panel = () => {
    switch (active) {
      case 'home':
        return <Cockpit {...{ media, go, space, focus }} />
      case 'clock':
        return <FocusClock focus={focus} />
      case 'tasks':
        return <Tasks focus={focus} go={go} />
      case 'media':
        return <Deck media={media} openStage={(next) => setMediaStage(next)} />
      case 'system':
        return <SystemPanel />
      case 'agents':
        return <Agents />
      case 'dictation':
        return <Dictation visible={visible} reduced={reduced} key={String(reduced)} />
      case 'prompter':
        return <Prompter visible={visible} reduced={reduced} key={String(reduced)} />
      case 'spaces':
        return <Spaces {...{ space, switchSpace }} />
      case 'tray':
        return <Tray {...{ app, selectApp, light, setLight, night }} toggleNight={() => setNight(!night)} />
      case 'search':
        return (
          <Search
            go={go}
            openApp={(name) => {
              selectApp(name)
              go('tray')
            }}
            switchSpace={(i) => {
              switchSpace(i)
              go('spaces')
            }}
          />
        )
    }
  }

  return (
    <section className="simulator" tabIndex={-1} ref={stage} aria-label="Interactive Notchus simulation">
      <div className="shell">
        <div className="bezel">
          <div className="desktop" style={{ '--brightness': 0.32 + light * 0.008 } as CSSProperties}>
            <div className={'wallpaper bg-' + currentSpace.bg + (night ? ' night' : '')} />
            <MenuBar space={space} />
            {mediaStage && (
              <FullScreenStage
                media={media}
                stage={mediaStage}
                setStage={setMediaStage}
                reduced={reduced}
              />
            )}
            <div className="instrument">
              <div
                className={active === 'idle' ? 'notch idle' : 'notch'}
                ref={notch}
                onPointerDown={() => {
                  if (peek) go('home')
                }}
              >
                <div className="surface" />
                <div className="lens" />
                {active === 'idle' ? (
                  <button
                    className="wings between"
                    onPointerEnter={(e) => {
                      if (e.pointerType === 'mouse') setPeek(true)
                    }}
                    onClick={() => go('home')}
                    aria-label="Expand notch"
                  >
                    <span>
                      <Cover media={media} />
                      <Bars active={media.playing} count={3} />
                    </span>
                    <span>
                      <i />2
                    </span>
                  </button>
                ) : (
                  <>
                    <div className="controls between" role="group" aria-label="Notch controls">
                      <div>
                        {active === 'home' ? (
                          <>
                            <button className="clock-link" onClick={() => go('clock')} title="Clock">
                              9:41 AM
                            </button>
                            <button
                              title="System (Battery · RAM · Storage)"
                              aria-label="System"
                              onClick={() => go('system')}
                            >
                              <BatteryFullIcon weight="fill" />
                            </button>
                          </>
                        ) : (
                          modes
                            .filter((m) =>
                              ['home', 'media', 'system', 'spaces', 'agents', 'tray'].includes(m.id),
                            )
                            .map(({ id, name, icon: Icon }) => (
                              <button
                                title={name}
                                aria-label={name}
                                aria-pressed={active === id}
                                key={id}
                                onClick={() => go(id)}
                              >
                                <Icon weight={active === id ? 'fill' : 'regular'} />
                              </button>
                            ))
                        )}
                      </div>
                      <div>
                        <button
                          title="Dictation (⌃⌥D)"
                          aria-label="Dictation"
                          aria-pressed={active === 'dictation'}
                          onClick={() => go('dictation')}
                        >
                          <MicrophoneIcon />
                        </button>
                        <button
                          title="Quick Lookup"
                          aria-label="Quick Lookup"
                          aria-pressed={active === 'search'}
                          onClick={() => go(active === 'search' ? 'home' : 'search')}
                        >
                          <MagnifyingGlassIcon />
                        </button>
                        <button title="Collapse" aria-label="Collapse" onClick={() => go('idle')}>
                          <CaretUpIcon weight="bold" />
                        </button>
                      </div>
                    </div>
                    <div className="panel" key={active}>
                      {panel()}
                    </div>
                  </>
                )}
              </div>
            </div>
            {jumpToast && !mediaStage && (
              <div className="jump-toast" role="status" aria-live="polite">
                <CursorClickIcon weight="fill" />
                {jumpToast}
              </div>
            )}
            {!mediaStage && (
              <>
                <div className={active === 'idle' ? 'annotation folded' : 'annotation'} aria-hidden>
                  <svg
                    viewBox="0 0 92 52"
                    fill="none"
                    stroke="currentColor"
                    strokeWidth="2"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                  >
                    <path d="M89 42Q43 54 5 10M6 28Q4 17 4 8L24 11" />
                  </svg>
                  {active === 'idle' ? 'Hover here' : active === 'media' ? 'Click cover or lyrics' : 'Try it out'}
                </div>
                <div className="modes" role="group" aria-label="Demo views">
                  {modes
                    .filter(({ id }) => id !== 'tasks' && id !== 'clock')
                    .map(({ id, name, icon: Icon }) => (
                      <button key={id} onClick={() => go(id)} aria-pressed={active === id}>
                        <Icon weight={active === id ? 'fill' : 'regular'} />
                        {name}
                      </button>
                    ))}
                </div>
              </>
            )}
          </div>
        </div>
      </div>
    </section>
  )
}
