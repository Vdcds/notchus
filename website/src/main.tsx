import { createRoot } from 'react-dom/client'
import { useState } from 'react'
import {
  AppleLogoIcon,
  ArrowUpIcon,
  ArrowUpRightIcon,
  CheckIcon,
  CopyIcon,
  GithubLogoIcon,
} from '@phosphor-icons/react'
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

function Wordmark() {
  return (
    <a className="wordmark" href="#overview">
      <img width="38" height="31" src="./mark.svg" alt="" />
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
            Unzip the download and move Notchus to Applications. This build is ad-hoc signed and
            hasn’t been notarized by Apple. macOS may block it.
          </p>
          <div className="release-links">
            <a className="cta" href={download}>
              <AppleLogoIcon weight="fill" size={21} /> Download v{version}
            </a>
            <a href={repository + '/releases/tag/' + tag}>Release notes <ArrowUpRightIcon size={15} /></a>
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
  const [mode, setMode] = useState<Mode>('home')
  return (
    <>
      <header id="overview">
        <Wordmark />
        <nav aria-label="Main">
          <a href="#playground">Playground</a>
          <a href="#features">Features</a>
          <a href="#install">Install</a>
          <Github />
        </nav>
      </header>
      <main>
        <div className="hero">
          <h1>
            Notchus<span>v{version}</span>
          </h1>
          <p>A native command center for your MacBook notch.</p>
          <a className="cta" href="#install">
            <AppleLogoIcon size={22} weight="fill" />
            Get Notchus
          </a>
          <small>
            macOS 15+ <b>·</b> Apple Silicon
          </small>
        </div>
        <Simulator mode={mode} setMode={setMode} />
        <Features open={setMode} />
        <Install />
      </main>
      <footer>
        <Wordmark />
        <a href="#overview">
          Back to top <ArrowUpIcon />
        </a>
        <Github />
      </footer>
    </>
  )
}

createRoot(document.getElementById('root')!).render(<App />)
