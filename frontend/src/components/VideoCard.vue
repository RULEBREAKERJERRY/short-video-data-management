<script setup lang="ts">
import { computed, onBeforeUnmount, ref } from 'vue'
import { useRouter } from 'vue-router'
import VideoCover from './VideoCover.vue'
import UserAvatar from './UserAvatar.vue'
import AppIcon from './AppIcon.vue'
import type { DataRow } from '../types'

const props = withDefaults(defineProps<{ video: DataRow; showAuthor?: boolean }>(), { showAuthor: true })
const router = useRouter()

const previewActive = ref(false)
const previewReady = ref(false)
let hoverTimer: ReturnType<typeof setTimeout> | undefined

const get = (camel: string, snake: string) => props.video[camel] ?? props.video[snake] ?? 0
const title = computed(() => props.video.title || '未命名作品')
const authorId = computed(() => Number(get('authorId', 'author_id') || 0))
const author = computed(() => String(get('authorName', 'author_name') || '未知作者'))
const category = computed(() => String(get('categoryName', 'category_name') || '未分类'))
const publishedAt = computed(() => {
  const value = props.video.publishedAt || props.video.published_at
  return value ? String(value).replace('T', ' ').slice(5, 10) : ''
})
const plays = computed(() => get('playCount', 'play_count'))
const likes = computed(() => get('currentLikeCount', 'current_like_count'))
const comments = computed(() => get('validCommentCount', 'valid_comment_count'))
const filePath = computed(() => props.video.filePath ?? props.video.file_path)

function onMouseEnter() {
  if (!filePath.value) return
  clearTimeout(hoverTimer)
  hoverTimer = setTimeout(() => {
    previewActive.value = true
  }, 180)
}

function onMouseLeave() {
  clearTimeout(hoverTimer)
  previewActive.value = false
  previewReady.value = false
}

function goAuthor(event: MouseEvent) {
  if (!authorId.value) return
  event.preventDefault()
  event.stopPropagation()
  router.push(`/users/${authorId.value}`)
}

onBeforeUnmount(() => clearTimeout(hoverTimer))
</script>

<template>
  <router-link
    :to="`/videos/${video.id}`"
    class="video-card"
    :aria-label="`观看：${title}`"
    @mouseenter="onMouseEnter"
    @mouseleave="onMouseLeave">
    <div class="card-media">
      <VideoCover :file-path="filePath" :cover-path="video.coverPath ?? video.cover_path" />

      <video
        v-if="previewActive && filePath"
        :src="filePath"
        class="hover-preview-video"
        :class="{ visible: previewReady }"
        autoplay
        muted
        loop
        playsinline
        preload="auto"
        @playing="previewReady = true" />

      <span v-if="previewReady" class="preview-pill" aria-hidden="true">
        <i class="live-dot" />预览
      </span>

      <div class="media-overlay">
        <div class="overlay-stats">
          <span><AppIcon name="eye" :size="13" />{{ plays }}</span>
          <span><AppIcon name="heart" :size="13" />{{ likes }}</span>
          <span><AppIcon name="comment" :size="13" />{{ comments }}</span>
        </div>
        <span class="category-chip">{{ category }}</span>
      </div>
    </div>

    <div class="card-body">
      <h3 class="card-title">{{ title }}</h3>

      <div v-if="showAuthor" class="author-row">
        <button
          type="button"
          class="author-trigger"
          :title="`进入 ${author} 的主页`"
          @click="goAuthor">
          <UserAvatar :name="author" :size="22" />
          <span class="author-name">{{ author }}</span>
        </button>
        <time v-if="publishedAt">{{ publishedAt }}</time>
      </div>
    </div>
  </router-link>
</template>

<style scoped>
.video-card {
  display: flex;
  min-width: 0;
  flex-direction: column;
  overflow: hidden;
  border: 1px solid var(--line);
  border-radius: var(--radius-card);
  background: var(--surface);
  color: var(--text);
  box-shadow: var(--shadow-xs);
  transition: transform 0.22s cubic-bezier(0.22, 1, 0.36, 1), border-color 0.2s ease, box-shadow 0.22s ease;
}
.video-card:hover {
  transform: translateY(-4px);
  border-color: var(--brand-border);
  box-shadow: var(--shadow-card);
}

.card-media {
  position: relative;
  aspect-ratio: 16 / 9;
  overflow: hidden;
  background: var(--player);
}
.card-media :deep(.video-cover img),
.card-media :deep(.video-cover canvas) {
  transition: transform 0.36s cubic-bezier(0.22, 1, 0.36, 1);
}
.video-card:hover .card-media :deep(.video-cover img),
.video-card:hover .card-media :deep(.video-cover canvas) {
  transform: scale(1.04);
}

.hover-preview-video {
  position: absolute;
  inset: 0;
  z-index: 2;
  width: 100%;
  height: 100%;
  object-fit: cover;
  opacity: 0;
  transition: opacity 0.24s ease;
}
.hover-preview-video.visible { opacity: 1; }

.preview-pill {
  position: absolute;
  top: 10px;
  left: 10px;
  z-index: 3;
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 3px 9px;
  border-radius: 999px;
  background: rgb(15 23 42 / 72%);
  backdrop-filter: blur(6px);
  color: #fff;
  font-size: 11px;
  font-weight: 600;
}
.live-dot {
  width: 6px;
  height: 6px;
  border-radius: 50%;
  background: var(--brand);
  box-shadow: 0 0 8px var(--brand);
}

.media-overlay {
  position: absolute;
  right: 0;
  bottom: 0;
  left: 0;
  z-index: 3;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  padding: 24px 11px 9px;
  background: linear-gradient(180deg, transparent 0%, rgb(11 14 20 / 82%) 100%);
  color: #fff;
  pointer-events: none;
}
.overlay-stats {
  display: flex;
  align-items: center;
  gap: 10px;
  font-size: 11.5px;
  font-weight: 500;
  font-variant-numeric: tabular-nums;
  text-shadow: 0 1px 2px rgb(0 0 0 / 45%);
}
.overlay-stats span {
  display: inline-flex;
  align-items: center;
  gap: 4px;
}
.category-chip {
  flex: none;
  padding: 2px 8px;
  border: 1px solid rgb(255 255 255 / 22%);
  border-radius: 999px;
  background: rgb(255 255 255 / 14%);
  backdrop-filter: blur(4px);
  color: #fff;
  font-size: 11px;
  font-weight: 600;
}

.card-body {
  display: flex;
  flex: 1;
  flex-direction: column;
  justify-content: space-between;
  padding: 12px 14px 13px;
}
.card-title {
  display: -webkit-box;
  min-height: 2.7em;
  overflow: hidden;
  margin: 0;
  color: var(--text);
  font-size: 14.5px;
  font-weight: 650;
  line-height: 1.38;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
  transition: color 0.16s ease;
}
.video-card:hover .card-title {
  color: var(--brand-deep);
}

.author-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  margin-top: 10px;
  color: var(--muted);
  font-size: 12px;
}
.author-trigger {
  display: inline-flex;
  min-width: 0;
  align-items: center;
  gap: 7px;
  padding: 0;
  border: 0;
  background: transparent;
  color: var(--muted);
  cursor: pointer;
  transition: color 0.16s ease;
}
.author-trigger:hover { color: var(--brand-deep); }
.author-name {
  overflow: hidden;
  font-weight: 500;
  text-overflow: ellipsis;
  white-space: nowrap;
}
time {
  flex: none;
  color: var(--muted-light);
  font-size: 11.5px;
  font-variant-numeric: tabular-nums;
}
</style>
