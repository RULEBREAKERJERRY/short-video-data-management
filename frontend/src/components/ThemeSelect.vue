<script setup lang="ts">
import { computed, ref } from 'vue'
import { ClickOutside as vClickOutside } from 'element-plus'
import {
  bgStyles,
  presetColors,
  themeModes,
  useThemeStore
} from '../stores/theme'
import AppIcon from './AppIcon.vue'

const theme = useThemeStore()
const open = ref(false)
const trigger = ref<HTMLButtonElement>()

const isCustomColor = computed(() =>
  !presetColors.some(item => item.hex.toLowerCase() === theme.primaryColor.toLowerCase())
)

const activeBgDesc = computed(() =>
  bgStyles.find(item => item.id === theme.bgStyle)?.desc ?? ''
)

function close(restoreFocus = false) {
  if (!open.value) return
  open.value = false
  if (restoreFocus) trigger.value?.focus()
}

function onCustomColorInput(event: Event) {
  const target = event.target as HTMLInputElement
  if (target?.value) {
    theme.setPrimaryColor(target.value)
  }
}
</script>

<template>
  <div class="theme-control" v-click-outside="() => close()" @keydown.esc.stop="close(true)">
    <button
      ref="trigger"
      type="button"
      class="icon-btn theme-trigger"
      :class="{ 'is-open': open }"
      title="外观与主题配置"
      aria-label="外观与主题配置"
      :aria-expanded="open"
      @click="open = !open">
      <AppIcon name="shirt" :size="18" />
    </button>

    <Transition name="theme-pop">
      <div
        v-if="open"
        class="theme-popover"
        role="dialog"
        aria-label="外观与主题配置面板">
        <header class="popover-head">
          <div class="head-title">
            <AppIcon name="sparkles" :size="15" />
            <strong>外观与主题</strong>
          </div>
          <button
            v-if="theme.isCustomized"
            type="button"
            class="reset-btn"
            @click="theme.resetAppearance()">
            <AppIcon name="refresh" :size="12" />
            <span>恢复默认</span>
          </button>
        </header>

        <!-- 1. 外观模式（白天 / 黑夜 / 跟随系统） -->
        <section class="config-section">
          <div class="section-label">
            <span>昼夜模式</span>
            <small>{{ theme.resolvedScheme === 'dark' ? '当前深色' : '当前浅色' }}</small>
          </div>
          <div class="mode-grid" role="radiogroup" aria-label="昼夜模式">
            <button
              v-for="item in themeModes"
              :key="item.id"
              type="button"
              class="mode-card"
              :class="{ active: theme.mode === item.id }"
              role="radio"
              :aria-checked="theme.mode === item.id"
              @click="theme.setMode(item.id)">
              <span class="mode-preview" :class="`preview-${item.id}`" aria-hidden="true">
                <i class="bar" />
                <i class="dot" />
              </span>
              <span class="mode-meta">
                <AppIcon :name="item.icon" :size="14" />
                <em>{{ item.label }}</em>
              </span>
            </button>
          </div>
        </section>

        <!-- 2. 主题色（6 款精选预设 + 任意取色） -->
        <section class="config-section">
          <div class="section-label">
            <span>主题色</span>
            <code class="hex-chip">{{ theme.primaryColor.toUpperCase() }}</code>
          </div>
          <div class="swatch-row" role="radiogroup" aria-label="选择主题色">
            <button
              v-for="item in presetColors"
              :key="item.id"
              type="button"
              class="color-swatch"
              :class="{ active: theme.primaryColor.toLowerCase() === item.hex.toLowerCase() }"
              :style="{ '--swatch-color': item.hex }"
              :title="item.label"
              :aria-label="item.label"
              role="radio"
              :aria-checked="theme.primaryColor.toLowerCase() === item.hex.toLowerCase()"
              @click="theme.setPrimaryColor(item.hex)">
              <AppIcon
                v-if="theme.primaryColor.toLowerCase() === item.hex.toLowerCase()"
                name="check"
                :size="14" />
            </button>

            <label
              class="custom-swatch"
              :class="{ active: isCustomColor }"
              title="自定义任意主题色">
              <input
                type="color"
                :value="theme.primaryColor"
                aria-label="自定义任意主题色"
                @input="onCustomColorInput" />
              <span
                class="custom-swatch-core"
                :style="isCustomColor ? { background: theme.primaryColor } : undefined">
                <AppIcon v-if="isCustomColor" name="check" :size="13" />
                <AppIcon v-else name="plus" :size="13" />
              </span>
            </label>
          </div>
        </section>

        <!-- 3. 背景板块氛围 -->
        <section class="config-section">
          <div class="section-label">
            <span>背景氛围</span>
          </div>
          <div class="bg-grid" role="radiogroup" aria-label="背景氛围">
            <button
              v-for="item in bgStyles"
              :key="item.id"
              type="button"
              class="bg-pill"
              :class="{ active: theme.bgStyle === item.id }"
              role="radio"
              :aria-checked="theme.bgStyle === item.id"
              @click="theme.setBgStyle(item.id)">
              {{ item.label }}
            </button>
          </div>
          <p class="bg-desc">{{ activeBgDesc }}</p>
        </section>
      </div>
    </Transition>
  </div>
</template>

<style scoped>
.theme-trigger.is-open {
  border-color: var(--brand);
  background: var(--brand-soft);
  color: var(--brand-deep);
}

.theme-popover {
  position: absolute;
  z-index: 60;
  inset-block-start: calc(100% + 10px);
  inset-inline-end: 0;
  width: 296px;
  padding: 16px;
  border: 1px solid var(--line);
  border-radius: 16px;
  background: var(--surface-raised);
  color: var(--text);
  box-shadow: var(--shadow-card);
}

.popover-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 35px;
  padding-bottom: 12px;
  border-bottom: 1px solid var(--line);
}
.head-title {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  height: 22px;
  font-size: 14px;
  line-height: 1;
  color: var(--text);
}
.head-title :deep(svg) {
  color: var(--brand);
}

.reset-btn {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  height: 22px;
  padding: 0 7px;
  border: 1px solid var(--line);
  border-radius: 999px;
  background: var(--surface-subtle);
  color: var(--muted);
  cursor: pointer;
  font-size: 11px;
  line-height: 1;
  font-weight: 600;
  white-space: nowrap;
  transition: border-color 0.15s ease, color 0.15s ease;
}
.reset-btn:hover {
  border-color: var(--brand);
  color: var(--brand-deep);
}

.config-section {
  margin-top: 14px;
}

.section-label {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 8px;
}
.section-label > span {
  color: var(--text-secondary);
  font-size: 12.5px;
  font-weight: 650;
}
.section-label > small {
  color: var(--muted-light);
  font-size: 11.5px;
}
.hex-chip {
  padding: 1px 7px;
  border-radius: 6px;
  background: var(--surface-subtle);
  color: var(--brand-deep);
  font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
  font-size: 11px;
  font-weight: 700;
}

/* 1. Mode Cards */
.mode-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 8px;
}
.mode-card {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 6px;
  padding: 7px 6px;
  border: 1.5px solid var(--line);
  border-radius: 11px;
  background: var(--surface);
  color: var(--text-secondary);
  cursor: pointer;
  transition: border-color 0.16s ease, background-color 0.16s ease, color 0.16s ease;
}
.mode-card:hover {
  border-color: var(--brand-border);
}
.mode-card.active {
  border-color: var(--brand);
  background: var(--brand-soft);
  color: var(--brand-deep);
}

.mode-preview {
  position: relative;
  display: block;
  width: 100%;
  height: 28px;
  overflow: hidden;
  border: 1px solid rgb(148 163 184 / 26%);
  border-radius: 6px;
}
.mode-preview.preview-light {
  background: #f4f6fa;
}
.mode-preview.preview-dark {
  background: #141925;
}
.mode-preview.preview-system {
  background: linear-gradient(110deg, #f4f6fa 0% 50%, #141925 50% 100%);
}
.mode-preview .bar {
  position: absolute;
  top: 5px;
  left: 6px;
  width: 44%;
  height: 5px;
  border-radius: 999px;
  background: rgb(148 163 184 / 45%);
}
.mode-preview .dot {
  position: absolute;
  right: 6px;
  bottom: 5px;
  width: 8px;
  height: 8px;
  border-radius: 50%;
  background: var(--brand);
}

.mode-meta {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  font-size: 12px;
  font-weight: 600;
}
.mode-meta em {
  font-style: normal;
}

/* 2. Color Swatches */
.swatch-row {
  display: grid;
  grid-template-columns: repeat(7, minmax(0, 1fr));
  gap: 6px;
  align-items: center;
}

.color-swatch {
  display: inline-grid;
  width: 30px;
  height: 30px;
  margin: 0 auto;
  place-items: center;
  padding: 0;
  border: 2px solid transparent;
  border-radius: 50%;
  background: var(--swatch-color);
  color: #fff;
  cursor: pointer;
  box-shadow: inset 0 0 0 1px rgb(0 0 0 / 10%);
  transition: transform 0.16s ease, box-shadow 0.16s ease;
}
.color-swatch:hover {
  transform: scale(1.1);
}
.color-swatch.active {
  box-shadow:
    0 0 0 2px var(--surface-raised),
    0 0 0 4px var(--swatch-color);
}

.custom-swatch {
  position: relative;
  display: inline-grid;
  width: 30px;
  height: 30px;
  margin: 0 auto;
  place-items: center;
  padding: 2px;
  border-radius: 50%;
  background: conic-gradient(
    from 0deg,
    #fb5678,
    #f59e0b,
    #10b981,
    #00aeec,
    #2563eb,
    #7c3aed,
    #fb5678
  );
  cursor: pointer;
  transition: transform 0.16s ease, box-shadow 0.16s ease;
}
.custom-swatch:hover {
  transform: scale(1.1);
}
.custom-swatch.active {
  box-shadow:
    0 0 0 2px var(--surface-raised),
    0 0 0 4px var(--brand);
}
.custom-swatch input {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  opacity: 0;
  cursor: pointer;
}
.custom-swatch-core {
  display: grid;
  width: 100%;
  height: 100%;
  place-items: center;
  border-radius: 50%;
  background: var(--surface-raised);
  color: var(--text-secondary);
  pointer-events: none;
}
.custom-swatch.active .custom-swatch-core {
  color: var(--on-brand);
}

/* 3. Background Atmosphere */
.bg-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 6px;
}
.bg-pill {
  height: 32px;
  padding: 0 6px;
  border: 1px solid var(--line);
  border-radius: 9px;
  background: var(--surface);
  color: var(--text-secondary);
  cursor: pointer;
  font-size: 12px;
  font-weight: 600;
  transition: border-color 0.15s ease, background-color 0.15s ease, color 0.15s ease;
}
.bg-pill:hover {
  border-color: var(--brand-border);
  color: var(--text);
}
.bg-pill.active {
  border-color: var(--brand);
  background: var(--brand-soft);
  color: var(--brand-deep);
}
.bg-desc {
  margin: 7px 0 0;
  color: var(--muted-light);
  font-size: 11.5px;
  line-height: 1.45;
}

.theme-pop-enter-active,
.theme-pop-leave-active {
  transition: opacity 0.16s ease, transform 0.16s cubic-bezier(0.22, 1, 0.36, 1);
  transform-origin: top right;
}
.theme-pop-enter-from,
.theme-pop-leave-to {
  opacity: 0;
  transform: scale(0.95) translateY(-4px);
}
</style>
