import { useEffect, useRef, useState } from 'react'
import {
  ArrowUpRightIcon,
  CursorClickIcon,
  DesktopIcon,
  LaptopIcon,
  MoonStarsIcon,
  QuotesIcon,
  SunIcon,
} from '@phosphor-icons/react'
import { Bars, type MediaStage } from './Media'
import { Ring } from './Panels'
import type { Mode } from './modes'
import './features.css'

const exhibitRamCells = [
  ...Array(16).fill('#5CA9FF'),
  ...Array(13).fill('#9CE9CC'),
  ...Array(10).fill('#B99EFF'),
  ...Array(8).fill('#FF9F5A'),
  ...Array(5).fill('#4CDA8A'),
  ...Array(8).fill('#ffffff2b'),
]

const chapters = [
  {
    mode: 'home' as Mode,
    stage: null as MediaStage,
    id: 'living',
    name: 'The living notch',
    badge: null as string | null,
    title: (
      <>
        179 × 32 points.
        <br />
        Put to work.
      </>
    ),
    body: (
      <>
        Notchus wraps around the camera, leaving the lens clear. Two slim wings open into Home, where your
        current Space, active threads, tasks, focus timer, and MiniCDS companion share one calm view.
      </>
    ),
    note: (
      <>
        Hover or press <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>N</kbd> to open Home. Your app keeps focus.
      </>
    ),
    cta: 'Try Home in playground',
    secondary: null as null | { label: string; mode: Mode; stage: MediaStage },
  },
  {
    mode: 'media' as Mode,
    stage: 'artwork' as MediaStage,
    id: 'media',
    name: 'Depth artwork & synced lyrics',
    badge: 'NEW',
    title: (
      <>
        Turn any track into
        <br />a living wall.
      </>
    ),
    body: (
      <>
        Click any Spotify, Apple Music, or YouTube thumbnail in Media to fill your display with edge-to-edge
        artwork, on-device Vision subject depth behind a lock-screen clock, and subtle cursor parallax.
      </>
    ),
    note: (
      <>
        Press <kbd>L</kbd> or tap the quote icon for large scrolling LRCLIB lyrics — click any line to seek
        straight to that moment.
      </>
    ),
    cta: 'Open depth wallpaper',
    secondary: { label: 'Try synced lyrics', mode: 'media' as Mode, stage: 'lyrics' as MediaStage },
  },
  {
    mode: 'system' as Mode,
    stage: null as MediaStage,
    id: 'system',
    name: 'System health & cleanup',
    badge: 'NEW',
    title: (
      <>
        RAM, battery &amp; disk.
        <br />
        One glance.
      </>
    ),
    body: (
      <>
        See live app memory in a GitHub-style color-coded square grid, inspect 1h/24h/7d battery trends with
        unusual drain alerts and 14-day uptime reminders, and reclaim gigabytes from Downloads and
        Screenshots with verified Move to Trash.
      </>
    ),
    note: <>Hover any square to highlight an app’s footprint — nothing is deleted until you review and confirm.</>,
    cta: 'Try System & RAM grid',
    secondary: null,
  },
  {
    mode: 'spaces' as Mode,
    stage: null as MediaStage,
    id: 'spaces',
    name: 'Multi-display Spaces',
    badge: 'NEW IN 1.12',
    title: (
      <>
        Every monitor.
        <br />
        One click away.
      </>
    ),
    body: (
      <>
        Connected displays group into color-coded sections labeled by their physical desk layout — TOP,
        BOTTOM, LEFT, or RIGHT — with live badges for every active Space.
      </>
    ),
    note: <>Click any Space or app icon to switch focus and warp your cursor straight onto that screen.</>,
    cta: 'Try multi-display Spaces',
    secondary: null,
  },
  {
    mode: 'agents' as Mode,
    stage: null as MediaStage,
    id: 'agents',
    name: 'T3 Code',
    badge: null,
    title: (
      <>
        Know when to
        <br />
        step in.
      </>
    ),
    body: (
      <>
        Get a heads-up when any tracked AI quota drops below 20% remaining. Check reset countdowns, follow
        active threads, and see when a run finishes or needs approval.
      </>
    ),
    note: <>Notchus reads T3 Code’s existing local caches and state in read-only mode.</>,
    cta: 'Try Agents in playground',
    secondary: null,
  },
  {
    mode: 'dictation' as Mode,
    stage: null as MediaStage,
    id: 'dictation',
    name: 'On-device dictation',
    badge: null,
    title: (
      <>
        Speak where
        <br />
        you type.
      </>
    ),
    body: (
      <>
        Press <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>D</kbd> or tap the mic. Nine bars follow your voice as the
        words appear in the notch. Finish speaking and the text lands at your cursor, with your clipboard
        intact.
      </>
    ),
    note: <>Speech recognition runs locally on Apple Silicon.</>,
    cta: 'Try Dictation',
    secondary: null,
  },
  {
    mode: 'prompter' as Mode,
    stage: null as MediaStage,
    id: 'prompter',
    name: 'Teleprompter',
    badge: null,
    title: (
      <>
        Keep your eyes
        <br />
        on the lens.
      </>
    ),
    body: (
      <>
        Your script scrolls at 60 fps just below the camera. A fine guide holds your place while the lines
        above and below fade away.
      </>
    ),
    note: <>Edit in place, adjust type and speed, or narrow the view to a single eye-line strip.</>,
    cta: 'Try Teleprompter',
    secondary: null,
  },
  {
    mode: 'tray' as Mode,
    stage: null as MediaStage,
    id: 'tray',
    name: 'Displays & tray',
    badge: null,
    title: (
      <>
        Give the menu
        <br />
        bar some room.
      </>
    ),
    body: (
      <>
        Set hardware brightness, switch on Night Shift, and reach TUCK alongside your running and installed
        menu bar apps.
      </>
    ),
    note: <>Quick Lookup searches apps, desktops, T3 threads, and commands in one pass.</>,
    cta: 'Try Displays & tray',
    secondary: null,
  },
]

function Illustration({ id }: { id: (typeof chapters)[number]['id'] }) {
  switch (id) {
    case 'living':
      return (
        <div className="draft">
          <div className="measure">
            <span>179 pt</span>
          </div>
          <div className="housing">
            <span className="lens" />
          </div>
          <span className="height-label">32 pt</span>
        </div>
      )
    case 'media':
      return (
        <div className="depth-stage">
          <div className="depth-frame">
            <img loading="lazy" alt="" src="./velocity.webp" />
            <div className="depth-clock">
              <small>MON DEC 29</small>
              <strong>9:41</strong>
            </div>
            <div className="depth-overlay" />
          </div>
          <div className="lyrics-card">
            <span className="lyrics-tag">
              <QuotesIcon weight="fill" /> SYNCED LYRICS
            </span>
            <p className="dim">Hold the frequency until the morning clears</p>
            <p className="active">Stay a second longer in the afterglow</p>
            <p className="dim">Before the skyline fades back into blue</p>
          </div>
        </div>
      )
    case 'system':
      return (
        <div className="sys-exhibit">
          <div className="sys-card ram-card">
            <div className="sys-card-head">
              <strong>RAM · 18.4 GB</strong>
              <span>App footprint</span>
            </div>
            <div className="exhibit-grid">
              {exhibitRamCells.map((color, i) => (
                <i key={i} style={{ background: color }} />
              ))}
            </div>
          </div>
          <div className="sys-bottom-row">
            <div className="sys-card">
              <div className="sys-card-head">
                <strong>Battery</strong>
                <span className="mint">78%</span>
              </div>
              <svg viewBox="0 0 120 42" className="exhibit-spark">
                <path
                  d="M4 12 L24 18 L44 25 L64 16 L84 11 L104 20 L116 24"
                  fill="none"
                  stroke="#9ce9cc"
                  strokeWidth="2.4"
                  strokeLinecap="round"
                />
                <circle cx="116" cy="24" r="3.4" fill="#9ce9cc" />
              </svg>
              <small className="amber">16d uptime · restart</small>
            </div>
            <div className="sys-card storage-card">
              <Ring value={69} color="#b99eff" />
              <div>
                <strong>312 GB free</strong>
                <small>69.6 GB Downloads</small>
              </div>
            </div>
          </div>
        </div>
      )
    case 'spaces':
      return (
        <div className="monitors-stack">
          <div className="mon-box ext">
            <div className="mon-head">
              <DesktopIcon weight="bold" />
              <span>EK240Y G0</span>
              <b>TOP</b>
            </div>
            <div className="mon-spaces">
              <div>
                <i>1</i> Chrome
              </div>
              <div className="live">
                <i>2</i> YouTube <em>LIVE</em>
              </div>
            </div>
          </div>
          <div className="jump-arrow">
            <CursorClickIcon weight="fill" />
            <span>Cursor jumps on click</span>
          </div>
          <div className="mon-box built">
            <div className="mon-head">
              <LaptopIcon weight="bold" />
              <span>BUILT-IN</span>
              <b>BOTTOM</b>
            </div>
            <div className="mon-spaces">
              <div>
                <i>1</i> Finder
              </div>
              <div className="live">
                <i>2</i> T3 Code <em>LIVE</em>
              </div>
              <div>
                <i>3</i> Figma
              </div>
            </div>
          </div>
        </div>
      )
    case 'agents':
      return (
        <div className="gauges">
          <div>
            <Ring value={64} color="#ffaf39" />
            5h
          </div>
          <div>
            <Ring value={38} color="#4cda8a" />
            Week
          </div>
        </div>
      )
    case 'dictation':
      return (
        <div className="speech">
          <Bars count={9} />
        </div>
      )
    case 'prompter':
      return (
        <div className="readout">
          <div className="housing">
            <span className="lens" />
          </div>
          <p>
            Take a deep breath.
            <br />
            Look right here.
            <br />
            And begin.
          </p>
        </div>
      )
    case 'tray':
      return (
        <div className="sunset">
          <div className="orb" />
          <div className="level">
            <MoonStarsIcon />
            <span />
            <SunIcon />
          </div>
        </div>
      )
  }
}

export function Features({ open }: { open: (mode: Mode, stage?: MediaStage) => void }) {
  const [active, setActive] = useState(0)
  const story = useRef<HTMLElement>(null)
  useEffect(() => {
    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (entry.isIntersecting) setActive(Number((entry.target as HTMLElement).dataset.index))
        }
      },
      { rootMargin: '-46% 0px -46% 0px' },
    )
    story.current?.querySelectorAll('article').forEach((article) => observer.observe(article))
    return () => observer.disconnect()
  }, [])

  return (
    <section id="features" ref={story} aria-label="Features">
      <div className="chapters">
        <div className="exhibit" aria-hidden>
          {chapters.map(({ id }, i) => (
            <div key={id} className={'figure ' + (active === i ? 'in-view' : '')}>
              <Illustration id={id} />
            </div>
          ))}
        </div>
        {chapters.map(({ id, name, badge, mode, stage, title, body, note, cta, secondary }, i) => (
          <article key={id} data-index={i}>
            <div className="mobile-figure figure" aria-hidden>
              <Illustration id={id} />
            </div>
            <p className="small-label">
              <span />0{i + 1} &nbsp;/&nbsp; {name}
              {badge && <em className="new-badge">{badge}</em>}
            </p>
            <h2>{title}</h2>
            <p>{body}</p>
            <p>{note}</p>
            <div className="chapter-links">
              <a href="#playground" onClick={() => open(mode, stage)}>
                {cta} <ArrowUpRightIcon />
              </a>
              {secondary && (
                <a
                  className="secondary-link"
                  href="#playground"
                  onClick={() => open(secondary.mode, secondary.stage)}
                >
                  {secondary.label} <ArrowUpRightIcon />
                </a>
              )}
            </div>
          </article>
        ))}
      </div>
    </section>
  )
}
