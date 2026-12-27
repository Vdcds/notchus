import { ArrowDownIcon, ArrowLeftIcon, ArrowRightIcon } from '@phosphor-icons/react'
import '@fontsource/instrument-serif/latin-400-italic.css'
import './story.css'

const stops = [
  { id: 'overview', label: 'The cutout', time: 0 },
  { id: 'lens', label: 'The constraint', time: 1.06 },
  { id: 'wings', label: 'The idea', time: 2.42 },
  { id: 'notchus', label: 'Notchus', time: 3.52 },
]
export const reveal = stops[3].time

export function StoryMarkers() {
  return stops
    .slice(1)
    .map(({ id, time }) => (
      <div key={id} id={id} className="cue" style={{ top: 'calc(var(--frame) * ' + time + ')' }} />
    ))
}

export function Counter({ index }: { index: number }) {
  return (
    <div className="counter">
      <span>0{index + 1}</span>
      <div className="ticks">
        {stops.map(({ id, label }, i) => (
          <a key={id} href={'#' + id} aria-label={label} aria-current={i === index ? 'step' : undefined} />
        ))}
      </div>
      <span>04</span>
      <b>{stops[index].label}</b>
    </div>
  )
}

export function Story({ index }: { index: number }) {
  const next = '#' + stops[index + 1].id
  return (
    <div className="story">
      <div className="beat cutout">
        <h2>
          What a waste of <em>space.</em>
        </h2>
        <p>
          You see your MacBook notch every day. <br />
          When was the last time you used it?
        </p>
        <a className="inspect" href="#lens" aria-label="Look inside the camera">
          <span />
        </a>
        <div className="dimensions" aria-hidden>
          <span />
          <strong>179 × 32 PT</strong>
          <span />
        </div>
      </div>
      <div className="beat glass-shot">
        <h2>
          The camera
          <br /> has a <em>job.</em>
        </h2>
        <p>On a call, you look straight at it. The minute you hang up, it’s just a black cutout again.</p>
        <p>The lens had to stay clear. That left us two strips of screen, one on either side.</p>
      </div>
      <div className="beat wing-shot">
        <h2>
          Give it <em>wings.</em>
        </h2>
        <p>
          We extended the notch by a few pixels. Now you can glance up to see what’s playing or check an
          agent’s limits without switching apps.
        </p>
      </div>
      <div className="transport">
        <Counter index={index} />
        <a className="continue" href={next}>
          <ArrowDownIcon size={17} />
          {index === 0 ? 'Scroll to explore' : index === 1 ? 'See the idea' : 'Meet Notchus'}
        </a>
        <div className="arrows">
          <a
            aria-label="Previous chapter"
            href={'#' + stops[Math.max(0, index - 1)].id}
            aria-disabled={!index}
            tabIndex={index ? 0 : -1}
          >
            <ArrowLeftIcon size={20} />
          </a>
          <a aria-label="Next chapter" href={next}>
            <ArrowRightIcon size={20} />
          </a>
        </div>
      </div>
    </div>
  )
}
