import * as THREE from 'three'
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js'

// Each pair places a machined part in the closed and exploded views.
const assembly: Record<string, [number, number]> = {
  Barrel: [0, 0],
  Edge: [0.34, 0.34],
  Collar: [0.43, 0.98],
  Iris: [0.64, 1.6],
  Element: [0.72, 2.18],
  Stop: [0.95, 2.98],
  Trim: [1.06, 3.09],
  Rim: [1.12, 3.7],
  Band: [1.28, 3.86],
  Glass: [1.14, 4.55],
}

export async function loadOptics() {
  const model = (await new GLTFLoader().loadAsync('./optics.glb')).scene
  const metal = new THREE.MeshStandardMaterial({
    color: 0x383942,
    roughness: 0.27,
    metalness: 0.93,
    side: THREE.DoubleSide,
  })
  const trim = metal.clone()
  trim.color.set(0xa9b1ba)
  const accent = metal.clone()
  accent.color.set(0xff6429)
  const glass = new THREE.MeshPhysicalMaterial({
    color: 0x181957,
    roughness: 0.1,
    metalness: 0.73,
    iridescence: 1,
    iridescenceIOR: 1.55,
    clearcoat: 1,
    transparent: true,
    opacity: 0.78,
    side: THREE.DoubleSide,
  })

  for (const mesh of model.children) {
    if (!(mesh instanceof THREE.Mesh)) continue
    mesh.material = ['Glass', 'Element'].includes(mesh.name)
      ? glass
      : mesh.name === 'Band'
        ? accent
        : ['Edge', 'Trim'].includes(mesh.name)
          ? trim
          : metal
  }
  const copper = new THREE.Color(0xff6429)
  const silver = new THREE.Color(0xa9b1ba)
  const tint = new THREE.Color(0x181957)
  return {
    model,
    unfold(open: number) {
      accent.color.set(0x23232a).lerp(copper, open)
      trim.color.set(0x333439).lerp(silver, open)
      glass.color.set(0x08086a).lerp(tint, open)
      glass.opacity = 0.94 - open * 0.23
      for (const part of model.children) {
        const [closed, exploded] = assembly[part.name]
        part.position.z = THREE.MathUtils.lerp(closed - 1.4, exploded - 2.3, open)
      }
    },
  }
}
