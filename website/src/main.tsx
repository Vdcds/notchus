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
const commands = `git clone --branch v1.0.0 ${repository}.git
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
            Build the native Swift and SwiftUI app from source with Swift 6. Install Xcode or its Command
            Line Tools, then run these commands in Terminal.
          </p>
          <a className="cta" href={repository + '/tree/v1.0.0'} target="_blank" rel="noopener noreferrer">
            <GithubLogoIcon weight="fill" size={21} /> View v1.0.0 source{' '}
            <ArrowUpRightIcon size={15} weight="bold" />
          </a>
        </div>
        <div className="terminal">
          <div>
            <span>
              <i />
              <i />
              <i />
            </span>
            Terminal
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
            Notchus<span>v1.0</span>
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
