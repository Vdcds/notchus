import { createRoot } from 'react-dom/client'
import { useRef, useState } from 'react'
import { Analytics } from '@vercel/analytics/react'
import {
  AppleLogoIcon,
  ArrowUpIcon,
  ArrowUpRightIcon,
  CheckIcon,
  CopyIcon,
  GithubLogoIcon,
  HeartIcon,
  StarIcon,
  XIcon,
} from '@phosphor-icons/react'
import { Flight } from './Flight'
import { Simulator } from './Simulator'
import type { Mode } from './modes'
import type { MediaStage } from './Media'
import { Features } from './Features'
import './style.css'

const repository = 'https://github.com/Vdcds/notchus'
const version = '1.12'
const tag = 'v' + version + '.0'
const download = `${repository}/releases/download/${tag}/Notchus-${version}-macOS-arm64.zip`
const commands = `git clone --branch ${tag} ${repository}.git
cd notchus
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open build/Notchus.app`

function Wordmark({ light = false }: { light?: boolean }) {
  return (
    <a className="wordmark" href="#overview">
      <img width="38" height="31" src={light ? './logo.svg' : './mark.svg'} alt="" />
      Notchus
    </a>
  )
}

function Github() {
  return (
    <a className="github" href={repository} target="_blank" rel="noopener noreferrer">
      <GithubLogoIcon weight="fill" size={20} />
      GitHub
      <ArrowUpRightIcon size={14} weight="bold" />
    </a>
  )
}

function SupportButton({ open }: { open: () => void }) {
  return (
    <button className="support" aria-haspopup="dialog" aria-label="Support Notchus" onClick={open}>
      <HeartIcon size={19} weight="fill" />
      <span>Support Notchus</span>
    </button>
  )
}

function Install() {
  const [copy, setCopy] = useState('Copy')
  async function copyCommands() {
    try {
      await navigator.clipboard.writeText(commands)
      setCopy('Copied')
    } catch {
      const range = document.createRange()
      range.selectNodeContents(document.querySelector('#commands')!)
      window.getSelection()?.removeAllRanges()
      window.getSelection()?.addRange(range)
      setCopy('Press ⌘C')
    }
    window.setTimeout(() => setCopy('Copy'), 2400)
  }
  return (
    <section id="install">
      <div className="install-inner">
        <div>
          <p className="small-label">
            <span />
            macOS 15+ &nbsp; / &nbsp; Apple Silicon
          </p>
          <h2>Get Notchus.</h2>
          <p>
            Unzip the download and move Notchus to Applications. This build is ad-hoc signed and hasn’t been
            notarized by Apple. macOS may block it.
          </p>
          <div className="release-links">
            <a className="cta" href={download}>
              <AppleLogoIcon weight="fill" size={21} /> Download v{version}
            </a>
            <a href={repository + '/releases/tag/' + tag}>
              Release notes <ArrowUpRightIcon size={15} />
            </a>
          </div>
        </div>
        <div className="terminal">
          <div>
            <span>
              <i />
              <i />
              <i />
            </span>
            Build with Swift 6
            <button onClick={copyCommands} aria-live="polite">
              {copy === 'Copied' ? <CheckIcon /> : <CopyIcon />}
              {copy}
            </button>
          </div>
          <pre id="commands">
            <code>{commands}</code>
          </pre>
        </div>
      </div>
    </section>
  )
}

function App() {
  const [mode, setMode] = useState<Mode>('media')
  const [mediaStage, setMediaStage] = useState<MediaStage>(null)
  const dialog = useRef<HTMLDialogElement>(null)
  const [sponsorUrl, setSponsorUrl] = useState<string | null>(null)

  function openDemo(nextMode: Mode, nextStage: MediaStage = null) {
    setMode(nextMode)
    setMediaStage(nextStage)
  }

  async function openSupport() {
    dialog.current?.showModal()
    try {
      const response = await fetch('./api/sponsors', { signal: AbortSignal.timeout(5000) })
      const data = response.ok ? await response.json() : null
      setSponsorUrl(data?.url ?? null)
    } catch {
      // Static mirrors and offline visits still offer the repository link.
      setSponsorUrl(null)
    }
  }

  return (
    <>
      <main id="overview">
        <Flight version={version} download={download} onPickFeature={openDemo}>
          <header>
            <Wordmark light />
            <nav aria-label="Main">
              <a href="#playground">Playground</a>
              <a href="#features">Features</a>
              <a href="#install">Install</a>
            </nav>
            <div className="top-actions">
              <SupportButton open={openSupport} />
              <Github />
              <a className="get-app" href={download}>
                <AppleLogoIcon size={17} weight="fill" />
                Download<span> for Mac</span>
              </a>
            </div>
          </header>
          <Simulator
            mode={mode}
            setMode={setMode}
            mediaStage={mediaStage}
            setMediaStage={setMediaStage}
          />
        </Flight>
        <Features open={openDemo} />
        <Install />
      </main>
      <footer>
        <Wordmark />
        <a className="to-top" href="#overview" aria-label="Back to top">
          Back to top <ArrowUpIcon />
        </a>
        <div className="footer-links">
          <Github />
          <SupportButton open={openSupport} />
        </div>
      </footer>
      <dialog
        className="support-panel"
        ref={dialog}
        aria-labelledby="support-title"
        onClick={(event) => {
          if (event.target === event.currentTarget) dialog.current?.close()
        }}
      >
        <div>
          <button aria-label="Close" onClick={() => dialog.current?.close()}>
            <XIcon size={18} weight="bold" />
          </button>
          <HeartIcon size={36} weight="fill" />
          <h2 id="support-title">Support Notchus</h2>
          <p>
            {sponsorUrl
              ? 'Sponsor development or give Notchus a star to help other Mac users find it.'
              : 'Enjoying Notchus? A star on GitHub helps other Mac users discover it.'}
          </p>
          {sponsorUrl && (
            <a className="sponsor" href={sponsorUrl} target="_blank" rel="noopener noreferrer">
              <HeartIcon size={18} weight="fill" /> Sponsor on GitHub
            </a>
          )}
          <a href={repository} target="_blank" rel="noopener noreferrer">
            <StarIcon size={18} weight="bold" /> Star on GitHub
          </a>
        </div>
      </dialog>
      <Analytics />
    </>
  )
}

createRoot(document.getElementById('root')!).render(<App />)
