import { useState, type CSSProperties } from 'react'
import {
  ArrowCounterClockwiseIcon,
  BatteryHighIcon,
  CheckIcon,
  DownloadSimpleIcon,
  HardDrivesIcon,
  ImageIcon,
  MemoryIcon,
  TrashIcon,
  WarningIcon,
} from '@phosphor-icons/react'

type Metric = 'battery' | 'ram' | 'storage'
type StorageView = 'overview' | 'downloads' | 'screenshots'

const ramApps = [
  { name: 'Chrome', gb: 4.8, squares: 32, color: '#5CA9FF' },
  { name: 'T3 Code', gb: 3.9, squares: 26, color: '#9CE9CC' },
  { name: 'Xcode', gb: 2.8, squares: 19, color: '#B99EFF' },
  { name: 'Figma', gb: 2.1, squares: 14, color: '#FF9F5A' },
  { name: 'Spotify', gb: 1.4, squares: 9, color: '#4CDA8A' },
  { name: 'System', gb: 3.4, squares: 20, color: '#ffffff3d' },
] as const

const ramCells = ramApps.flatMap((app) =>
  Array.from({ length: app.squares }, (_, idx) => ({
    key: `${app.name}-${idx}`,
    app: app.name,
    color: app.color,
    gb: app.gb,
  })),
)

const batterySeries = {
  '1h': [84, 83, 82, 81, 80, 79, 78, 78],
  '24h': [94, 89, 82, 74, 68, 79, 91, 86, 81, 78],
  '7d': [100, 72, 95, 64, 88, 52, 96, 78],
} as const

const initialDownloads = [
  { id: 'xcode', name: 'Xcode_26_beta.xip', size: '14.2 GB', gb: 14.2 },
  { id: 'mov', name: 'demo-capture-4k.mov', size: '8.6 GB', gb: 8.6 },
  { id: 'tar', name: 'model-weights.tar.gz', size: '5.4 GB', gb: 5.4 },
]

const initialScreenshots = [
  { id: 's1', name: 'Shot 23.14.png', size: '2.4 MB', hue: '0deg' },
  { id: 's2', name: 'Shot 21.08.png', size: '1.9 MB', hue: '185deg' },
  { id: 's3', name: 'Shot 19.42.png', size: '3.1 MB', hue: '280deg' },
  { id: 's4', name: 'Shot 16.05.png', size: '1.6 MB', hue: '125deg' },
]

export function SystemPanel() {
  const [metric, setMetric] = useState<Metric>('ram')
  const [range, setRange] = useState<keyof typeof batterySeries>('24h')
  const [hoveredApp, setHoveredApp] = useState<string | null>(null)
  const [storageView, setStorageView] = useState<StorageView>('overview')
  const [selectedDl, setSelectedDl] = useState<string[]>(['xcode'])
  const [trashedDl, setTrashedDl] = useState<string[]>([])
  const [selectedShots, setSelectedShots] = useState<string[]>(['s1', 's2'])
  const [trashedShots, setTrashedShots] = useState<string[]>([])

  const activeDownloads = initialDownloads.filter((f) => !trashedDl.includes(f.id))
  const activeShots = initialScreenshots.filter((s) => !trashedShots.includes(s.id))
  const freedGb = initialDownloads
    .filter((f) => trashedDl.includes(f.id))
    .reduce((sum, f) => sum + f.gb, 0)
  const usedPct = Math.max(40, Math.round(69 - freedGb * 0.4))

  const points = batterySeries[range]
  const path = points
    .map((val, i) => {
      const x = 6 + (i / (points.length - 1)) * 188
      const y = 64 - ((val - 40) / 65) * 52
      return `${i === 0 ? 'M' : 'L'}${x.toFixed(1)} ${y.toFixed(1)}`
    })
    .join(' ')

  const focusedRam = ramApps.find((a) => a.name === hoveredApp)

  return (
    <div className="system-demo">
      <div className="sys-rail" role="tablist" aria-label="System metrics">
        <button
          role="tab"
          aria-selected={metric === 'ram'}
          onClick={() => setMetric('ram')}
        >
          <MemoryIcon weight="fill" />
          <span>
            RAM
            <small>18.4 GB</small>
          </span>
        </button>
        <button
          role="tab"
          aria-selected={metric === 'storage'}
          onClick={() => setMetric('storage')}
        >
          <HardDrivesIcon weight="fill" />
          <span>
            Storage
            <small>{Math.round(312 + freedGb)} GB free</small>
          </span>
        </button>
        <button
          role="tab"
          aria-selected={metric === 'battery'}
          onClick={() => setMetric('battery')}
        >
          <BatteryHighIcon weight="fill" />
          <span>
            Battery
            <small>78% · 16d up</small>
          </span>
        </button>
      </div>

      <div className="sys-stage">
        {metric === 'ram' && (
          <div className="sys-ram">
            <div className="between">
              <strong>
                {focusedRam ? `${focusedRam.name} · ${focusedRam.gb} GB` : 'App memory grid'}
              </strong>
              <small>Hover squares</small>
            </div>
            <div
              className="ram-grid"
              onPointerLeave={() => setHoveredApp(null)}
              aria-label="App-colored RAM grid"
            >
              {ramCells.map((cell) => {
                const dim = hoveredApp !== null && hoveredApp !== cell.app
                return (
                  <span
                    key={cell.key}
                    title={`${cell.app}: ${cell.gb} GB`}
                    style={{
                      background: cell.color,
                      opacity: dim ? 0.18 : 1,
                    }}
                    onPointerEnter={() => setHoveredApp(cell.app)}
                  />
                )
              })}
            </div>
            <div className="ram-legend">
              {ramApps.slice(0, 5).map((app) => (
                <button
                  key={app.name}
                  className={hoveredApp === app.name ? 'lit' : ''}
                  onPointerEnter={() => setHoveredApp(app.name)}
                  onPointerLeave={() => setHoveredApp(null)}
                  onClick={() => setHoveredApp(hoveredApp === app.name ? null : app.name)}
                >
                  <i style={{ background: app.color }} />
                  {app.name}
                  <span>{app.gb}G</span>
                </button>
              ))}
            </div>
          </div>
        )}

        {metric === 'storage' && (
          <div className="sys-storage">
            <div className="between sys-subbar">
              <div>
                <button
                  aria-pressed={storageView === 'overview'}
                  onClick={() => setStorageView('overview')}
                >
                  Disk
                </button>
                <button
                  aria-pressed={storageView === 'downloads'}
                  onClick={() => setStorageView('downloads')}
                >
                  <DownloadSimpleIcon /> Downloads
                </button>
                <button
                  aria-pressed={storageView === 'screenshots'}
                  onClick={() => setStorageView('screenshots')}
                >
                  <ImageIcon /> Shots ({activeShots.length})
                </button>
              </div>
              {(trashedDl.length > 0 || trashedShots.length > 0) && (
                <button
                  className="sys-reset"
                  title="Restore sample files"
                  onClick={() => {
                    setTrashedDl([])
                    setTrashedShots([])
                  }}
                >
                  <ArrowCounterClockwiseIcon />
                </button>
              )}
            </div>

            {storageView === 'overview' && (
              <div className="storage-donut">
                <span className="ring" style={{ '--tint': '#b99eff' } as CSSProperties}>
                  <svg viewBox="0 0 44 44" aria-hidden>
                    <circle cx="22" cy="22" r="19" pathLength="100" />
                    <circle cx="22" cy="22" r="19" pathLength="100" strokeDasharray={`${usedPct} 100`} />
                  </svg>
                  {usedPct}%
                </span>
                <div>
                  <strong>{Math.round(312 + freedGb)} GB free</strong>
                  <small>
                    {freedGb > 0
                      ? `Moved ${freedGb.toFixed(1)} GB to Trash`
                      : 'Downloads · 69.6 GB · 84 screenshots'}
                  </small>
                  <div className="storage-cta">
                    <button onClick={() => setStorageView('downloads')}>Clean Downloads</button>
                    <button onClick={() => setStorageView('screenshots')}>Screenshots</button>
                  </div>
                </div>
              </div>
            )}

            {storageView === 'downloads' && (
              <div className="cleanup-list">
                {activeDownloads.length === 0 ? (
                  <p className="cleanup-empty">All large downloads moved to Trash (demo).</p>
                ) : (
                  activeDownloads.map((file) => {
                    const checked = selectedDl.includes(file.id)
                    return (
                      <button
                        key={file.id}
                        aria-pressed={checked}
                        onClick={() =>
                          setSelectedDl(
                            checked ? selectedDl.filter((x) => x !== file.id) : [...selectedDl, file.id],
                          )
                        }
                      >
                        <span className="chk">{checked && <CheckIcon weight="bold" />}</span>
                        <em>{file.name}</em>
                        <b>{file.size}</b>
                      </button>
                    )
                  })
                )}
                {activeDownloads.length > 0 && (
                  <button
                    className="trash-btn"
                    disabled={selectedDl.filter((id) => !trashedDl.includes(id)).length === 0}
                    onClick={() => {
                      setTrashedDl([...trashedDl, ...selectedDl])
                      setSelectedDl([])
                    }}
                  >
                    <TrashIcon weight="fill" /> Move selected to Trash
                  </button>
                )}
              </div>
            )}

            {storageView === 'screenshots' && (
              <div className="shots-wrap">
                {activeShots.length === 0 ? (
                  <p className="cleanup-empty">Screenshot library cleared (demo).</p>
                ) : (
                  <>
                    <div className="shots-grid">
                      {activeShots.map((shot) => {
                        const checked = selectedShots.includes(shot.id)
                        return (
                          <button
                            key={shot.id}
                            aria-pressed={checked}
                            onClick={() =>
                              setSelectedShots(
                                checked
                                  ? selectedShots.filter((x) => x !== shot.id)
                                  : [...selectedShots, shot.id],
                              )
                            }
                          >
                            <span className="shot-thumb" style={{ '--hue': shot.hue } as CSSProperties}>
                              {checked && <CheckIcon weight="bold" />}
                            </span>
                            <small>{shot.name}</small>
                          </button>
                        )
                      })}
                    </div>
                    <button
                      className="trash-btn"
                      disabled={selectedShots.filter((id) => !trashedShots.includes(id)).length === 0}
                      onClick={() => {
                        setTrashedShots([...trashedShots, ...selectedShots])
                        setSelectedShots([])
                      }}
                    >
                      <TrashIcon weight="fill" /> Trash {selectedShots.filter((id) => !trashedShots.includes(id)).length} selected
                    </button>
                  </>
                )}
              </div>
            )}
          </div>
        )}

        {metric === 'battery' && (
          <div className="sys-battery">
            <div className="between">
              <strong>
                78% <small className="inline">· 6h 14m left</small>
              </strong>
              <div className="bat-ranges">
                {(['1h', '24h', '7d'] as const).map((r) => (
                  <button key={r} aria-pressed={range === r} onClick={() => setRange(r)}>
                    {r}
                  </button>
                ))}
              </div>
            </div>
            <svg className="bat-graph" viewBox="0 0 200 70" aria-hidden>
              <defs>
                <linearGradient id="batFill" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="0%" stopColor="#9ce9cc" stopOpacity="0.34" />
                  <stop offset="100%" stopColor="#9ce9cc" stopOpacity="0" />
                </linearGradient>
              </defs>
              <path d={`${path} L194 68 L6 68 Z`} fill="url(#batFill)" />
              <path d={path} fill="none" stroke="#9ce9cc" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" />
              <circle cx="194" cy={64 - ((points[points.length - 1] - 40) / 65) * 52} r="3.4" fill="#9ce9cc" />
            </svg>
            <div className="bat-warn">
              <WarningIcon weight="fill" />
              <span>MacBook awake 16 days — restart recommended</span>
            </div>
          </div>
        )}
      </div>
    </div>
  )
}
