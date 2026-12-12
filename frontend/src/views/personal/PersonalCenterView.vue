<script setup lang="ts">
import { computed, nextTick, onMounted, ref } from 'vue'
import http, { dataOf } from '../../api/http'
import AppIcon, { type IconName } from '../../components/AppIcon.vue'
import EmptyState from '../../components/EmptyState.vue'
import PageHeader from '../../components/PageHeader.vue'
import { useAuthStore } from '../../stores/auth'
import type { DataRow, PageResult } from '../../types'

const auth = useAuthStore()

const active = ref('history')
const rows = ref<DataRow[]>([])
const total = ref(0)
const page = ref(1)
const size = ref(20)
const tabLoading = ref(false)
let tabRequest = 0
const stats = ref<DataRow>({})
const historyStart = ref('')
const historyEnd = ref('')

const get = (o: DataRow, c: string, s: string) => o[c] ?? o[s] ?? 0

const activeMetrics = computed<{ label: string; count: number; icon: IconName; tone: string; tab: string }[]>(() => [
  { label: '累计观看', count: Number(get(stats.value, 'activePlayCount', 'active_play_count')), icon: 'eye', tone: 'emerald', tab: 'history' },
  { label: '当前点赞', count: Number(get(stats.value, 'activeLikeCount', 'active_like_count')), icon: 'heart', tone: 'coral', tab: 'likes' },
  { label: '当前收藏', count: Number(get(stats.value, 'activeFavoriteCount', 'active_favorite_count')), icon: 'star', tone: 'amber', tab: 'favorites' },
  { label: '累计转发', count: Number(get(stats.value, 'activeShareCount', 'active_share_count')), icon: 'share', tone: 'blue', tab: 'shares' },
  { label: '有效评论', count: Number(get(stats.value, 'activeCommentCount', 'active_comment_count')), icon: 'comment', tone: 'violet', tab: 'comments' }
])

const labels: Record<string, string> = {
  PLAY: '播放', LIKE: '点赞', UNLIKE: '取消点赞', FAVORITE: '收藏', UNFAVORITE: '取消收藏',
  SHARE: '转发', COMMENT: '评论', COMMENT_DELETE: '删除评论', COMMENT_DELETED: '删除评论', FOLLOW: '关注', UNFOLLOW: '取消关注',
  history: '观看历史', likes: '当前点赞作品', favorites: '当前收藏作品', shares: '转发记录', comments: '评论记录'
}

const rowType = (row: DataRow) => row.behaviorType || row.behavior_type || (active.value === 'history' ? 'PLAY' : active.value.toUpperCase().replace(/S$/, ''))
const rowTone = (row: DataRow) => {
  const t = rowType(row)
  if (['UNLIKE', 'UNFAVORITE', 'COMMENT_DELETE', 'COMMENT_DELETED', 'UNFOLLOW'].includes(t)) return 'muted'
  if (t === 'PLAY') return 'emerald'
  if (['FAVORITE'].includes(t)) return 'amber'
  if (['SHARE', 'FOLLOW'].includes(t)) return 'blue'
  return 'coral'
}
const rowTitle = (row: DataRow) => row.videoTitle || row.video_title || row.title || row.targetName || row.target_name || '—'
const rowVideoId = (row: DataRow) => row.videoId || row.video_id || row.id
const rowVideoLink = (row: DataRow) => `/videos/${rowVideoId(row)}`
const rowAuthor = (row: DataRow) => row.authorName || row.author_name || row.targetName || row.target_name || '—'
const rowTime = (row: DataRow) => row.occurredAt || row.occurred_at || row.startedAt || row.started_at || row.likedAt || row.liked_at || row.favoritedAt || row.favorited_at || row.sharedAt || row.shared_at || row.createdAt || row.created_at
const rowDetail = (row: DataRow) => row.detail || row.content || ''
const fmt = (time?: string) => time ? String(time).replace('T', ' ').slice(0, 16) : '—'
const rowKey = (row: DataRow, idx?: number) =>
  `${rowType(row)}-${row.id ?? ''}-${rowVideoId(row) ?? ''}-${rowTime(row) ?? idx ?? ''}`

function buildTabQuery(requestedPage: number) {
  let url = '/me/behaviors'
  const params: DataRow = { page: requestedPage, size: size.value }
  if (active.value === 'history') {
    url = '/me/history'
    params.includeTotal = true
    params.start = historyStart.value || undefined
    params.end = historyEnd.value || undefined
  } else if (active.value === 'likes') {
    url = '/me/likes'
  } else if (active.value === 'favorites') {
    url = '/me/favorites'
  } else if (active.value === 'shares') {
    params.type = 'SHARE'
  } else if (active.value === 'comments') {
    params.type = 'COMMENT'
  }
  return { url, params }
}

async function loadTab() {
  const request = ++tabRequest
  tabLoading.value = true
  try {
    const { url, params } = buildTabQuery(page.value)
    const data = dataOf<DataRow[] | PageResult<DataRow>>(await http.get(url, { params }))
    if (request !== tabRequest) return
    if (Array.isArray(data)) {
      total.value = data.length
      const startIdx = (page.value - 1) * size.value
      rows.value = data.slice(startIdx, startIdx + size.value)
    } else {
      rows.value = data.items
      total.value = data.total
    }
  } finally {
    if (request === tabRequest) tabLoading.value = false
  }
}

function searchTab() {
  page.value = 1
  loadTab()
}

function switchMetricTab(tab: string) {
  active.value = tab
  searchTab()
}

function scrollToTop() {
  window.scrollTo({ top: 0, behavior: 'smooth' })
}

async function onPageChange() {
  await loadTab()
  await nextTick()
  scrollToTop()
}

async function onSizeChange() {
  page.value = 1
  await loadTab()
  await nextTick()
  scrollToTop()
}

onMounted(async () => {
  stats.value = dataOf(await http.get(`/users/${auth.user!.userId}/statistics`))
  await loadTab()
})
</script>

<template>
  <div class="page center-page">
    <PageHeader title="个人中心" badge="Account & Activity" subtitle="查看观看和互动记录。">
      <router-link to="/behaviors">
        <el-button>完整行为检索</el-button>
      </router-link>
      <router-link v-if="auth.user" :to="`/users/${auth.user.userId}`">
        <el-button>查看我的公开主页</el-button>
      </router-link>
    </PageHeader>

    <div class="summary-strip">
      <button
        v-for="item in activeMetrics"
        :key="item.tab"
        type="button"
        class="metric-card"
        :class="[item.tone, { selected: active === item.tab }]"
        @click="switchMetricTab(item.tab)">
        <span class="metric-icon"><AppIcon :name="item.icon" :size="24" /></span>
        <div>
          <b>{{ item.count }}</b>
          <span class="metric-label">{{ item.label }}</span>
        </div>
      </button>
    </div>

    <section class="panel activity-panel">
      <div class="panel-heading">
        <div>
          <h2>主动行为明细</h2>
          <span>{{ labels[active] }} · 共 {{ total }} 条</span>
        </div>
        <div v-if="active === 'history'" class="history-filters">
          <el-date-picker v-model="historyStart" value-format="YYYY-MM-DDTHH:mm:ss" type="datetime" placeholder="开始时间" />
          <el-date-picker v-model="historyEnd" value-format="YYYY-MM-DDTHH:mm:ss" type="datetime" placeholder="结束时间" />
          <el-button type="primary" plain @click="searchTab()">筛选</el-button>
        </div>
      </div>

      <el-tabs v-model="active" @tab-change="searchTab()">
        <el-tab-pane label="观看历史" name="history" />
        <el-tab-pane label="当前点赞" name="likes" />
        <el-tab-pane label="当前收藏" name="favorites" />
        <el-tab-pane label="转发记录" name="shares" />
        <el-tab-pane label="评论记录" name="comments" />
      </el-tabs>

      <div v-loading="tabLoading" class="activity-list-wrap">
        <div v-if="rows.length" class="activity-list">
          <article v-for="(row, index) in rows" :key="rowKey(row, index)" class="activity-row">
            <span class="type-pill" :class="rowTone(row)">{{ labels[rowType(row)] || rowType(row) }}</span>
            <div class="activity-main">
              <router-link v-if="rowVideoId(row)" :to="rowVideoLink(row)">{{ rowTitle(row) }}</router-link>
              <span v-else>{{ rowTitle(row) }}</span>
              <p v-if="rowDetail(row)">{{ rowDetail(row) }}</p>
              <small>创作者：{{ rowAuthor(row) }}</small>
            </div>
            <time>{{ fmt(rowTime(row)) }}</time>
          </article>
        </div>

        <EmptyState
          v-else-if="!tabLoading"
          icon="activity"
          title="暂无记录"
          description="当前筛选条件下还没有可展示的行为记录。" />
      </div>

      <el-pagination
        v-if="total > 0"
        background
        layout="total, sizes, prev, pager, next, jumper"
        :page-sizes="[10, 20, 50, 100]"
        :total="total"
        v-model:current-page="page"
        v-model:page-size="size"
        @current-change="onPageChange"
        @size-change="onSizeChange" />
    </section>
  </div>
</template>

<style scoped>
.summary-strip {
  display: grid;
  grid-template-columns: repeat(5, minmax(0, 1fr));
  gap: 12px;
  margin-bottom: 18px;
}
.metric-card {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 15px 16px;
  border: 1px solid var(--line);
  border-radius: var(--radius-card);
  background: var(--surface);
  box-shadow: var(--shadow-xs);
  cursor: pointer;
  text-align: left;
  transition: transform 0.16s ease, border-color 0.16s ease, box-shadow 0.16s ease;
}
.metric-card:hover,
.metric-card.selected {
  transform: translateY(-2px);
  border-color: var(--brand);
  box-shadow: var(--shadow-panel);
}
.metric-icon {
  display: grid;
  width: 40px;
  height: 40px;
  flex: none;
  place-items: center;
  border-radius: 11px;
}
.metric-card.emerald .metric-icon { background: var(--success-soft); color: var(--success-text); }
.metric-card.coral .metric-icon { background: var(--brand-soft); color: var(--brand-deep); }
.metric-card.amber .metric-icon { background: var(--warning-soft); color: var(--warning-text); }
.metric-card.blue .metric-icon { background: var(--accent-blue-soft); color: var(--accent-blue-text); }
.metric-card.violet .metric-icon { background: var(--accent-violet-soft); color: var(--accent-violet-text); }
.metric-card b {
  display: block;
  color: var(--text);
  font-size: 21px;
  font-weight: 750;
  line-height: 1.1;
  font-variant-numeric: tabular-nums;
}
.metric-label {
  display: block;
  margin-top: 3px;
  color: var(--muted);
  font-size: 12px;
}

.panel-heading {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
  margin-bottom: 14px;
}
.panel-heading h2 { margin: 0; font-size: 17px; font-weight: 700; }
.panel-heading span { display: block; margin-top: 4px; color: var(--muted); font-size: 12px; }
.history-filters {
  display: grid;
  grid-template-columns: 165px 165px auto;
  gap: 8px;
}

.activity-list-wrap { min-height: 120px; }
.activity-list { display: flex; flex-direction: column; }
.activity-row {
  display: grid;
  grid-template-columns: 88px minmax(0, 1fr) auto;
  gap: 12px;
  align-items: start;
  padding: 14px 4px;
}
.activity-row + .activity-row {
  border-top: 1px solid var(--line);
}
.type-pill {
  display: inline-flex;
  width: max-content;
  align-items: center;
  justify-content: center;
  padding: 3px 9px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 650;
  white-space: nowrap;
}
.type-pill.coral { background: var(--brand-soft); color: var(--brand-deep); }
.type-pill.emerald { background: var(--success-soft); color: var(--success-text); }
.type-pill.amber { background: var(--warning-soft); color: var(--warning-text); }
.type-pill.blue { background: var(--accent-blue-soft); color: var(--accent-blue-text); }
.type-pill.muted { background: var(--surface-subtle); color: var(--muted); }

.activity-main { min-width: 0; }
.activity-main a {
  color: var(--text);
  font-size: 14px;
  font-weight: 650;
}
.activity-main a:hover { color: var(--brand-deep); }
.activity-main p {
  margin: 5px 0 0;
  padding: 7px 10px;
  border-radius: 8px;
  background: var(--surface-subtle);
  color: var(--text-secondary);
  font-size: 13px;
  line-height: 1.55;
}
.activity-main small { display: block; margin-top: 5px; color: var(--muted); font-size: 12px; }
time { color: var(--muted-light); font-size: 12px; white-space: nowrap; font-variant-numeric: tabular-nums; }
.el-pagination { margin-top: 20px; }

@media (max-width: 1060px) {
  .summary-strip { grid-template-columns: repeat(3, 1fr); }
}
@media (max-width: 680px) {
  .summary-strip { grid-template-columns: repeat(2, 1fr); }
  .history-filters { grid-template-columns: 1fr; width: 100%; }
  .activity-row { grid-template-columns: 1fr; gap: 6px; }
}
</style>
