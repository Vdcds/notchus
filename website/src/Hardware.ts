import { makeStory } from './Macro'
import * as THREE from 'three'
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js'
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js'
import { gsap } from 'gsap'

function texture(grille: boolean) {
  const canvas = document.createElement('canvas')
  canvas.width = grille ? 128 : 2048
  canvas.height = grille ? 1024 : 768
  const ctx = canvas.getContext('2d')!
  ctx.fillStyle = grille ? '#999aa0' : '#16161b'
  ctx.fillRect(0, 0, canvas.width, canvas.height)
  if (grille) {
    ctx.fillStyle = '#141417'
    for (let y = 4; y < 1024; y += 7)
      for (let x = 4; x < 128; x += 7) {
        ctx.beginPath()
        ctx.arc(x, y, 2.6, 0, Math.PI * 2)
        ctx.fill()
      }
  } else {
    ctx.fillStyle = '#f3f4fa'
    ctx.textAlign = 'center'
    const keys = [
      'esc ☀ ☀ ▤ ⌕ ♩ ☽ ◂◂ ▸Ⅱ ▸▸ ◀ − + ◉',
      '` 1 2 3 4 5 6 7 8 9 0 - = delete',
      'tab Q W E R T Y U I O P [ ] \\',
      "caps A S D F G H J K L ; ' return",
      'shift Z X C V B N M , . / shift',
      'fn ⌃ ⌥ ⌘ _ ⌘ ⌥ ◀ ↕ ▶',
    ]
    keys.forEach((row, y) =>
      row.split(' ').forEach((key, x) => {
        ctx.font = key.length > 1 ? '18px sans-serif' : '500 34px sans-serif'
        if (key !== '_') ctx.fillText(key, 64 + 128 * x, 74 + 128 * y, 90)
      }),
    )
  }
  const map = new THREE.CanvasTexture(canvas)
  map.flipY = false
  map.colorSpace = THREE.SRGBColorSpace
  map.anisotropy = 4
  return map
}

export async function mountHardware(
  host: HTMLElement,
  progress: { value: number; story: number },
  context: WebGL2RenderingContext,
) {
  const canvas = host.querySelector('canvas')!
  const screen = host.querySelector<HTMLElement>('.simulator')!
  const handle = host.querySelector<HTMLElement>('.handle')!
  const inspect = host.querySelector<HTMLElement>('.inspect')!
  const [{ scene: model }, story] = await Promise.all([
    new GLTFLoader().loadAsync('./notebook.glb'),
    makeStory(),
  ])
  const renderer = new THREE.WebGLRenderer({ canvas, context, alpha: true })
  const camera = new THREE.PerspectiveCamera(27, 1, 1, 400)
  const scene = new THREE.Scene()
  const pmrem = new THREE.PMREMGenerator(renderer)
  const room = new RoomEnvironment()
  const env = pmrem.fromScene(room, 0.035)
  story.scene.environment = env.texture
  scene.environment = env.texture
  scene.environmentIntensity = 0.75
  room.dispose()
  pmrem.dispose()
  const lid = new THREE.Group()
  const body = new THREE.Group()
  const pivot = new THREE.Group()
  scene.add(pivot)
  pivot.add(body)
  body.add(lid)
  const aluminium = new THREE.MeshStandardMaterial({ color: 0x53555c, roughness: 0.32, metalness: 0.89 })
  const black = new THREE.MeshStandardMaterial({ color: 0x0a0b0d, roughness: 0.38, metalness: 0.58 })
  // Soft contact shading beneath the hinge, keycaps and reflected display light.
  const screenGlow = { value: new THREE.Color(0xff5b21) }
  function finish(material: THREE.MeshStandardMaterial) {
    material.onBeforeCompile = (shader) => {
      shader.uniforms.screenGlow = screenGlow
      shader.vertexShader =
        'varying vec3 chassis;\n' +
        shader.vertexShader.replace(
          '#include <begin_vertex>',
          '#include <begin_vertex>\nchassis = position;',
        )
      shader.fragmentShader =
        'uniform vec3 screenGlow; varying vec3 chassis;\n' +
        shader.fragmentShader.replace(
          '#include <opaque_fragment>',
          `
        float falloff = smoothstep(0.,19.,chassis.z);
        float fresnel = 1. - abs(dot(normal,normalize(vViewPosition)));
        outgoingLight *= mix(.12,.72,falloff) * mix(.66,1.,smoothstep(-17.,14.,chassis.x));
        outgoingLight += .022 * screenGlow * (1.-falloff);
        outgoingLight += .08 * vec3(.82,.92,1.) * pow(fresnel,4.);
        #include <opaque_fragment>
      `,
        )
    }
  }
  const materials: Record<string, THREE.MeshStandardMaterial> = {
    Keys: new THREE.MeshStandardMaterial({
      map: texture(false),
      roughness: 0.58,
      metalness: 0.78,
      envMapIntensity: 0.36,
    }),
    Speakers: new THREE.MeshStandardMaterial({ map: texture(true), roughness: 0.46, metalness: 0.68 }),
    Trackpad: aluminium.clone(),
    Top: aluminium.clone(),
    Glass: new THREE.MeshStandardMaterial({ color: 0x030304, roughness: 0.22, metalness: 0.92 }),
    Well: new THREE.MeshStandardMaterial({
      color: 0x010104,
      roughness: 0.92,
      metalness: 0.1,
      envMapIntensity: 0,
    }),
  }
  materials.Trackpad.color.multiplyScalar(0.77)
  ;['Keys', 'Speakers', 'Top', 'Trackpad', 'Well'].forEach((name) => finish(materials[name]))
  for (const mesh of [...model.children]) {
    if (!(mesh instanceof THREE.Mesh)) continue
    const name = mesh.name
    mesh.material = materials[name] ?? (['Lid', 'Base', 'Top', 'Socket'].includes(name) ? aluminium : black)
    if (['Lid', 'Gasket', 'Glass'].includes(name)) lid.add(mesh)
    else body.add(mesh)
  }
  const key = new THREE.DirectionalLight(0xfff9f3, 1.4)
  key.position.set(2, 8, 5)
  const rim = new THREE.DirectionalLight(0xcce4ff, 3.4)
  rim.position.set(4, 1, -6)
  scene.add(key, rim)

  const movement = { x: 0, y: 0, swing: 0, focus: 0 }
  const pixels = new THREE.Matrix4()
  const clipToCSS = new THREE.Matrix4()
  const matrix = new THREE.Matrix4()
  const mix = THREE.MathUtils.lerp
  const smooth = THREE.MathUtils.smoothstep
  let width = 0,
    height = 0,
    screenWidth = 0,
    visible = false,
    drag = 0,
    lastTime = 0
  let compact = false
  let lastStory = -1
  const offset = new THREE.Vector3()
  const lidPoint = new THREE.Vector3()

  function resize() {
    width = host.clientWidth
    height = host.clientHeight
    compact = (width <= 800 && width <= height * 1.2) || height >= width * 1.05
    screenWidth = screen.offsetWidth
    renderer.setPixelRatio(Math.min(devicePixelRatio, 1.65, 2100 / width))
    renderer.setSize(width, height, false)
    camera.aspect = width / height
    camera.updateProjectionMatrix()
    // Project HTML pixels onto the opening in the lid, in the same coordinates as the GLB.
    pixels.set(
      31.08 / screenWidth,
      0,
      0,
      -15.54,
      0,
      -31.08 / screenWidth,
      0,
      20.34,
      0,
      0,
      1,
      0.273,
      0,
      0,
      0,
      1,
    )
    clipToCSS.set(width / 2, 0, 0, width / 2, 0, -height / 2, 0, height / 2, 0, 0, 0, 0, 0, 0, 0, 1)
    draw()
  }

  function draw() {
    if (progress.story < 2.94) {
      story.draw(renderer, progress.story, width, height, compact, movement)
      return
    }
    const t = progress.value
    const lighting = host.dataset.scene
    screenGlow.value.set(lighting === '1' ? 0xff9c61 : lighting === '2' ? 0x19e2b5 : 0xff5b21)
    rim.color.set(lighting === '1' ? 0xff9571 : lighting === '2' ? 0x01ffbf : 0xcce4ff)
    key.color.set(lighting === '1' ? 0xffc3a1 : lighting === '2' ? 0x92b9ff : 0xfff9f3)
    const zoom = smooth(t, 0.04, 0.96)
    const turn = smooth(t, 0, 0.79)
    const p = 1 - turn
    const bob = Math.sin(performance.now() * 0.00105)
    const entry = 1 - smooth(progress.story, 2.94, 3.47)
    const modelWidth = compact
      ? Math.min(width * 0.66, height * 0.404)
      : Math.min(width * 0.428, height * 0.716)
    const focal = height / (2 * Math.tan(THREE.MathUtils.degToRad(camera.fov) / 2))
    const distance =
      mix((focal * 32) / modelWidth, (focal * 31.08) / screenWidth + 0.273, zoom) * (1 - entry * 0.45)
    const centerX = mix(compact ? width * 0.514 : width * 0.68, width * 0.5, turn)
    const centerY = mix(
      height * (compact ? 0.675 : 0.483) + (bob * 5 + entry * height * 0.44) * p,
      height * 0.195,
      zoom,
    )
    // Offset the film gate instead of skewing perspective when the product sits off-center.
    camera.setViewOffset(width, height, width * 0.5 - centerX, height * 0.5 - centerY, width, height)
    camera.position.z = distance
    camera.updateMatrixWorld()
    pivot.rotation.set(
      (0.23 + movement.y * 0.055) * p,
      (-0.53 + movement.x * 0.068 + movement.swing - entry * 0.68) * p,
      (-0.065 - movement.x * 0.028 + entry * 0.32 + bob * 0.006) * p,
      'ZXY',
    )
    lid.rotation.x = (-0.31 + entry * 0.65) * p
    offset.set(0, -7.1, -5.6)
    lidPoint.set(0, 20.34, 0)
    body.position.copy(offset).lerp(lidPoint.negate(), zoom)
    scene.updateMatrixWorld()
    matrix
      .copy(clipToCSS)
      .multiply(camera.projectionMatrix)
      .multiply(camera.matrixWorldInverse)
      .multiply(lid.matrixWorld)
      .multiply(pixels)
    // Normalise the homogeneous transform to retain sharp text in WebKit.
    matrix.multiplyScalar(1 / matrix.elements[15])
    matrix.elements[10] = 1
    screen.style.transform =
      t >= 0.995
        ? 'translate(' + Math.round((width - screenWidth) / 2) + 'px,' + Math.round(centerY) + 'px)'
        : 'matrix3d(' + matrix.elements.join(',') + ')'
    if (t < 0.93) renderer.render(scene, camera)
  }

  function tick(time: number) {
    if (!visible || (progress.value === 1 && lastTime === -1)) return
    if (progress.story === lastStory && progress.value === 0 && !drag && time - lastTime < 1 / 35) return
    lastStory = progress.story
    lastTime = progress.value === 1 ? -1 : time
    draw()
  }
  const observer = new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting
    if (visible) gsap.ticker.add(tick)
    else gsap.ticker.remove(tick)
  })
  observer.observe(host)
  const size = new ResizeObserver(resize)
  size.observe(host)
  const move = (e: PointerEvent) => {
    if (progress.value > 0.1) return
    if (drag) {
      gsap.to(movement, {
        swing: THREE.MathUtils.clamp(-0.44, 0.95, ((e.clientX - drag) / width) * 3),
        duration: 0.23,
        overwrite: 'auto',
      })
    } else if (e.pointerType === 'mouse') {
      gsap.to(movement, {
        x: (e.clientX / width) * 2 - 1,
        y: (e.clientY / height) * 2 - 1,
        duration: 1,
        overwrite: 'auto',
        ease: 'power3.out',
      })
    }
  }
  const down = (e: PointerEvent) => {
    drag = e.clientX
    handle.setPointerCapture(e.pointerId)
  }
  const up = (e: PointerEvent) => {
    const click = e.type === 'pointerup' && Math.abs(drag - e.clientX) < 5
    drag = 0
    gsap.to(movement, { swing: 0, duration: 1.05, ease: 'elastic.out(1,.55)', overwrite: 'auto' })
    if (click) location.hash = 'playground'
  }
  const focusLens = (event: PointerEvent) => {
    gsap.to(movement, {
      focus: event.type === 'pointerenter' ? 1 : 0,
      duration: 0.55,
      overwrite: 'auto',
      ease: 'power2.out',
    })
  }
  inspect.addEventListener('pointerenter', focusLens)
  inspect.addEventListener('pointerleave', focusLens)
  host.addEventListener('pointermove', move)
  handle.addEventListener('pointerdown', down)
  handle.addEventListener('pointerup', up)
  handle.addEventListener('pointercancel', up)
  resize()
  host.classList.add('rendered')
  return () => {
    host.classList.remove('rendered')
    gsap.killTweensOf(movement)
    gsap.ticker.remove(tick)
    story.dispose()
    observer.disconnect()
    size.disconnect()
    inspect.removeEventListener('pointerenter', focusLens)
    inspect.removeEventListener('pointerleave', focusLens)
    host.removeEventListener('pointermove', move)
    handle.removeEventListener('pointerdown', down)
    handle.removeEventListener('pointerup', up)
    handle.removeEventListener('pointercancel', up)
    scene.traverse((mesh) => {
      if (mesh instanceof THREE.Mesh) {
        mesh.geometry.dispose()
        mesh.material.map?.dispose()
        mesh.material.dispose()
      }
    })
    env.dispose()
    renderer.dispose()
    screen.style.transform = ''
  }
}
