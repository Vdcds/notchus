import { useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import { ArrowDownIcon, AppleLogoIcon, ArrowDownRightIcon, SparkleIcon } from '@phosphor-icons/react'
import { gsap } from 'gsap'
import { ScrollTrigger } from 'gsap/ScrollTrigger'
import type { Mode } from './modes'
import type { MediaStage } from './Media'
import './flight.css'
import { Counter, Story, StoryMarkers, reveal } from './Story'

gsap.registerPlugin(ScrollTrigger)

const scenes = [
  ['Daylight', 'sky'],
  ['Sunset', 'dusk'],
  ['Aurora', 'aurora'],
] as const

function useSequence(setChapter: (index: number) => void) {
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
        const progress = { value: 0, story: 0 }
        const story = stage.querySelector<HTMLElement>('.story')!
        let chapter = 0
        setChapter(chapter)
        let disposed = false
        let cleanup: (() => void) | undefined
        let sequence: gsap.core.Timeline | undefined
        const fallback = () => {
          if (disposed) return
          cleanup?.()
          cleanup = undefined
          sequence?.scrollTrigger?.kill()
          sequence?.revert()
          stage.classList.remove('rendered', 'telling')
          stage.classList.add('flat', 'ready')
          ScrollTrigger.refresh()
          hero.inert = false
          screen.inert = false
          story.inert = false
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
            .from(
              '.cutout h2, .cutout p, .transport',
              { opacity: 0, y: 19, stagger: 0.1, duration: 1.05 },
              0.06,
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
          const t = progress.story
          const next = t < 0.54 ? 0 : t < 1.62 ? 1 : 2
          if (next !== chapter) {
            chapter = next
            setChapter(chapter)
          }
          stage.classList.toggle('telling', t < 2.94)
          story.inert = t >= 2.9
          hero.inert = t < 3.1 || p > 0.42
          handle.inert = p > 0.15
          stage.classList.toggle('ready', p > 0.91)
        }
        sequence = gsap.timeline({
          scrollTrigger: {
            trigger: section,
            start: 'top top',
            end: () => '+=' + section.querySelector<HTMLElement>('#playground')!.offsetTop,
            scrub: 0.32,
            invalidateOnRefresh: true,
            onUpdate: (self) => stage.classList.toggle('docked', self.progress >= 0.999),
          },
          defaults: { ease: 'none' },
          onUpdate: update,
        })
        sequence
          .to(progress, { story: reveal, duration: reveal }, 0)
          .to('.inspect', { autoAlpha: 0, duration: 0.09 }, 0)
          .to('.cutout', { autoAlpha: 0, yPercent: -7, duration: 0.4 }, 0.04)
          .fromTo(
            '.glass-shot',
            { autoAlpha: 0, yPercent: 7 },
            { autoAlpha: 1, yPercent: 0, duration: 0.37 },
            0.46,
          )
          .to('.glass-shot', { autoAlpha: 0, yPercent: -6, duration: 0.32 }, 1.3)
          .fromTo(
            '.wing-shot',
            { autoAlpha: 0, yPercent: 7 },
            { autoAlpha: 1, yPercent: 0, duration: 0.36 },
            1.62,
          )
          .to('.wing-shot', { autoAlpha: 0, yPercent: -5, duration: 0.26 }, 2.64)
          .to('.transport', { autoAlpha: 0, duration: 0.17 }, 2.71)
          .fromTo('.shutter', { opacity: 0 }, { opacity: 1, duration: 0.145 }, 2.79)
          .to('.shutter', { opacity: 0, duration: 0.19 }, 2.95)
          .fromTo('.atmosphere', { opacity: 0 }, { opacity: 1, duration: 0.36 }, 2.9)
          .fromTo(hero, { autoAlpha: 0 }, { autoAlpha: 1, duration: 0.22 }, 3.05)
          .from('.hero h1 i', { yPercent: 110, stagger: 0.019, duration: 0.28, ease: 'power3.out' }, 3.06)
          .from(
            '.hero sup, .hero p, .actions, .hero small, .hero-highlights, .base-controls',
            { opacity: 0, y: 18, duration: 0.26, stagger: 0.03 },
            3.1,
          )
          .to(progress, { value: 1, duration: 1 }, reveal + 0.18)
          .to('header', { autoAlpha: 0, duration: 0.2 }, reveal + 0.18)
          .to(hero, { autoAlpha: 0, duration: 0.34, yPercent: -7 }, reveal + 0.18)
          .to('.atmosphere', { opacity: 0, scale: 1.24, duration: 0.59 }, reveal + 0.49)
          .to('.poster', { opacity: 0, duration: 0.34 }, reveal + 0.24)
          .fromTo(
            '.play-heading',
            { opacity: 0, y: 18 },
            { opacity: 1, y: 0, duration: 0.16 },
            reveal + 0.96,
          )
          .fromTo('.modes, .annotation', { autoAlpha: 0 }, { autoAlpha: 1, duration: 0.12 }, reveal + 1.03)
          .fromTo('.dissolve', { opacity: 0 }, { opacity: 1, duration: 0.18 }, reveal + 0.94)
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
      scrub(2, '.depth-stage', { rotation: -7, yPercent: 7 }, { rotation: 3, yPercent: -7 })
      scrub(3, '.sys-exhibit', { yPercent: 9, scale: 0.94 }, { yPercent: -8, scale: 1.04 })
      scrub(4, '.monitors-stack', { rotation: 6, scale: 0.9 }, { rotation: -5, scale: 1.06 })
      scrub(5, '.gauges > div:first-child', { yPercent: -19 }, { yPercent: 19 })
      scrub(5, '.gauges > div:last-child', { yPercent: 19 }, { yPercent: -19 })
      scrub(7, '.readout p', { yPercent: 32 }, { yPercent: -32 })
      scrub(8, '.orb', { yPercent: 20 }, { yPercent: -17 })
    })
    return () => media.revert()
  }, [])
  return flight
}

export function Flight({
  children,
  version,
  download,
  onPickFeature,
}: {
  children: [ReactNode, ReactNode]
  version: string
  download: string
  onPickFeature: (mode: Mode, stage?: MediaStage) => void
}) {
  const [chapter, setChapter] = useState(0)
  const ref = useSequence(setChapter)
  const [scene, setScene] = useState(0)
  return (
    <section
      className="flight"
      ref={ref}
      style={{ height: 'calc(var(--frame) * ' + (reveal + 1.18) + ' + var(--play))' }}
      aria-label="Notchus"
    >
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
        {children[0]}
        <Story index={chapter} />
        <div className="intro">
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
              Hover over the notch to open
              <br />
              your Mac’s command center.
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
            <div className="hero-highlights" aria-label="New in v1.12">
              <span>
                <SparkleIcon weight="fill" /> New in v{version}
              </span>
              <a href="#playground" onClick={() => onPickFeature('media', 'artwork')}>
                Depth Artwork &amp; Lyrics
              </a>
              <a href="#playground" onClick={() => onPickFeature('system', null)}>
                RAM Grid &amp; Storage Cleanup
              </a>
              <a href="#playground" onClick={() => onPickFeature('spaces', null)}>
                Multi-Display Spaces
              </a>
            </div>
          </div>
          <div className="base-controls">
            <Counter index={3} />
            <a className="explore" href="#playground">
              <ArrowDownIcon size={17} />
              Open playground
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
        <div className="shutter" aria-hidden />
      </div>
      <StoryMarkers />
      <div id="playground" tabIndex={-1} aria-label="Interactive demo" />
    </section>
  )
}
