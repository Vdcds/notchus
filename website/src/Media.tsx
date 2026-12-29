import { useEffect, useRef, useState, type CSSProperties } from 'react'
import {
  ArrowsOutSimpleIcon,
  FastForwardIcon,
  MusicNotesIcon,
  PauseIcon,
  PlayIcon,
  QuotesIcon,
  RewindIcon,
  SpeakerHighIcon,
  SpeakerSlashIcon,
  SpotifyLogoIcon,
  XIcon,
  YoutubeLogoIcon,
} from '@phosphor-icons/react'

export type MediaStage = null | 'artwork' | 'lyrics'

const tracks = [
  {
    name: 'Afterglow',
    artist: 'Eli Bennett',
    duration: 243,
    source: 'Spotify',
    icon: SpotifyLogoIcon,
    art: './velocity.webp',
    color: '#ff663b',
    lyrics: [
      { at: 0, text: 'City glass holds the last amber line' },
      { at: 28, text: 'Soft static humming through the midnight drive' },
      { at: 62, text: 'Every window turns to copper in the rain' },
      { at: 78, text: 'Hold the frequency until the morning clears' },
      { at: 96, text: 'We keep the headlights low and trace the coast' },
      { at: 124, text: 'Neon spilling quiet over silver roofs' },
      { at: 158, text: 'Stay a second longer in the afterglow' },
      { at: 194, text: 'Before the skyline fades back into blue' },
    ],
  },
  {
    name: 'Blue Hour',
    artist: 'Mountain Radio',
    duration: 215,
    source: 'Apple Music',
    icon: MusicNotesIcon,
    art: './dusk.webp',
    color: '#ada2ff',
    lyrics: [
      { at: 0, text: 'Cold air settling across the valley floor' },
      { at: 32, text: 'Pine needles catching the violet haze' },
      { at: 68, text: 'One warm lamp on the distant ridge' },
      { at: 102, text: 'Slow tape loops drifting through the dusk' },
      { at: 140, text: 'Everything slows down in the blue hour' },
      { at: 178, text: 'Quiet stars arriving one by one' },
    ],
  },
  {
    name: 'Between Peaks',
    artist: 'Field Notes',
    duration: 398,
    source: 'YouTube',
    icon: YoutubeLogoIcon,
    art: './aurora.webp',
    color: '#66e2b3',
    lyrics: [
      { at: 0, text: 'Green ribbons folding over frozen stone' },
      { at: 45, text: 'Wind carrying echoes from the upper pass' },
      { at: 90, text: 'Signals bouncing clean between the peaks' },
      { at: 150, text: 'Footsteps steady on the winter trail' },
      { at: 220, text: 'Light moving faster than the clouds can turn' },
      { at: 300, text: 'Still water mirroring the northern sky' },
    ],
  },
]

export function clock(seconds: number) {
  return Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0')
}

export function useMedia(running: boolean) {
  const [index, setIndex] = useState(0)
  const [playing, setPlaying] = useState(true)
  const [time, seek] = useState(83)
  const [volume, setVolume] = useState(66)
  const [muted, setMuted] = useState(false)
  const track = tracks[index]
  function skip(delta: number) {
    setIndex((i) => (i + delta + tracks.length) % tracks.length)
    seek(0)
  }

  useEffect(() => {
    if (!playing || !running) return
    const timer = window.setInterval(() => seek((t) => t + 1), 1000)
    return () => clearInterval(timer)
  }, [playing, running])
  useEffect(() => {
    if (time >= track.duration) skip(1)
  }, [time, track.duration])

  return {
    track,
    index,
    playing,
    toggle: () => setPlaying(!playing),
    skip,
    time,
    seek,
    volume: muted ? 0 : volume,
    adjust: (v: number) => {
      setVolume(v)
      setMuted(false)
    },
    mute: () => {
      if (!volume) setVolume(66)
      setMuted(volume > 0 && !muted)
    },
  }
}
export type Media = ReturnType<typeof useMedia>

export function Bars({ count = 5, active = true }: { count?: number; active?: boolean }) {
  return (
    <span aria-hidden className={'bars' + (active ? '' : ' paused')}>
      {Array.from({ length: count }, (_, i) => (
        <i
          key={i}
          style={{
            animationDelay: -i * 0.37 + 's',
            animationDuration: 0.36 + (i % 4) * 0.11 + 's',
            height: [48, 82, 100, 65, 43, 95, 72, 53, 35][i] + '%',
          }}
        />
      ))}
    </span>
  )
}
export function Slider({
  label,
  value,
  max = 100,
  set,
}: {
  label: string
  value: number
  max?: number
  set: (value: number) => void
}) {
  return (
    <input
      type="range"
      min={0}
      max={max}
      value={value}
      aria-label={label}
      style={{ '--fill': (100 * value) / max + '%' } as CSSProperties}
      onChange={(e) => set(e.target.valueAsNumber)}
    />
  )
}
export function Cover({ media }: { media: Media }) {
  return (
    <img
      className={'cover track-' + media.index + (media.playing ? '' : ' quiet')}
      alt=""
      src={media.track.art}
    />
  )
}

export function Transport({ media }: { media: Media }) {
  return (
    <div className="transport">
      <button onClick={() => media.skip(-1)} aria-label="Previous track">
        <RewindIcon weight="fill" />
      </button>
      <button onClick={media.toggle} aria-label={media.playing ? 'Pause' : 'Play'}>
        {media.playing ? <PauseIcon weight="fill" /> : <PlayIcon weight="fill" />}
      </button>
      <button onClick={() => media.skip(1)} aria-label="Next track">
        <FastForwardIcon weight="fill" />
      </button>
    </div>
  )
}
export function Volume({ media }: { media: Media }) {
  return (
    <div className="volume">
      <button onClick={media.mute} aria-label={media.volume ? 'Mute' : 'Unmute'}>
        {media.volume ? <SpeakerHighIcon weight="fill" /> : <SpeakerSlashIcon weight="fill" />}
      </button>
      <Slider label="Volume" value={media.volume} set={media.adjust} />
    </div>
  )
}
export function Deck({
  media,
  openStage,
}: {
  media: Media
  openStage?: (stage: Exclude<MediaStage, null>) => void
}) {
  const { track, time, playing, seek } = media
  return (
    <div className="deck" style={{ '--accent': track.color } as CSSProperties}>
      <button
        className="cover-trigger"
        title="Open full-screen depth artwork"
        aria-label="Open full-screen depth artwork"
        onClick={() => openStage?.('artwork')}
      >
        <Cover media={media} />
        <span className="cover-hint" aria-hidden>
          <ArrowsOutSimpleIcon weight="bold" /> Depth
        </span>
      </button>
      <div className="record">
        <div className="between">
          <div>
            <strong>{track.name}</strong>
            <span>
              {track.artist}{' '}
              <span className="source" title={track.source}>
                <track.icon aria-label={track.source} weight="fill" />
              </span>
            </span>
          </div>
          <div className="deck-actions">
            <button
              className="lyrics-btn"
              title="Open synced lyrics (L)"
              aria-label="Open synced lyrics"
              onClick={() => openStage?.('lyrics')}
            >
              <QuotesIcon weight="fill" />
            </button>
            <Bars active={playing} />
          </div>
        </div>
        <div className="progress">
          <Slider label="Track position" max={track.duration} value={time} set={seek} />
          <div className="between">
            <span>{clock(time)}</span>
            <span>−{clock(track.duration - time)}</span>
          </div>
        </div>
        <div className="between">
          <Transport media={media} />
          <Volume media={media} />
        </div>
      </div>
    </div>
  )
}

export function FullScreenStage({
  media,
  stage,
  setStage,
  reduced,
}: {
  media: Media
  stage: Exclude<MediaStage, null>
  setStage: (next: MediaStage) => void
  reduced: boolean
}) {
  const [tilt, setTilt] = useState({ x: 0, y: 0 })
  const activeLineRef = useRef<HTMLButtonElement>(null)
  const { track, time, seek } = media
  const activeIndex = track.lyrics.reduce((best, line, i) => (time >= line.at ? i : best), 0)

  useEffect(() => {
    if (stage === 'lyrics') {
      activeLineRef.current?.scrollIntoView({ block: 'center', behavior: reduced ? 'auto' : 'smooth' })
    }
  }, [activeIndex, stage, reduced])

  function onPointerMove(e: React.PointerEvent<HTMLDivElement>) {
    if (reduced || stage !== 'artwork') return
    const rect = e.currentTarget.getBoundingClientRect()
    const nx = ((e.clientX - rect.left) / rect.width - 0.5) * 2
    const ny = ((e.clientY - rect.top) / rect.height - 0.5) * 2
    setTilt({ x: nx, y: ny })
  }

  return (
    <div
      className={'fs-stage ' + stage}
      style={
        {
          '--accent': track.color,
          '--px': `${(tilt.x * 12).toFixed(1)}px`,
          '--py': `${(tilt.y * 8).toFixed(1)}px`,
        } as CSSProperties
      }
      onPointerMove={onPointerMove}
      onPointerLeave={() => setTilt({ x: 0, y: 0 })}
      onClick={(e) => {
        if (stage === 'artwork' && e.target === e.currentTarget) setStage(null)
      }}
      role="dialog"
      aria-label={stage === 'artwork' ? 'Full-screen depth artwork' : 'Synced lyrics'}
    >
      <img className="fs-bg" src={track.art} alt="" aria-hidden />
      <div className="fs-scrim" aria-hidden />

      {stage === 'artwork' ? (
        <>
          <div className="fs-clock" aria-hidden>
            <span>Monday, December 29</span>
            <strong>9:41</strong>
          </div>
          <img className="fs-subject" src={track.art} alt="" aria-hidden />
          <div className="fs-pill" onClick={(e) => e.stopPropagation()}>
            <Cover media={media} />
            <div>
              <strong>{track.name}</strong>
              <small>{track.artist}</small>
            </div>
            <Transport media={media} />
            <button className="fs-toggle" onClick={() => setStage('lyrics')} title="Synced lyrics (L)">
              <QuotesIcon weight="fill" /> Lyrics
            </button>
            <button className="fs-close" onClick={() => setStage(null)} aria-label="Close full screen">
              <XIcon weight="bold" />
            </button>
          </div>
        </>
      ) : (
        <div className="fs-lyrics-layout" onClick={(e) => e.stopPropagation()}>
          <div className="fs-lyrics-left">
            <img className="fs-lyrics-cover" src={track.art} alt="" />
            <strong>{track.name}</strong>
            <small>{track.artist} · LRCLIB Synced</small>
            <div className="progress">
              <Slider label="Track position" max={track.duration} value={time} set={seek} />
              <div className="between">
                <span>{clock(time)}</span>
                <span>−{clock(track.duration - time)}</span>
              </div>
            </div>
            <div className="between fs-lyrics-controls">
              <Transport media={media} />
              <div>
                <button className="fs-toggle" onClick={() => setStage('artwork')}>
                  <ArrowsOutSimpleIcon /> Depth
                </button>
                <button className="fs-close" onClick={() => setStage(null)} aria-label="Close lyrics">
                  <XIcon weight="bold" />
                </button>
              </div>
            </div>
          </div>
          <div className="fs-lyrics-right" aria-label="Synced lyrics — click any line to seek">
            {track.lyrics.map((line, i) => {
              const isCurrent = i === activeIndex
              const isPast = i < activeIndex
              return (
                <button
                  key={line.at}
                  ref={isCurrent ? activeLineRef : undefined}
                  className={isCurrent ? 'current' : isPast ? 'past' : ''}
                  onClick={() => seek(line.at)}
                >
                  {line.text}
                </button>
              )
            })}
          </div>
        </div>
      )}
    </div>
  )
}
