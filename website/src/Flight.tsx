import { useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import { ArrowDownIcon, AppleLogoIcon, ArrowDownRightIcon } from '@phosphor-icons/react'
import { gsap } from 'gsap'
import { ScrollTrigger } from 'gsap/ScrollTrigger'
import './flight.css'

gsap.registerPlugin(ScrollTrigger)

const scenes = [
  ['Daylight', 'sky'],
  ['Sunset', 'dusk'],
  ['Aurora', 'aurora'],
] as const

function useSequence() {
  const flight = useRef<HTMLElement>(null)
  useLayoutEffect(() => {
    const section = flight.current!
    const stage = section.querySelector<HTMLElement>('.stage')!
    const screen = stage.querySelector<HTMLElement>('.simulator')!
    const hero = stage.querySelector<HTMLElement>('.intro')!
    const handle = stage.querySelector<HTMLElement>('.handle')!
    const media = gsap.matchMedia()
    media.add(
      { always: 'all', reduce: '(prefers-reduced-motion: reduce)' },
      (ctx) => {
        const reduce = ctx.conditions?.reduce
        const progress = { value: 0 }
        let disposed = false
        let cleanup: (() => void) | undefined
        let sequence: gsap.core.Timeline | undefined
        const fallback = () => {
          if (disposed) return
          cleanup?.()
          cleanup = undefined
          sequence?.scrollTrigger?.kill()
          sequence?.revert()
          stage.classList.remove('rendered')
          stage.classList.add('flat', 'ready')
          hero.inert = false
          screen.inert = false
        }
        const context =
          !reduce &&
          stage.querySelector('canvas')!.getContext('webgl2', {
            alpha: true,
            antialias: true,
            powerPreference: 'low-power',
          })
        if (context) {
          gsap
            .timeline({ defaults: { ease: 'power3.out' } })
            .from('header', { opacity: 0, y: -14, duration: 0.8 })
            .from('.hero h1 i', { yPercent: 115, stagger: 0.036, duration: 1.1 }, 0.05)
            .from(
              '.hero sup, .hero p, .actions, .hero small, .base-controls',
              { opacity: 0, y: 16, duration: 0.85, stagger: 0.075 },
              0.4,
            )
          import('./Hardware')
            .then(({ mountHardware }) => (disposed ? undefined : mountHardware(stage, progress, context)))
            .then((stop) => {
              if (disposed) stop?.()
              else cleanup = stop
            })
            .catch(fallback)
        } else {
          fallback()
          return () => stage.classList.remove('flat', 'ready', 'docked')
        }

        const update = () => {
          const p = progress.value
          screen.inert = p < 0.9
          if (p > 0.96 && document.activeElement?.id === 'playground') screen.focus({ preventScroll: true })
          hero.inert = p > 0.42
          handle.inert = p > 0.15
          stage.classList.toggle('ready', p > 0.91)
        }
        sequence = gsap.timeline({
          scrollTrigger: {
            trigger: section,
            start: 'top top',
            end: () => '+=' + (section.offsetHeight - stage.offsetHeight),
            scrub: 0.32,
            invalidateOnRefresh: true,
            onUpdate: (self) => stage.classList.toggle('docked', self.progress >= 0.999),
          },
          defaults: { ease: 'none' },
          onUpdate: update,
        })
        sequence
          .to(progress, { value: 1, duration: 1 }, 0)
          .to(hero, { autoAlpha: 0, duration: 0.34, yPercent: -7 }, 0)
          .to('.atmosphere', { opacity: 0, scale: 1.24, duration: 0.59 }, 0.31)
          .to('.poster', { opacity: 0, duration: 0.34 }, 0.06)
          .fromTo('.play-heading', { opacity: 0, y: 18 }, { opacity: 1, y: 0, duration: 0.16 }, 0.78)
          .fromTo('.modes, .annotation', { autoAlpha: 0 }, { autoAlpha: 1, duration: 0.12 }, 0.85)
          .fromTo('.dissolve', { opacity: 0 }, { opacity: 1, duration: 0.18 }, 0.76)
        update()
        stage.querySelector('canvas')!.addEventListener('webglcontextlost', fallback)
        return () => {
          disposed = true
          cleanup?.()
          stage.classList.remove('flat', 'ready', 'docked')
          stage.querySelector('canvas')?.removeEventListener('webglcontextlost', fallback)
        }
      },
      section,
    )
    media.add('(prefers-reduced-motion: no-preference)', () => {
      gsap.utils.toArray<HTMLElement>('.chapters article, .install-inner').forEach((article) => {
        gsap.from(article.children, {
          scrollTrigger: { trigger: article, start: 'top 92%', once: true },
          duration: 0.8,
          y: 29,
          opacity: 0,
          stagger: 0.07,
          ease: 'power3.out',
        })
      })
      const scrub = (chapter: number, target: string, from: gsap.TweenVars, to: gsap.TweenVars) => {
        gsap.fromTo('.exhibit ' + target, from, {
          ...to,
          ease: 'none',
          scrollTrigger: {
            trigger: '.chapters article:nth-of-type(' + chapter + ')',
            start: 'top bottom',
            end: 'bottom top',
            scrub: 0.46,
          },
        })
      }
      scrub(2, '.sleeve', { rotation: -19, yPercent: 9 }, { rotation: 1, yPercent: -8 })
      scrub(3, '.gauges > div:first-child', { yPercent: -19 }, { yPercent: 19 })
      scrub(3, '.gauges > div:last-child', { yPercent: 19 }, { yPercent: -19 })
      scrub(5, '.readout p', { yPercent: 32 }, { yPercent: -32 })
      scrub(6, '.stack', { rotation: 9, scale: 0.85 }, { rotation: -8, scale: 1.1 })
      scrub(7, '.orb', { yPercent: 20 }, { yPercent: -17 })
    })
    return () => media.revert()
  }, [])
  return flight
}

export function Flight({
  children,
  version,
  download,
}: {
  children: [ReactNode, ReactNode]
  version: string
  download: string
}) {
  const ref = useSequence()
  const [scene, setScene] = useState(0)
  return (
    <section className="flight" ref={ref} aria-label="Notchus">
      <div className="stage" data-scene={scene}>
        <div className="atmosphere" aria-hidden>
          {scenes.map(([name, file], i) => (
            <img
              src={'./' + file + '.webp'}
              key={name}
              alt=""
              fetchPriority={i ? 'low' : 'high'}
              className={i === scene ? 'lit' : ''}
            />
          ))}
        </div>
        <div className="intro">
          {children[0]}
          <div className="hero">
            <h1 aria-label={'Notchus v' + version}>
              <span aria-hidden>
                {Array.from('Notchus', (letter, i) => (
                  <i key={i}>{letter}</i>
                ))}
              </span>
              <sup>v{version}</sup>
            </h1>
            <p>
              A native command center
              <br />
              for your MacBook notch.
            </p>
            <div className="actions">
              <a className="cta" href={download}>
                <AppleLogoIcon size={22} weight="fill" />
                Download for Mac
              </a>
              <a className="demo-link" href="#playground">
                Try it live <ArrowDownRightIcon size={18} weight="bold" />
              </a>
            </div>
            <small>
              macOS 15+ <b>·</b> Apple Silicon
            </small>
          </div>
          <div className="base-controls">
            <a className="explore" href="#playground">
              <ArrowDownIcon size={17} />
              Scroll to explore
            </a>
            <div className="lighting" role="group" aria-label="Scene lighting">
              <span aria-live="polite">{scenes[scene][0]}</span>
              {scenes.map(([name, file], i) => (
                <button
                  key={name}
                  aria-pressed={i === scene}
                  title={name}
                  aria-label={name}
                  onClick={() => setScene(i)}
                >
                  <img alt="" src={'./' + file + '.webp'} />
                </button>
              ))}
            </div>
          </div>
        </div>
        <div className="play-heading">
          <h2>Playground</h2>
          <p>Choose a view and try the controls.</p>
        </div>
        <div className="poster" aria-hidden />
        <canvas aria-hidden />
        {children[1]}
        <div className="handle" aria-hidden />
        <div className="dissolve" />
      </div>
      <div id="playground" tabIndex={-1} aria-label="Interactive demo" />
    </section>
  )
}
