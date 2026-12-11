<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'
import raccoonVideo from '../assets/video/raccoon-dance.mp4'

const LOGICAL_SIZE = 252
const BLOCK_SIZE = 7

const videoRef = ref<HTMLVideoElement | null>(null)
const sampleCanvasRef = ref<HTMLCanvasElement | null>(null)
const displayCanvasRef = ref<HTMLCanvasElement | null>(null)

let rafId = 0

function isGreenScreen(r: number, g: number, b: number): boolean {
  const maxRB = r > b ? r : b
  return g > 110 && g - maxRB > 42 && g > r * 1.3 && g > b * 1.3
}

function renderFrame() {
  rafId = requestAnimationFrame(renderFrame)

  const video = videoRef.value
  const sampleCanvas = sampleCanvasRef.value
  const displayCanvas = displayCanvasRef.value
  if (!video || !sampleCanvas || !displayCanvas || video.readyState < 2) return

  const sampleCtx = sampleCanvas.getContext('2d', { willReadFrequently: true })
  const displayCtx = displayCanvas.getContext('2d')
  if (!sampleCtx || !displayCtx) return

  const cols = Math.floor(LOGICAL_SIZE / BLOCK_SIZE)
  const rows = Math.floor(LOGICAL_SIZE / BLOCK_SIZE)

  // Draw current video frame into the low-res sampling grid directly
  sampleCtx.drawImage(video, 0, 0, cols, rows)
  const pixels = sampleCtx.getImageData(0, 0, cols, rows).data

  const isDark = document.documentElement.classList.contains('dark')
  displayCtx.clearRect(0, 0, LOGICAL_SIZE, LOGICAL_SIZE)
  displayCtx.font = `700 ${BLOCK_SIZE + 1}px ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace`
  displayCtx.textAlign = 'center'
  displayCtx.textBaseline = 'middle'

  for (let y = 0; y < rows; y++) {
    for (let x = 0; x < cols; x++) {
      const idx = (y * cols + x) * 4
      let r = pixels[idx]
      let g = pixels[idx + 1]
      let b = pixels[idx + 2]
      const a = pixels[idx + 3]

      if (a < 20 || isGreenScreen(r, g, b)) continue

      // Suppress slight green-screen spill on silhouette edges
      const maxRB = r > b ? r : b
      if (g > maxRB) {
        g = Math.round(maxRB + (g - maxRB) * 0.25)
      }

      // Keep highlights readable on light cards and shadows visible on dark cards
      if (isDark) {
        r = Math.min(255, Math.round(r * 0.85 + 48))
        g = Math.min(255, Math.round(g * 0.85 + 48))
        b = Math.min(255, Math.round(b * 0.85 + 48))
      } else {
        r = Math.round(r * 0.84)
        g = Math.round(g * 0.84)
        b = Math.round(b * 0.84)
      }

      displayCtx.fillStyle = `rgb(${r}, ${g}, ${b})`
      displayCtx.fillText(
        '0',
        x * BLOCK_SIZE + BLOCK_SIZE * 0.5,
        y * BLOCK_SIZE + BLOCK_SIZE * 0.5
      )
    }
  }
}

function togglePlay() {
  const video = videoRef.value
  if (!video) return
  if (video.paused) {
    video.play().catch(() => {})
  } else {
    video.pause()
  }
}

onMounted(() => {
  const sampleCanvas = sampleCanvasRef.value
  const displayCanvas = displayCanvasRef.value
  if (sampleCanvas) {
    const cols = Math.floor(LOGICAL_SIZE / BLOCK_SIZE)
    sampleCanvas.width = cols
    sampleCanvas.height = cols
  }
  if (displayCanvas) {
    const dpr = Math.min(window.devicePixelRatio || 1, 2)
    displayCanvas.width = LOGICAL_SIZE * dpr
    displayCanvas.height = LOGICAL_SIZE * dpr
    const ctx = displayCanvas.getContext('2d')
    ctx?.scale(dpr, dpr)
  }

  videoRef.value?.play().catch(() => {})
  rafId = requestAnimationFrame(renderFrame)
})

onBeforeUnmount(() => {
  cancelAnimationFrame(rafId)
  videoRef.value?.pause()
})
</script>

<template>
  <div class="matrix-stage">
    <video
      ref="videoRef"
      :src="raccoonVideo"
      class="matrix-source-video"
      muted
      autoplay
      loop
      playsinline
      preload="auto"
      tabindex="-1"
      aria-hidden="true" />
    <canvas ref="sampleCanvasRef" class="matrix-sample-canvas" aria-hidden="true" />
    <canvas
      ref="displayCanvasRef"
      class="matrix-display-canvas"
      title="点击暂停 / 播放动画"
      aria-label="像素字符点阵动画"
      @click="togglePlay" />
  </div>
</template>

<style scoped>
.matrix-stage {
  position: relative;
  display: grid;
  width: 252px;
  height: 252px;
  place-items: center;
  user-select: none;
}

.matrix-source-video,
.matrix-sample-canvas {
  position: absolute;
  width: 1px;
  height: 1px;
  opacity: 0;
  pointer-events: none;
}

.matrix-display-canvas {
  display: block;
  width: 252px;
  height: 252px;
  cursor: pointer;
}
</style>
