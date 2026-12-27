import { createRoot } from 'react-dom/client'
import { useState } from 'react'
import {
  AppleLogoIcon,
  ArrowUpIcon,
  ArrowUpRightIcon,
  CheckIcon,
  CoffeeIcon,
  CopyIcon,
  GithubLogoIcon,
} from '@phosphor-icons/react'
import { Flight } from './Flight'
import { Simulator } from './Simulator'
import type { Mode } from './modes'
import { Features } from './Features'
import './style.css'

const repository = 'https://github.com/Vdcds/notchus'
const version = '1.10'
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

function CoffeeLink() {
  const url = import.meta.env.VITE_COFFEE_URL
  if (!url) return null
  return (
    <a
      className="coffee"
      href={url}
      target="_blank"
      rel="noopener noreferrer"
      aria-label="Buy me a coffee"
    >
      <CoffeeIcon size={21} weight="fill" />
      <span>Buy me a coffee</span>
    </a>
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
  return (
    <>
      <main id="overview">
        <Flight version={version} download={download}>
          <header>
            <Wordmark light />
            <nav aria-label="Main">
              <a href="#playground">Playground</a>
              <a href="#features">Features</a>
              <a href="#install">Install</a>
            </nav>
            <div className="top-actions">
              <CoffeeLink />
              <Github />
              <a className="get-app" href={download}>
                <AppleLogoIcon size={17} weight="fill" />
                Download<span> for Mac</span>
              </a>
            </div>
          </header>
          <Simulator mode={mode} setMode={setMode} />
        </Flight>
        <Features open={setMode} />
        <Install />
      </main>
      <footer>
        <Wordmark />
        <a className="to-top" href="#overview" aria-label="Back to top">
          Back to top <ArrowUpIcon />
        </a>
        <div className="footer-links">
          <Github />
          <CoffeeLink />
        </div>
      </footer>
    </>
  )
}

createRoot(document.getElementById('root')!).render(<App />)
