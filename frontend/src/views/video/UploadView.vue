<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import http, { dataOf } from '../../api/http'
import AppIcon from '../../components/AppIcon.vue'
import PageHeader from '../../components/PageHeader.vue'
import type { DataRow } from '../../types'

const categories = ref<DataRow[]>([])
const file = ref<File>()
const busy = ref(false)
const progress = ref(0)
const dragging = ref(false)
const form = reactive({ title: '', description: '', categoryId: undefined as number | undefined })
const router = useRouter()

const fileInput = ref<HTMLInputElement>()
const previewUrl = ref('')
const player = ref<HTMLVideoElement>()
const cover = ref<Blob>()
const coverUrl = ref('')
const capturing = ref(false)
let captureId = 0
let selectionId = 0
const fileMeta = computed(() => {
  if (!file.value) return ''
  const size = file.value.size / 1024 / 1024
  return `${file.value.name} · ${size >= 100 ? Math.round(size) : size.toFixed(1)} MB`
})
const canSubmit = computed(() => Boolean(file.value && form.title.trim() && form.categoryId && !capturing.value))

async function matchesVideoHeader(selected: File, extension: string) {
  const bytes = await selected.slice(0, 16).arrayBuffer()
  if (bytes.byteLength < 16) return false

  const header = new DataView(bytes)
  if (extension === '.webm') return header.getUint32(0) === 0x1a45dfa3
  if (extension === '.ogg') return header.getUint32(0) === 0x4f676753 && header.getUint8(4) === 0

  const boxSize = header.getUint32(0)
  const boxType = String.fromCharCode(...new Uint8Array(bytes, 4, 4))
  if (boxType === 'ftyp') {
    const brand = String.fromCharCode(...new Uint8Array(bytes, 8, 4))
    return boxSize >= 16 && boxSize <= selected.size
      && (/^(isom|iso[2-9]|mp4[12]|avc1|dash|M4V |MSNV)$/.test(brand) || (extension === '.mov' && brand === 'qt  '))
  }
  return extension === '.mov' && boxSize >= 8 && boxSize <= selected.size && /^(moov|mdat|wide)$/.test(boxType)
}

async function chooseFile(selected?: File) {
  if (!selected || busy.value) return
  const currentSelection = ++selectionId
  if (selected.size > 200 * 1024 * 1024) {
    ElMessage.warning('视频不能超过 200 MB，请选择较小的文件')
    return
  }
  if (/\.avi$/i.test(selected.name) || /^video\/(x-msvideo|avi|msvideo|x-ms-video|vnd\.avi)$/i.test(selected.type)) {
    ElMessage.warning('不支持上传 AVI 视频，请选择 MP4 或 WebM 等受支持的格式')
    return
  }
  const dot = selected.name.lastIndexOf('.')
  const extension = dot >= 0 ? selected.name.slice(dot).toLowerCase() : '.mp4'
  if (!/^\.(mp4|webm|mov|m4v|ogg)$/.test(extension)) {
    ElMessage.warning('此文件格式暂不支持')
    return
  }
  const validHeader = await matchesVideoHeader(selected, extension).catch(() => false)
  if (currentSelection !== selectionId || busy.value) return
  if (!validHeader) {
    ElMessage.warning('无法读取此视频，文件可能已损坏或格式不受支持。')
    return
  }
  const replacing = Boolean(file.value)
  const nextUrl = URL.createObjectURL(selected)
  clearCover()
  if (previewUrl.value) URL.revokeObjectURL(previewUrl.value)
  previewUrl.value = nextUrl
  file.value = selected
  if (replacing || !form.title.trim()) {
    form.title = selected.name.replace(/\.[^.]+$/, '').slice(0, 120)
  }
  if (replacing) {
    form.description = ''
  }
  progress.value = 0
}

function onFileChange(event: Event) {
  const input = event.currentTarget as HTMLInputElement
  void chooseFile(input.files?.[0])
  input.value = ''
}

function onDrop(event: DragEvent) {
  dragging.value = false
  void chooseFile(event.dataTransfer?.files?.[0])
}

function clearCover() {
  captureId += 1
  capturing.value = false
  if (coverUrl.value) URL.revokeObjectURL(coverUrl.value)
  coverUrl.value = ''
  cover.value = undefined
}

function captureCover() {
  const video = player.value
  if (!video || video.seeking || video.readyState < HTMLMediaElement.HAVE_CURRENT_DATA || !video.videoWidth || !video.videoHeight) {
    ElMessage.warning('请等视频定位完成后再截取封面')
    return
  }
  const canvas = document.createElement('canvas')
  const scale = Math.min(1, 960 / Math.max(video.videoWidth, video.videoHeight))
  canvas.width = Math.max(1, Math.round(video.videoWidth * scale))
  canvas.height = Math.max(1, Math.round(video.videoHeight * scale))
  const context = canvas.getContext('2d')
  if (!context) {
    ElMessage.warning('无法生成封面')
    return
  }
  video.pause()
  context.drawImage(video, 0, 0, canvas.width, canvas.height)
  const currentCapture = ++captureId
  capturing.value = true
  canvas.toBlob((image) => {
    if (currentCapture !== captureId) return
    capturing.value = false
    if (!image || image.type !== 'image/jpeg') {
      ElMessage.warning('无法生成封面')
      return
    }
    if (coverUrl.value) URL.revokeObjectURL(coverUrl.value)
    cover.value = image
    coverUrl.value = URL.createObjectURL(image)
  }, 'image/jpeg', 0.85)
}

async function cancelSubmission() {
  const confirmed = await ElMessageBox.confirm('确定取消投稿？当前视频、封面、标题和简介将被清空。', '取消投稿', {
    confirmButtonText: '取消投稿',
    cancelButtonText: '继续编辑',
    type: 'warning'
  }).then(() => true, () => false)
  if (!confirmed || busy.value) return

  selectionId += 1
  clearCover()
  if (previewUrl.value) URL.revokeObjectURL(previewUrl.value)
  previewUrl.value = ''
  file.value = undefined
  form.title = ''
  form.description = ''
  form.categoryId = categories.value[0]?.id
  progress.value = 0
  dragging.value = false
}

async function submit() {
  if (capturing.value || busy.value) return
  if (!canSubmit.value) return ElMessage.warning('请填写标题、选择分类并添加视频文件')
  selectionId += 1
  const body = new FormData()
  body.append('title', form.title)
  body.append('description', form.description)
  body.append('categoryId', String(form.categoryId))
  body.append('file', file.value!)
  if (cover.value) body.append('cover', cover.value, 'cover.jpg')
  busy.value = true
  progress.value = 0
  try {
    const id = dataOf<number>(await http.post('/videos', body, {
      onUploadProgress(event) {
        if (event.total) progress.value = Math.round((event.loaded / event.total) * 100)
      }
    }))
    ElMessage.success('视频发布成功')
    router.push(`/videos/${id}`)
  } catch {
    // The HTTP interceptor reports the error. Keep the draft available for retry.
  } finally {
    busy.value = false
  }
}

onMounted(async () => {
  categories.value = dataOf<DataRow[]>(await http.get('/categories'))
  if (categories.value.length && !form.categoryId) {
    form.categoryId = categories.value[0].id
  }
})

onBeforeUnmount(() => {
  selectionId += 1
  clearCover()
  if (previewUrl.value) URL.revokeObjectURL(previewUrl.value)
})
</script>

<template>
  <div class="page upload-page">
    <PageHeader
      title="投稿中心 · 发布新作品"
      badge="Upload Studio"
      subtitle="选择视频，填写作品信息后发布。" />

    <div class="upload-layout" :class="{ 'has-file': Boolean(file) }">
      <input ref="fileInput" type="file" accept="video/*" hidden @change="onFileChange" />
      <button
        v-if="!file"
        type="button"
        class="drop-zone"
        :class="{ dragging }"
        @click="fileInput?.click()"
        @dragover.prevent="dragging = true"
        @dragleave.prevent="dragging = false"
        @drop.prevent="onDrop">
        <span class="drop-icon"><AppIcon name="upload" :size="30" /></span>
        <strong>拖拽视频文件到此处，或点击选择</strong>
        <small>支持 MP4、WebM、MOV 格式 · 单文件最大 200 MB</small>
        <span class="choose-pill">选择本地视频</span>
      </button>

      <div
        v-else
        class="preview-card"
        :class="{ dragging }"
        @dragover.prevent="dragging = !busy"
        @dragleave.prevent="dragging = false"
        @drop.prevent="onDrop">
        <video ref="player" :key="previewUrl" :src="previewUrl" controls playsinline />
        <div class="file-meta">
          <AppIcon name="video" :size="18" />
          <span>{{ fileMeta }}</span>
          <button type="button" :disabled="busy" @click="fileInput?.click()">更换视频</button>
          <button type="button" :disabled="busy" @click="cancelSubmission">取消投稿</button>
        </div>
        <div class="cover-controls">
          <img v-if="coverUrl" :src="coverUrl" alt="已选封面" />
          <el-button size="small" :disabled="busy || capturing" @click="captureCover">将当前帧设为封面</el-button>
          <el-button v-if="coverUrl" size="small" :disabled="busy" @click="clearCover">移除封面</el-button>
        </div>
      </div>

      <div class="panel checklist-panel">
        <h3>发布前检查</h3>
        <div class="check-grid">
          <div class="check-item" :class="{ done: Boolean(file) }">
            <span><AppIcon name="check" :size="14" /></span>
            <div>
              <strong>视频文件</strong>
              <small>{{ file ? '已选择视频' : '等待选择视频文件' }}</small>
            </div>
          </div>
          <div class="check-item" :class="{ done: Boolean(form.title.trim()) }">
            <span><AppIcon name="check" :size="14" /></span>
            <div>
              <strong>作品标题</strong>
              <small>{{ form.title.trim() ? '已填写标题' : '请填写标题' }}</small>
            </div>
          </div>
          <div class="check-item" :class="{ done: Boolean(form.categoryId) }">
            <span><AppIcon name="check" :size="14" /></span>
            <div>
              <strong>所属频道</strong>
              <small>{{ form.categoryId ? '已选择频道' : '请选择频道' }}</small>
            </div>
          </div>
        </div>
      </div>

      <section class="panel form-panel">
        <el-form label-position="top" @submit.prevent="submit">
          <el-form-item label="作品标题" required>
            <el-input v-model="form.title" maxlength="120" show-word-limit placeholder="给作品起一个清晰吸睛的标题" />
          </el-form-item>

          <el-form-item label="选择频道" required>
            <div class="category-pills">
              <button
                v-for="cat in categories"
                :key="cat.id"
                type="button"
                :class="{ active: form.categoryId === cat.id }"
                @click="form.categoryId = cat.id">
                {{ cat.name }}
              </button>
            </div>
          </el-form-item>

          <el-form-item label="作品简介" class="description-item">
            <el-input
              v-model="form.description"
              type="textarea"
              :rows="5"
              maxlength="1000"
              show-word-limit
              placeholder="补充画面看点、拍摄地点或创作背景（选填）" />
          </el-form-item>

          <div v-if="busy" class="upload-progress">
            <el-progress :percentage="progress" :stroke-width="8" />
            <span>正在上传视频，请稍候…</span>
          </div>

          <el-button class="submit-button" type="primary" native-type="submit" :loading="busy" :disabled="!canSubmit">
            <AppIcon name="upload" :size="16" />
            {{ busy ? '正在发布…' : '立即投稿发布' }}
          </el-button>
        </el-form>
      </section>
    </div>
  </div>
</template>

<style scoped>
.upload-page {
  container-type: inline-size;
}

.upload-layout {
  display: grid;
  grid-template-columns: minmax(0, 1.15fr) 420px;
  grid-template-rows: 1fr auto;
  column-gap: 20px;
  row-gap: 16px;
  align-items: stretch;
}
.upload-layout.has-file {
  grid-template-rows: auto auto;
}

.drop-zone {
  grid-column: 1;
  grid-row: 1;
  display: grid;
  min-height: 260px;
  place-content: center;
  justify-items: center;
  gap: 12px;
  padding: 36px;
  border: 2px dashed var(--line-strong);
  border-radius: var(--radius-panel);
  background: var(--surface);
  color: var(--text);
  cursor: pointer;
  font: inherit;
  text-align: center;
  transition: border-color 0.18s ease, background-color 0.18s ease, transform 0.18s ease;
}
.drop-zone:hover,
.drop-zone.dragging {
  border-color: var(--brand);
  background: var(--brand-soft);
}
.drop-icon {
  display: grid;
  width: 64px;
  height: 64px;
  place-items: center;
  border-radius: 20px;
  background: var(--brand-soft);
  color: var(--brand-deep);
}
.drop-zone strong { font-size: 18px; font-weight: 700; }
.drop-zone small { max-width: 400px; color: var(--muted); font-size: 13px; line-height: 1.65; }
.choose-pill {
  margin-top: 6px;
  padding: 8px 18px;
  border-radius: 999px;
  background: var(--brand);
  color: var(--on-brand-fill);
  font-size: 13px;
  font-weight: 650;
  box-shadow: 0 6px 14px var(--brand-glow);
}

.preview-card {
  grid-column: 1;
  grid-row: 1;
  min-width: 0;
  overflow: hidden;
  border: 1px solid var(--line);
  border-radius: var(--radius-panel);
  background: var(--surface);
  box-shadow: var(--shadow-panel);
}
.preview-card.dragging {
  outline: 2px dashed var(--brand);
  outline-offset: -2px;
}
.preview-card video {
  display: block;
  width: 100%;
  aspect-ratio: 16 / 9;
  background: var(--player);
}
.file-meta {
  display: flex;
  min-height: 44px;
  align-items: center;
  gap: 9px;
  padding: 12px 16px;
  color: var(--text-secondary);
  font-size: 13px;
}
.cover-controls {
  display: flex;
  min-height: 40px;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  padding: 0 16px 12px;
}
.cover-controls img {
  width: 96px;
  aspect-ratio: 16 / 9;
  object-fit: cover;
  border-radius: 6px;
}
.cover-controls .el-button + .el-button { margin-left: 0; }
.file-meta span {
  min-width: 0;
  flex: 1;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.file-meta button {
  padding: 0;
  border: 0;
  background: transparent;
  color: var(--brand-deep);
  cursor: pointer;
  font-weight: 650;
  line-height: 1.4;
  flex-shrink: 0;
}

.checklist-panel {
  grid-column: 1;
  grid-row: 2;
  min-width: 0;
}
.checklist-panel h3 { margin: 0 0 12px; font-size: 14.5px; font-weight: 700; }
.check-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 10px;
}
.check-item {
  display: flex;
  align-items: center;
  gap: 9px;
  padding: 10px 11px;
  border-radius: 11px;
  background: var(--surface-subtle);
}
.check-item > span {
  display: grid;
  width: 24px;
  height: 24px;
  flex: none;
  place-items: center;
  border-radius: 50%;
  background: var(--placeholder-bg);
  color: #fff;
}
.check-item.done > span {
  background: var(--success);
}
.check-item strong { display: block; font-size: 12.5px; font-weight: 650; }
.check-item small { display: block; margin-top: 2px; color: var(--muted); font-size: 11px; }

.category-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.category-pills button {
  padding: 6px 14px;
  border: 1px solid var(--line);
  border-radius: 999px;
  background: var(--surface-subtle);
  color: var(--text-secondary);
  cursor: pointer;
  font-size: 13px;
  font-weight: 600;
  transition: all 0.15s ease;
}
.category-pills button:hover {
  border-color: var(--brand);
  color: var(--brand-deep);
}
.category-pills button.active {
  border-color: var(--brand);
  background: var(--brand);
  color: #fff;
}

.form-panel {
  grid-column: 2;
  grid-row: 1 / 3;
  display: flex;
  flex-direction: column;
  min-height: calc((100cqi - 442px) * 0.5625 + 86px);
  padding: 24px;
}
.upload-layout.has-file .form-panel {
  grid-row: 1;
}
.form-panel :deep(.el-form) {
  display: flex;
  flex: 1;
  flex-direction: column;
}
.description-item {
  display: flex;
  flex: 1;
  flex-direction: column;
}
.description-item :deep(.el-form-item__content) {
  display: flex;
  flex: 1;
  align-items: stretch;
}
.description-item :deep(.el-textarea) {
  display: flex;
  flex: 1;
  flex-direction: column;
}
.description-item :deep(.el-textarea__inner) {
  flex: 1;
  height: 100%;
  min-height: 115px;
  resize: none;
}
.submit-button {
  width: 100%;
  height: 42px;
  margin-top: 8px;
  gap: 6px;
}
.upload-progress {
  display: grid;
  gap: 7px;
  margin: 14px 0 6px;
  color: var(--muted);
  font-size: 12px;
}

@media (max-width: 920px) {
  .upload-layout,
  .upload-layout.has-file {
    grid-template-columns: 1fr;
    grid-template-rows: auto;
  }
  .drop-zone,
  .preview-card,
  .checklist-panel,
  .form-panel,
  .upload-layout.has-file .form-panel {
    grid-column: 1;
    grid-row: auto;
    min-height: auto;
  }
  .check-grid { grid-template-columns: 1fr; }
}
</style>
