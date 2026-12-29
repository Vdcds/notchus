import { useEffect, useRef, useState } from 'react'
import {
  ArrowUpRightIcon,
  FigmaLogoIcon,
  FolderIcon,
  MoonStarsIcon,
  SunIcon,
  TerminalIcon,
} from '@phosphor-icons/react'
import { Bars } from './Media'
import { Ring } from './Panels'
import type { Navigate } from './modes'
import './features.css'

const chapters = [
  {
    mode: 'idle',
    name: 'The living notch',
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
        current Space, active threads, tasks and focus timer share a single view.
      </>
    ),
    note: (
      <>
        Hover or press <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>N</kbd> to open Home. Your app keeps focus.
      </>
    ),
  },
  {
    mode: 'media',
    name: 'Media deck',
    title: (
      <>
        One place to
        <br />
        press play.
      </>
    ),
    body: (
      <>
        See live track details from Spotify, Apple Music, or YouTube. Click the artwork for a full-screen
        depth wallpaper with a lock-screen clock, or open synced lyrics that follow playback and seek on
        click.
      </>
    ),
    note: <>On-device Vision separates foreground subjects for subtle cursor parallax, with LRCLIB lyrics built in.</>,
  },
  {
    mode: 'agents',
    name: 'T3 Code',
    title: (
      <>
        Know when to
        <br />
        step in.
      </>
    ),
    body: (
      <>
        Get a heads-up when any tracked AI quota drops below 20% remaining. Check when it resets, follow
        active threads and see when a run finishes or needs approval.
      </>
    ),
    note: <>Notchus reads T3 Code’s existing local caches and state in read-only mode.</>,
  },
  {
    mode: 'dictation',
    name: 'On-device dictation',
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
  },
  {
    mode: 'prompter',
    name: 'Teleprompter',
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
  },
  {
    mode: 'spaces',
    name: 'Spaces',
    title: (
      <>
        What was on
        <br />
        Space 3?
      </>
    ),
    body: (
      <>
        Color-coded monitor groups label every connected display and its desk position, with live Space
        badges across each screen. Click any Space or app to switch and warp your cursor straight there.
      </>
    ),
    note: <>Rearrange desktops in Mission Control or move external monitors and the layout updates automatically.</>,
  },
  {
    mode: 'tray',
    name: 'Displays & tray',
    title: (
      <>
        Give the menu
        <br />
        bar some room.
      </>
    ),
    body: (
      <>
        Set hardware brightness, switch on Night Shift, reach TUCK and menu bar apps, or open System to
        check battery trends, an app-colored RAM grid, and storage cleanup for Downloads and screenshots.
      </>
    ),
    note: <>Battery flags unusual drain and 14-day uptime; Quick Lookup searches apps, Spaces, and T3 threads.</>,
  },
] as const

function Illustration({ mode }: { mode: (typeof chapters)[number]['mode'] }) {
  switch (mode) {
    case 'idle':
      return (
        <>
          <div className="draft">
            <div className="measure">
              <span>179 pt</span>
            </div>
            <div className="housing">
              <span className="lens" />
            </div>
            <span className="height-label">32 pt</span>
          </div>
        </>
      )
    case 'media':
      return (
        <div className="sleeve">
          <div className="vinyl">
            <span />
          </div>
          <img loading="lazy" alt="" src="./velocity.webp" />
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
    case 'spaces':
      return (
        <div className="stack">
          {[FolderIcon, TerminalIcon, FigmaLogoIcon].map((Icon, i) => (
            <div key={i} className={'mini bg-' + i}>
              <span>
                <Icon weight="fill" />
                Space {i + 1}
              </span>
            </div>
          ))}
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

export function Features({ open }: { open: Navigate }) {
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
          {chapters.map(({ mode }, i) => (
            <div key={mode} className={'figure ' + (active === i ? 'in-view' : '')}>
              <Illustration mode={mode} />
            </div>
          ))}
        </div>
        {chapters.map(({ name, mode, title, body, note }, i) => (
          <article key={mode} data-index={i}>
            <div className="mobile-figure figure" aria-hidden>
              <Illustration mode={mode} />
            </div>
            <p className="small-label">
              <span />0{i + 1} &nbsp;/&nbsp; {name}
            </p>
            <h2>{title}</h2>
            <p>{body}</p>
            <p>{note}</p>
            <a href="#playground" onClick={() => open(mode)}>
              Try in playground <ArrowUpRightIcon />
            </a>
          </article>
        ))}
      </div>
    </section>
  )
}
