<script setup lang="ts">
import { computed, ref } from 'vue'
import type { DataRow } from '../types'

const props = defineProps<{ items: DataRow[] }>()

const W = 580
const H = 228
const pad = { top: 20, right: 18, bottom: 32, left: 40 }
const plotW = W - pad.left - pad.right
const plotH = H - pad.top - pad.bottom

const hoverIndex = ref<number | null>(null)

const points = computed(() => {
  const rows = props.items || []
  if (!rows.length) return []
  const maxVal = Math.max(
    4,
    ...rows.map(r => Math.max(Number(r.playCount ?? r.play_count ?? 0), Number(r.uniqueViewerCount ?? r.unique_viewer_count ?? 0)))
  )
  const niceMax = Math.ceil(maxVal / 4) * 4
  const stepX = rows.length > 1 ? plotW / (rows.length - 1) : 0

  return rows.map((r, i) => {
    const plays = Number(r.playCount ?? r.play_count ?? 0)
    const viewers = Number(r.uniqueViewerCount ?? r.unique_viewer_count ?? 0)
    const x = rows.length > 1 ? pad.left + i * stepX : pad.left + plotW / 2
    const yPlay = pad.top + plotH - (plays / niceMax) * plotH
    const yViewer = pad.top + plotH - (viewers / niceMax) * plotH
    return {
      index: i,
      label: String(r.label || String(r.playDate ?? r.play_date ?? '').slice(5)),
      fullDate: String(r.playDate ?? r.play_date ?? ''),
      plays,
      viewers,
      x,
      yPlay,
      yViewer,
      niceMax
    }
  })
})

const yTicks = computed(() => {
  const max = points.value[0]?.niceMax ?? 8
  return [0, 0.25, 0.5, 0.75, 1].map(ratio => ({
    val: Math.round(max * ratio),
    y: pad.top + plotH - ratio * plotH
  }))
})

function smoothPath(coords: { x: number; y: number }[]) {
  if (!coords.length) return ''
  if (coords.length === 1) return `M ${coords[0].x} ${coords[0].y}`
  let d = `M ${coords[0].x.toFixed(1)} ${coords[0].y.toFixed(1)}`
  for (let i = 0; i < coords.length - 1; i++) {
    const p0 = coords[i]
    const p1 = coords[i + 1]
    const cx = ((p0.x + p1.x) / 2).toFixed(1)
    d += ` C ${cx} ${p0.y.toFixed(1)}, ${cx} ${p1.y.toFixed(1)}, ${p1.x.toFixed(1)} ${p1.y.toFixed(1)}`
  }
  return d
}

const playLine = computed(() => smoothPath(points.value.map(p => ({ x: p.x, y: p.yPlay }))))
const viewerLine = computed(() => smoothPath(points.value.map(p => ({ x: p.x, y: p.yViewer }))))
const playArea = computed(() => {
  if (!points.value.length) return ''
  const first = points.value[0]
  const last = points.value[points.value.length - 1]
  const base = pad.top + plotH
  return `${playLine.value} L ${last.x.toFixed(1)} ${base} L ${first.x.toFixed(1)} ${base} Z`
})

const labelStride = computed(() => {
  const n = points.value.length
  if (n <= 10) return 1
  if (n <= 18) return 2
  return 4
})

const activePoint = computed(() =>
  hoverIndex.value !== null ? points.value[hoverIndex.value] : undefined
)
</script>

<template>
  <div class="trend-chart-wrap" @mouseleave="hoverIndex = null">
    <div class="chart-legend">
      <span><i class="dot coral" />每日播放次数</span>
      <span><i class="dot cyan" />观看人数</span>
    </div>

    <div class="svg-stage">
      <svg :viewBox="`0 0 ${W} ${H}`" role="img" aria-label="每日播放量与观看人数趋势图">
        <defs>
          <linearGradient id="playAreaGrad" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stop-color="var(--chart-play)" stop-opacity="0.28" />
            <stop offset="100%" stop-color="var(--chart-play)" stop-opacity="0.01" />
          </linearGradient>
        </defs>

        <!-- Grid Lines -->
        <g v-for="tick in yTicks" :key="tick.val">
          <line
            :x1="pad.left"
            :x2="W - pad.right"
            :y1="tick.y"
            :y2="tick.y"
            stroke="var(--chart-grid)"
            stroke-dasharray="4 4" />
          <text
            :x="pad.left - 8"
            :y="tick.y + 4"
            text-anchor="end"
            class="axis-text">
            {{ tick.val }}
          </text>
        </g>

        <!-- Area & Curves -->
        <path v-if="playArea" :d="playArea" fill="url(#playAreaGrad)" />
        <path
          v-if="playLine"
          :d="playLine"
          fill="none"
          stroke="var(--chart-play)"
          stroke-width="2.8"
          stroke-linecap="round" />
        <path
          v-if="viewerLine"
          :d="viewerLine"
          fill="none"
          stroke="var(--chart-like)"
          stroke-width="2.3"
          stroke-dasharray="5 3"
          stroke-linecap="round" />

        <!-- X Axis Labels (aligned from rightmost / latest date) -->
        <g v-for="pt in points" :key="pt.fullDate">
          <text
            v-if="(points.length - 1 - pt.index) % labelStride === 0"
            :x="pt.x"
            :y="H - 10"
            text-anchor="middle"
            class="axis-text">
            {{ pt.label }}
          </text>
        </g>

        <!-- Active Crosshair -->
        <line
          v-if="activePoint"
          :x1="activePoint.x"
          :x2="activePoint.x"
          :y1="pad.top"
          :y2="pad.top + plotH"
          stroke="var(--line-strong)"
          stroke-width="1.2"
          stroke-dasharray="3 3" />

        <!-- Data Dots -->
        <g v-for="pt in points" :key="`dot-${pt.index}`">
          <circle
            :cx="pt.x"
            :cy="pt.yPlay"
            :r="hoverIndex === pt.index ? 5.5 : 3.2"
            fill="var(--surface)"
            stroke="var(--chart-play)"
            stroke-width="2.4" />
          <circle
            :cx="pt.x"
            :cy="pt.yViewer"
            :r="hoverIndex === pt.index ? 5 : 2.8"
            fill="var(--surface)"
            stroke="var(--chart-like)"
            stroke-width="2.2" />
        </g>

        <!-- Invisible Hover Columns -->
        <rect
          v-for="pt in points"
          :key="`hit-${pt.index}`"
          :x="pt.x - (plotW / Math.max(points.length, 1)) / 2"
          :y="pad.top"
          :width="Math.max(18, plotW / Math.max(points.length, 1))"
          :height="plotH"
          fill="transparent"
          style="cursor: crosshair"
          @mouseenter="hoverIndex = pt.index" />
      </svg>

      <div
        v-if="activePoint"
        class="chart-tooltip"
        :style="{ left: `${Math.min(82, Math.max(12, (activePoint.x / W) * 100))}%` }">
        <strong>{{ activePoint.fullDate }}</strong>
        <div><i class="dot coral" />播放次数：<b>{{ activePoint.plays }}</b></div>
        <div><i class="dot cyan" />观看人数：<b>{{ activePoint.viewers }}</b></div>
      </div>
    </div>
  </div>
</template>

<style scoped>
.trend-chart-wrap { position: relative; }
.chart-legend {
  display: flex;
  align-items: center;
  gap: 16px;
  margin-bottom: 8px;
  color: var(--muted);
  font-size: 12px;
  font-weight: 600;
}
.chart-legend span {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}
.dot {
  display: inline-block;
  width: 8px;
  height: 8px;
  border-radius: 50%;
}
.dot.coral { background: var(--chart-play); }
.dot.cyan { background: var(--chart-like); }

.svg-stage {
  position: relative;
  width: 100%;
}
svg {
  display: block;
  width: 100%;
  height: auto;
  overflow: visible;
}
.axis-text {
  fill: var(--muted-light);
  font-size: 11px;
  font-variant-numeric: tabular-nums;
}

.chart-tooltip {
  position: absolute;
  top: 8px;
  transform: translateX(-50%);
  padding: 9px 12px;
  border: 1px solid var(--line);
  border-radius: 10px;
  background: var(--surface-raised);
  backdrop-filter: blur(8px);
  box-shadow: var(--shadow-card);
  font-size: 12px;
  pointer-events: none;
  white-space: nowrap;
}
.chart-tooltip strong {
  display: block;
  margin-bottom: 4px;
  color: var(--text);
  font-size: 12px;
}
.chart-tooltip div {
  display: flex;
  align-items: center;
  gap: 6px;
  margin-top: 2px;
  color: var(--text-secondary);
}
.chart-tooltip b {
  margin-left: auto;
  padding-left: 8px;
  color: var(--text);
  font-variant-numeric: tabular-nums;
}
</style>
