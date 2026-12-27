import * as THREE from 'three'
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js'
import { film, vinyl } from './Film'
import { loadOptics } from './Optics'

const { lerp: mix, smoothstep: smooth } = THREE.MathUtils

function housing() {
  const outline = new THREE.Shape()
  outline.moveTo(-4.03, 0.695)
  outline.bezierCurveTo(-3.77, 0.695, -3.7, 0.62, -3.7, 0.37)
  outline.lineTo(-3.7, -0.12)
  outline.bezierCurveTo(-3.7, -0.51, -3.52, -0.66, -3.16, -0.66)
  outline.lineTo(3.16, -0.66)
  outline.bezierCurveTo(3.52, -0.66, 3.7, -0.51, 3.7, -0.12)
  outline.lineTo(3.7, 0.37)
  outline.bezierCurveTo(3.7, 0.62, 3.77, 0.695, 4.03, 0.695)
  outline.closePath()
  const shape = new THREE.ExtrudeGeometry(outline, {
    depth: 0.4,
    bevelSegments: 6,
    bevelSize: 0.035,
    bevelThickness: 0.05,
    curveSegments: 28,
  })
  shape.translate(0, 0, -0.45)
  return new THREE.Mesh(shape, [
    new THREE.MeshBasicMaterial({ color: 0x08080a, transparent: true }),
    new THREE.MeshStandardMaterial({
      color: 0x14141a,
      roughness: 0.26,
      metalness: 0.95,
      transparent: true,
    }),
  ])
}

function accessories(cover: THREE.Texture) {
  const sleeve = new THREE.Group()
  const charcoal = new THREE.MeshStandardMaterial({ color: 0x151517, roughness: 0.3, metalness: 0.74 })
  const record = new THREE.Mesh(new THREE.CircleGeometry(0.78, 128), vinyl())
  const jacket = new THREE.Mesh(new RoundedBoxGeometry(1.68, 1.68, 0.1, 5, 0.08), charcoal)
  const print = new THREE.Mesh(
    new THREE.PlaneGeometry(1.6, 1.6),
    new THREE.MeshBasicMaterial({ map: cover }),
  )
  print.position.z = 0.055
  jacket.add(print)
  sleeve.add(record, jacket)
  record.position.z = -0.08
  const gauges = new THREE.Group()
  for (const [r, color, arc] of [
    [0.8, 0xff5c19, 0.74],
    [0.53, 0x54e8b6, 0.57],
  ]) {
    const track = new THREE.Mesh(new THREE.TorusGeometry(r, 0.109, 20, 100), charcoal)
    const progress = new THREE.Mesh(
      new THREE.TorusGeometry(r, 0.115, 20, 100, Math.PI * 2 * arc),
      new THREE.MeshStandardMaterial({
        color,
        roughness: 0.23,
        metalness: 0.44,
        emissive: color,
        emissiveIntensity: 0.62,
      }),
    )
    progress.rotation.z = Math.PI * (0.5 - 2 * arc)
    gauges.add(track, progress)
  }
  return { sleeve, gauges, record }
}

export async function makeStory() {
  const loader = new THREE.TextureLoader()
  const [optics, wallpaper, cover] = await Promise.all([
    loadOptics(),
    loader.loadAsync('./solar.webp'),
    loader.loadAsync('./velocity.webp'),
  ])
  cover.colorSpace = THREE.SRGBColorSpace
  const scene = new THREE.Scene()
  const camera = new THREE.OrthographicCamera(-8, 8, 5, -5, 0.1, 150)
  camera.position.z = 55
  const { sky, display, uniforms: u } = film(wallpaper)
  const background = new THREE.Mesh(new THREE.PlaneGeometry(1, 10), sky)
  background.position.z = -54
  display.transparent = true
  const monitor = new THREE.Mesh(new THREE.PlaneGeometry(1, 8), display)
  monitor.position.set(0, 1.13 - 4, -0.6)
  const slab = housing()
  monitor.renderOrder = -3
  slab.renderOrder = -2
  const rig = new THREE.Group()
  const props = accessories(cover)
  rig.add(monitor, slab, props.sleeve, props.gauges)
  const warm = new THREE.DirectionalLight(0xff844e, 4)
  warm.position.set(-4, -2, 1)
  const edge = new THREE.DirectionalLight(0xc0d3ff, 5)
  edge.position.set(3, 5, -3)
  const key = new THREE.DirectionalLight(0xfff7ff, 1.6)
  key.position.set(-3, 4, 2)
  scene.add(rig, background, optics.model, warm, edge, key)

  // A sparse cloud of dust traces the change in depth between the optical elements.
  const cloud = new THREE.BufferGeometry()
  const points = new Float32Array(1800)
  for (let i = 0; i < points.length; i++) points[i] = (Math.random() - 0.5) * 19
  cloud.setAttribute('position', new THREE.BufferAttribute(points, 3))
  const dust = new THREE.Points(
    cloud,
    new THREE.PointsMaterial({ color: 0xe7ecff, transparent: true, size: 1.35, depthWrite: false }),
  )
  scene.add(dust)

  function draw(
    renderer: THREE.WebGLRenderer,
    t: number,
    width: number,
    height: number,
    compact: boolean,
    move: { x: number; y: number; focus: number },
  ) {
    const w = (10 * width) / height
    camera.left = -w / 2
    camera.right = w / 2
    camera.updateProjectionMatrix()
    const clock = performance.now() * 0.001
    const dive = smooth(t, 0, 0.76)
    const open = smooth(t, 0.42, 1.02) * (1 - smooth(t, 1.28, 1.98))
    const shift = smooth(t, 0.32, 0.96) * (1 - smooth(t, 1.28, 1.96))
    const arrival = smooth(t, 1.31, 1.89)
    const dock = smooth(t, 2.025, 2.41)
    const pull = smooth(t, 2.65, 2.99)
    const x = compact ? 0 : w * 0.205 * shift
    const y = compact ? mix(-1.23, -1.42, arrival) - shift * 0.48 : mix(-1.13, 0.04, shift) - arrival * 0.12
    const startSize = Math.min(w * (compact ? 0.8 : 0.45), 7.6) / 7.4
    const scale = mix(startSize * (1 + dive * 6), Math.min(w * (compact ? 0.62 : 0.48), 8.3) / 7.4, arrival)
    const tilt = arrival * (1 - pull)
    const bob = Math.sin(clock * 1.16)
    const faceY = y + tilt * bob * 0.073
    u.ratio.value = w / 10
    u.center.value.set(x, faceY + (1 - dive) * 1.09 * startSize)
    u.time.value = clock
    u.focus.value = dive
    u.wings.value = arrival
    u.pan.value = move.x
    u.scale.value = 8 * startSize
    background.scale.x = w
    monitor.scale.x = (w * 1.44) / startSize
    monitor.scale.y = Math.max(1, 0.62 / startSize)
    monitor.position.y = 1.13 - 4 * monitor.scale.y
    display.opacity = 1 - smooth(t, 0.22, 0.5)
    monitor.visible = display.opacity > 0
    const bodyAlpha = 1 - smooth(t, 0.29, 0.6) + smooth(t, 1.62, 1.88)
    slab.visible = bodyAlpha > 0
    slab.material.forEach((material) => (material.opacity = bodyAlpha))
    rig.position.set(x, faceY, 0)
    rig.rotation.set(
      tilt * (0.23 + 0.16 * move.y) - 0.84 * pull,
      tilt * (-0.22 + 0.31 * move.x + 0.085 * bob) + pull,
      tilt * (0.085 + 0.04 * move.x) + 0.27 * pull,
      'ZXY',
    )
    rig.scale.setScalar(scale * (1 + pull * 2.4))
    slab.scale.x = 1 + dock * 0.39
    const lens = optics.model
    lens.rotation.copy(rig.rotation)
    lens.rotation.y += shift * (-1.04 + 0.21 * move.x + 0.06 * bob)
    lens.rotation.x += shift * (0.26 + 0.11 * move.y)
    lens.rotation.z += shift * (0.34 + 0.05 * bob)
    lens.position.set(x, faceY, 0.045 + shift * 3)
    lens.scale.setScalar(
      mix(
        rig.scale.x * 0.254,
        compact ? Math.min(w * 0.15, 0.86) : Math.min(w * 0.081, 1.47),
        smooth(t, 0.02, 0.77) * (1 - smooth(t, 1.4, 2.05)),
      ),
    )
    const hover = move.focus * (1 - smooth(t, 0, 0.25))
    lens.scale.multiplyScalar(1 + hover * 0.76)
    lens.rotation.y += hover * move.x * 0.79
    warm.intensity = 4 * open + 0.05
    key.intensity = 0.15 + open * 2.7
    optics.unfold(open)
    dust.rotation.set(0.2 * clock * 0.08, dive * 0.4 + clock * 0.024, 0)
    dust.material.opacity = open * 0.38
    dust.visible = open > 0
    const { sleeve, record, gauges } = props
    const appear = smooth(t, 1.78, 1.93)
    for (const [i, part] of [sleeve, gauges].entries()) {
      part.visible = appear > 0
      const side = i * 2 - 1
      part.position.set(
        side * mix(compact ? 4.06 : 4.86, 4.34, dock),
        side * (1 - dock) * (0.53 + bob * 0.27),
        0.16 + (1 - dock) * 1.15,
      )
      part.rotation.set(
        (1 - dock) * -0.22,
        (1 - dock) * (0.37 + side * 0.4) + (1 - appear) * side * 1.85,
        side * (1 - dock) * 0.24,
      )
      part.scale.setScalar(appear * mix(compact ? 1.1 : 1.27, 0.55, dock))
    }
    record.position.x = 1.06 * (1 - dock)
    record.rotation.z = -clock * 0.64
    gauges.children.forEach((ring, i) => {
      if (i % 2)
        ring.rotation.z =
          Math.PI * ((i === 1 ? -0.98 : -0.64) + (1 - dock) * 1.5 + 0.027 * Math.sin(clock * 1.6 + i))
    })
    renderer.render(scene, camera)
  }

  function dispose() {
    scene.traverse((m) => {
      if (!(m instanceof THREE.Mesh || m instanceof THREE.Points)) return
      m.geometry.dispose()
      for (const material of [m.material].flat()) material.dispose()
    })
    wallpaper.dispose()
    cover.dispose()
  }
  return { draw, scene, dispose }
}
