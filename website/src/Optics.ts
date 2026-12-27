import * as THREE from 'three'
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js'
import { ScrollTrigger } from 'gsap/ScrollTrigger'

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

export function mountOptics(
  renderer: THREE.WebGLRenderer,
  environment: THREE.Texture,
  flight: { value: number },
) {
  const chapter = document.querySelector<HTMLElement>('.chapters article')!
  let model: THREE.Group | undefined
  let stopped = false
  let trigger: ScrollTrigger | undefined
  const scene = new THREE.Scene()
  scene.environment = environment
  const camera = new THREE.OrthographicCamera(-3.3, 3.3, 2.25, -2.25, 0.1, 25)
  camera.position.z = 10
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
  const light = new THREE.DirectionalLight(0x9acbff, 4)
  light.position.set(4, 4, -2)
  const warm = new THREE.DirectionalLight(0xff805c, 3)
  warm.position.set(-4, -2, 3)
  scene.add(light, warm)
  const canvases = Array.from(document.querySelectorAll<HTMLCanvasElement>('.optics'))
  function draw(t: number) {
    if (!model || flight.value < 0.98) return
    const output = canvases.find((el) => el.offsetWidth > 0)
    if (!output) return
    const ctx = output.getContext('2d')
    if (!ctx) return
    const open = THREE.MathUtils.smoothstep(t, 0.05, 0.67)
    for (const part of model.children) {
      const [closed, exploded] = assembly[part.name]
      part.position.z = THREE.MathUtils.lerp(closed - 0.65, exploded - 2.3, open)
    }
    model.rotation.set(0.18 + t * 0.14, -0.18 - open * 0.95, 0.22 + t * 0.06, 'ZXY')
    model.scale.setScalar(1.52 - open * 0.52)
    // At this point the laptop is offstage. Use its WebGL context for the macro view.
    const source = renderer.domElement
    const w = Math.floor(Math.min(source.width, source.height * 1.467, 1200))
    const h = Math.floor(w / 1.467)
    if (output.width !== w || output.height !== h) {
      output.width = w
      output.height = h
    }
    const ratio = renderer.getPixelRatio()
    renderer.setViewport(0, 0, w / ratio, h / ratio)
    renderer.render(scene, camera)
    renderer.setViewport(0, 0, source.width / ratio, source.height / ratio)
    ctx.clearRect(0, 0, w, h)
    ctx.drawImage(source, 0, source.height - h, w, h, 0, 0, w, h)
    output.classList.add('developed')
  }
  const loader = new IntersectionObserver(
    (entries) => {
      if (!entries.some((e) => e.isIntersecting)) return
      loader.disconnect()
      new GLTFLoader().load(
        './optics.glb',
        ({ scene: parts }) => {
          if (stopped) return
          model = parts
          scene.add(model)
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
          trigger = ScrollTrigger.create({
            trigger: chapter,
            start: 'top bottom',
            end: 'bottom 20%',
            onUpdate: (self) => draw(self.progress),
            onRefresh: (self) => draw(self.progress),
          })
          draw(trigger.progress)
        },
        undefined,
        () => {
          /* The geometric drawing stays visible if the model is unavailable. */
        },
      )
    },
    { rootMargin: '80% 0px' },
  )
  loader.observe(chapter)
  return () => {
    stopped = true
    loader.disconnect()
    trigger?.kill()
    canvases.forEach((el) => el.classList.remove('developed'))
    model?.traverse((m) => {
      if (m instanceof THREE.Mesh) m.geometry.dispose()
    })
    for (const material of [glass, trim, metal, accent]) material.dispose()
  }
}
