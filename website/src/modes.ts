import {
  MinusIcon,
  ChecksIcon,
  TimerIcon,
  SquaresFourIcon,
  MusicNotesIcon,
  CirclesThreeIcon,
  GaugeIcon,
  MicrophoneIcon,
  TextAlignLeftIcon,
  StackIcon,
  SlidersHorizontalIcon,
} from '@phosphor-icons/react'

export const modes = [
  { id: 'idle', name: 'Idle', icon: MinusIcon },
  { id: 'home', name: 'Home', icon: SquaresFourIcon },
  { id: 'media', name: 'Media', icon: MusicNotesIcon },
  { id: 'system', name: 'System', icon: GaugeIcon },
  { id: 'spaces', name: 'Spaces', icon: StackIcon },
  { id: 'agents', name: 'Agents', icon: CirclesThreeIcon },
  { id: 'tasks', name: 'Tasks', icon: ChecksIcon },
  { id: 'clock', name: 'Clock', icon: TimerIcon },
  { id: 'dictation', name: 'Dictation', icon: MicrophoneIcon },
  { id: 'prompter', name: 'Prompter', icon: TextAlignLeftIcon },
  { id: 'tray', name: 'Tray', icon: SlidersHorizontalIcon },
] as const

export type Mode = (typeof modes)[number]['id'] | 'search'
export type Navigate = (id: Mode) => void
