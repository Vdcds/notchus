import { useEffect, useState, type CSSProperties } from 'react'
import {
  FastForwardIcon,
  PauseIcon,
  PlayIcon,
  RewindIcon,
  SpeakerHighIcon,
  SpeakerSlashIcon,
  SpotifyLogoIcon,
  MusicNotesIcon,
  YoutubeLogoIcon,
} from '@phosphor-icons/react'

const tracks = [
  {
    name: 'Afterglow',
    artist: 'Eli Bennett',
    duration: 243,
    source: 'Spotify',
    icon: SpotifyLogoIcon,
    art: './velocity.webp',
    color: '#ff663b',
  },
  {
    name: 'Blue Hour',
    artist: 'Mountain Radio',
    duration: 215,
    source: 'Apple Music',
    icon: MusicNotesIcon,
    art: './dusk.webp',
    color: '#ada2ff',
  },
  {
    name: 'Between Peaks',
    artist: 'Field Notes',
    duration: 398,
    source: 'YouTube',
    icon: YoutubeLogoIcon,
    art: './dusk.webp',
    color: '#ffae5d',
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
export function Deck({ media }: { media: Media }) {
  const { track, time, playing, seek } = media
  return (
    <div className="deck" style={{ '--accent': track.color } as CSSProperties}>
      <Cover media={media} />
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
          <Bars active={playing} />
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
