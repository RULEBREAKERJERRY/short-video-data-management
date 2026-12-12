<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { ElMessage } from 'element-plus'
import http, { dataOf, requestId } from '../../api/http'
import AppIcon, { type IconName } from '../../components/AppIcon.vue'
import CategoryDonutChart from '../../components/CategoryDonutChart.vue'
import EmptyState from '../../components/EmptyState.vue'
import PageHeader from '../../components/PageHeader.vue'
import TrendAreaChart from '../../components/TrendAreaChart.vue'
import UserAvatar from '../../components/UserAvatar.vue'
import VideoCover from '../../components/VideoCover.vue'
import { useAuthStore } from '../../stores/auth'
import type { DataRow } from '../../types'

const auth = useAuthStore()

const days = ref(7)
const loading = ref(false)
const recLoading = ref(false)
const followingBusyId = ref<number | null>(null)
const selectedCategory = ref<number | undefined>(undefined)
const selectedPerspectiveId = ref<number | undefined>(undefined)

const summary = ref<DataRow>({})
const dailyTrend = ref<DataRow[]>([])
const categoryShare = ref<DataRow[]>([])
const categoryTopVideos = ref<DataRow[]>([])
const loyalViewers = ref<DataRow[]>([])
const authorLeaderboard = ref<DataRow[]>([])

const sampleUsers = ref<DataRow[]>([])
const perspectiveUser = ref<DataRow | null>(null)
const secondDegree = ref<DataRow[]>([])
const commonFollows = ref<DataRow[]>([])

const get = (row: DataRow, camel: string, snake: string) => row[camel] ?? row[snake] ?? 0

const kpiCards = computed<{ label: string; value: string | number; sub: string; icon: IconName; tone: string }[]>(() => {
  const pub = Number(get(summary.value, 'publishedVideoCount', 'published_video_count'))
  const del = Number(get(summary.value, 'deletedVideoCount', 'deleted_video_count'))
  const plays = Number(get(summary.value, 'totalPlayCount', 'total_play_count'))
  const viewers = Number(get(summary.value, 'uniqueViewerCount', 'unique_viewer_count'))
  const likes = Number(get(summary.value, 'currentLikeCount', 'current_like_count'))
  const favs = Number(get(summary.value, 'currentFavoriteCount', 'current_favorite_count'))
  const shares = Number(get(summary.value, 'totalShareCount', 'total_share_count'))
  const comments = Number(get(summary.value, 'validCommentCount', 'valid_comment_count'))
  const follows = Number(get(summary.value, 'followRelationCount', 'follow_relation_count'))
  return [
    { label: '累计播放量', value: plays, sub: `观看人数 ${viewers} 人`, icon: 'eye', tone: 'coral' },
    { label: '公开作品总数', value: pub, sub: `已删除作品 ${del} 条`, icon: 'video', tone: 'blue' },
    { label: '当前获赞', value: likes, sub: `收藏 ${favs} · 转发 ${shares}`, icon: 'heart', tone: 'emerald' },
    { label: '评论总数', value: comments, sub: `关注关系 ${follows} 条`, icon: 'network', tone: 'violet' }
  ]
})

const filteredTopVideos = computed(() => {
  if (!selectedCategory.value) return categoryTopVideos.value.slice(0, 9)
  return categoryTopVideos.value.filter(
    v => Number(get(v, 'categoryId', 'category_id')) === selectedCategory.value
  )
})

const canDirectFollow = computed(() =>
  Boolean(auth.loggedIn && perspectiveUser.value && (perspectiveUser.value.isCurrentSessionUser ?? perspectiveUser.value.is_current_session_user))
)

async function loadOverview() {
  loading.value = true
  try {
    const res = dataOf<DataRow>(await http.get('/statistics/overview', { params: { days: days.value } }))
    summary.value = res.summary || {}
    dailyTrend.value = res.dailyTrend || []
    categoryShare.value = res.categoryShare || []
    categoryTopVideos.value = res.categoryTopVideos || []
    loyalViewers.value = res.loyalViewers || []
    authorLeaderboard.value = res.authorLeaderboard || []
  } finally {
    loading.value = false
  }
}

async function loadRecommendations(uid?: number) {
  recLoading.value = true
  try {
    const res = dataOf<DataRow>(
      await http.get('/statistics/recommendations', { params: { userId: uid } })
    )
    sampleUsers.value = res.sampleUsers || []
    perspectiveUser.value = res.perspectiveUser || null
    secondDegree.value = res.secondDegree || []
    commonFollows.value = res.commonFollows || []
    if (perspectiveUser.value) {
      selectedPerspectiveId.value = Number(perspectiveUser.value.id)
    }
  } finally {
    recLoading.value = false
  }
}

function switchDays(d: number) {
  days.value = d
  loadOverview()
}

function selectCategoryFromDonut(catId: number) {
  selectedCategory.value = selectedCategory.value === catId ? undefined : catId
}

function switchPerspective(uid: number) {
  selectedPerspectiveId.value = uid
  loadRecommendations(uid)
}

async function followRecommended(targetUserId: number, nickname: string) {
  if (!auth.loggedIn) {
    auth.openAuth('login')
    return
  }
  followingBusyId.value = targetUserId
  try {
    await http.post(`/follows/${targetUserId}`, null, {
      headers: { 'Idempotency-Key': requestId() }
    })
    ElMessage.success(`已关注 ${nickname}`)
    await Promise.all([loadRecommendations(selectedPerspectiveId.value), loadOverview()])
  } finally {
    followingBusyId.value = null
  }
}

onMounted(() => {
  loadOverview()
  loadRecommendations()
})
</script>

<template>
  <div class="page analytics-page">
    <PageHeader
      title="数据洞察"
      subtitle="查看播放趋势、热门作品和创作者推荐。" />

    <!-- Row 1: Core KPI Strip -->
    <div class="kpi-row">
      <div v-for="card in kpiCards" :key="card.label" class="kpi-box" :class="card.tone">
        <span class="kpi-icon"><AppIcon :name="card.icon" :size="19" /></span>
        <div class="kpi-meta">
          <span>{{ card.label }}</span>
          <b>{{ card.value }}</b>
          <small>{{ card.sub }}</small>
        </div>
      </div>
    </div>

    <!-- Row 2: Daily Play Trend + Category Share Donut -->
    <div v-loading="loading" class="charts-bento">
      <section class="panel chart-panel">
        <div class="panel-head">
          <div>
            <h2>每日播放量与观看人数</h2>
            <p>同一观众一天内多次观看，观看人数只计一次。</p>
          </div>
          <div class="range-pills" role="group" aria-label="趋势时间范围">
            <button type="button" :class="{ active: days === 7 }" @click="switchDays(7)">近 7 天</button>
            <button type="button" :class="{ active: days === 14 }" @click="switchDays(14)">近 14 天</button>
            <button type="button" :class="{ active: days === 30 }" @click="switchDays(30)">近 30 天</button>
          </div>
        </div>
        <div class="chart-body">
          <TrendAreaChart v-if="dailyTrend.length" :items="dailyTrend" />
          <EmptyState v-else icon="chart" title="暂无趋势数据" />
        </div>
      </section>

      <section class="panel chart-panel">
        <div class="panel-head">
          <div>
            <h2>8 大频道播放量占比分布</h2>
            <p>点击图表中的频道，可查看该频道的热门作品。</p>
          </div>
        </div>
        <div class="chart-body">
          <CategoryDonutChart
            v-if="categoryShare.length"
            :items="categoryShare"
            @select="selectCategoryFromDonut" />
          <EmptyState v-else icon="chart" title="暂无分类统计" />
        </div>
      </section>
    </div>

    <!-- Row 3: Recursive CTE Second-Degree Graph & Common Follows -->
    <section v-loading="recLoading" class="panel graph-section">
      <div class="graph-header">
        <div>
          <div class="title-inline">
            <h2>创作者推荐</h2>
          </div>
          <p>
            当前查看账号：
            <strong v-if="perspectiveUser">{{ perspectiveUser.nickname }} (@{{ perspectiveUser.username }})</strong>
          </p>
        </div>

        <div v-if="sampleUsers.length" class="perspective-bar">
          <span>切换查看账号</span>
          <button
            v-for="u in sampleUsers"
            :key="u.id"
            type="button"
            :class="{ active: selectedPerspectiveId === Number(u.id) }"
            @click="switchPerspective(Number(u.id))">
            {{ u.nickname }}
          </button>
        </div>
      </div>

      <div class="graph-columns">
        <!-- Second-Degree Follows -->
        <div class="graph-col">
          <div class="sub-head">
            <h3><AppIcon name="network" :size="16" />可能认识的创作者</h3>
            <span>由当前账号关注的人推荐。</span>
          </div>

          <div v-if="secondDegree.length" class="rec-cards">
            <article v-for="item in secondDegree" :key="get(item, 'userId', 'user_id')" class="rec-card">
              <router-link :to="`/users/${get(item, 'userId', 'user_id')}`">
                <UserAvatar :name="item.nickname" :size="44" />
              </router-link>

              <div class="rec-body">
                <div class="rec-name-line">
                  <router-link :to="`/users/${get(item, 'userId', 'user_id')}`" class="rec-name">
                    {{ item.nickname }}
                  </router-link>
                  <span class="path-badge">{{ get(item, 'reachPaths', 'reach_paths') }} 位已关注的创作者也关注了此人</span>
                </div>
                <p class="bridge-line">
                  经由 <b>{{ get(item, 'bridgeNames', 'bridge_names') }}</b> 关注 ·
                  {{ get(item, 'videoCount', 'video_count') }} 部作品 · {{ get(item, 'followerCount', 'follower_count') }} 粉丝
                </p>
              </div>

              <el-button
                v-if="canDirectFollow"
                size="small"
                type="primary"
                :loading="followingBusyId === Number(get(item, 'userId', 'user_id'))"
                @click="followRecommended(Number(get(item, 'userId', 'user_id')), item.nickname)">
                + 关注
              </el-button>
              <router-link v-else :to="`/users/${get(item, 'userId', 'user_id')}`" class="mini-visit">
                主页
              </router-link>
            </article>
          </div>
          <EmptyState
            v-else
            icon="users"
            title="暂无创作者推荐"
            description="可以在右上角切换账号，查看其他创作者的推荐。" />
        </div>

        <!-- Common Follows -->
        <div class="graph-col">
          <div class="sub-head">
            <h3><AppIcon name="users" :size="16" />品味相似的同好</h3>
            <span>与当前账号有共同关注的用户。</span>
          </div>

          <div v-if="commonFollows.length" class="rec-cards">
            <article v-for="item in commonFollows" :key="get(item, 'userId', 'user_id')" class="rec-card">
              <router-link :to="`/users/${get(item, 'userId', 'user_id')}`">
                <UserAvatar :name="item.nickname" :size="44" />
              </router-link>

              <div class="rec-body">
                <div class="rec-name-line">
                  <router-link :to="`/users/${get(item, 'userId', 'user_id')}`" class="rec-name">
                    {{ item.nickname }}
                  </router-link>
                  <span class="common-badge">共同关注 {{ get(item, 'commonCount', 'common_count') }} 人</span>
                </div>
                <p class="bridge-line">
                  共同关注了：<b>{{ get(item, 'commonTargets', 'common_targets') }}</b>
                </p>
              </div>

              <router-link :to="`/users/${get(item, 'userId', 'user_id')}`" class="mini-visit">
                查看
              </router-link>
            </article>
          </div>
          <EmptyState
            v-else
            icon="users"
            title="暂无共同关注同好"
            description="关注更多创作者后，系统将自动匹配拥有共同关注对象的同好。" />
        </div>
      </div>
    </section>

    <!-- Row 4: Category Top 3 Window Ranking (Full-Width Horizontal) -->
    <section class="panel top3-panel">
      <div class="panel-head">
        <div>
          <h2>各频道热门作品前三名</h2>
          <p>按播放量从高到低排列。</p>
        </div>
      </div>

      <div class="cat-filter-strip">
        <button
          type="button"
          :class="{ active: !selectedCategory }"
          @click="selectedCategory = undefined">
          全部频道
        </button>
        <button
          v-for="cat in categoryShare"
          :key="get(cat, 'categoryId', 'category_id')"
          type="button"
          :class="{ active: selectedCategory === Number(get(cat, 'categoryId', 'category_id')) }"
          @click="selectedCategory = Number(get(cat, 'categoryId', 'category_id'))">
          {{ get(cat, 'categoryName', 'category_name') }}
        </button>
      </div>

      <div v-if="filteredTopVideos.length" class="top3-grid">
        <router-link
          v-for="v in filteredTopVideos"
          :key="get(v, 'videoId', 'video_id')"
          :to="`/videos/${get(v, 'videoId', 'video_id')}`"
          class="top3-card">
          <div class="top3-thumb">
            <VideoCover :file-path="v.filePath ?? v.file_path" :cover-path="v.coverPath ?? v.cover_path" />
            <span class="medal" :class="`m-${get(v, 'rankInCategory', 'rank_in_category')}`">
              {{ get(v, 'categoryName', 'category_name') }} #{{ get(v, 'rankInCategory', 'rank_in_category') }}
            </span>
          </div>
          <div class="top3-info">
            <h4>{{ v.title }}</h4>
            <div class="top3-meta">
              <span>{{ get(v, 'authorName', 'author_name') }}</span>
              <b><AppIcon name="eye" :size="12" />{{ get(v, 'playCount', 'play_count') }}</b>
            </div>
          </div>
        </router-link>
      </div>
      <EmptyState v-else icon="video" title="该频道暂无公开作品" />
    </section>

    <!-- Row 5: Loyal Viewers & Author Leaderboard (Side-by-Side Vertical) -->
    <div class="leaderboards-grid">
      <section class="panel compact-panel">
        <div class="panel-head compact">
          <div>
            <h2>近 7 天高频活跃观众</h2>
            <p>至少在 3 个不同日期观看过视频，展示前 8 名。</p>
          </div>
        </div>
        <div v-if="loyalViewers.length" class="mini-rows">
          <router-link
            v-for="u in loyalViewers.slice(0, 8)"
            :key="get(u, 'userId', 'user_id')"
            :to="`/users/${get(u, 'userId', 'user_id')}`"
            class="mini-row">
            <UserAvatar :name="u.nickname" :size="30" />
            <div class="mini-row-main">
              <strong>{{ u.nickname }}</strong>
              <small>@{{ u.username }}</small>
            </div>
            <span class="days-pill">观看 {{ get(u, 'watchedDays', 'watched_days') }} 天 / {{ get(u, 'recentPlays', 'recent_plays') }} 次</span>
          </router-link>
        </div>
        <EmptyState v-else icon="clock" title="暂无连续活跃观众" />
      </section>

      <section class="panel compact-panel">
        <div class="panel-head compact">
          <div>
            <h2>创作者作品与播放量</h2>
            <p>包含已删除作品的历史数据，展示前 8 名。</p>
          </div>
        </div>
        <div class="mini-rows">
          <router-link
            v-for="a in authorLeaderboard.slice(0, 8)"
            :key="get(a, 'authorId', 'author_id')"
            :to="`/users/${get(a, 'authorId', 'author_id')}`"
            class="mini-row">
            <UserAvatar :name="a.nickname" :size="30" />
            <div class="mini-row-main">
              <strong>{{ a.nickname }}</strong>
              <small>
                公开 {{ get(a, 'publishedCount', 'published_count') }} 作
                <template v-if="Number(get(a, 'deletedCount', 'deleted_count')) > 0">
                  · 已删 {{ get(a, 'deletedCount', 'deleted_count') }} 作
                </template>
              </small>
            </div>
            <b class="play-num">{{ get(a, 'totalPlays', 'total_plays') }} 播</b>
          </router-link>
        </div>
      </section>
    </div>
  </div>
</template>

<style scoped>
.range-pills {
  display: inline-flex;
  flex: none;
  padding: 3px;
  border: 1px solid var(--line);
  border-radius: 999px;
  background: var(--surface-subtle);
}
.range-pills button {
  padding: 4px 10px;
  border: 0;
  border-radius: 999px;
  background: transparent;
  color: var(--muted);
  cursor: pointer;
  font-size: 12px;
  font-weight: 650;
  white-space: nowrap;
  transition: all 0.15s ease;
}
.range-pills button.active {
  background: var(--brand);
  color: var(--on-brand-fill);
  box-shadow: 0 4px 10px var(--brand-glow);
}

/* KPI Row */
.kpi-row {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 14px;
  margin-bottom: 18px;
}
.kpi-box {
  display: flex;
  align-items: flex-start;
  gap: 13px;
  padding: 18px;
  border: 1px solid var(--line);
  border-radius: var(--radius-card);
  background: var(--surface);
  box-shadow: var(--shadow-xs);
}
.kpi-icon {
  display: grid;
  width: 42px;
  height: 42px;
  flex: none;
  place-items: center;
  border-radius: 12px;
}
.kpi-box.coral .kpi-icon { background: var(--brand-soft); color: var(--brand-deep); }
.kpi-box.blue .kpi-icon { background: var(--accent-blue-soft); color: var(--accent-blue-text); }
.kpi-box.emerald .kpi-icon { background: var(--success-soft); color: var(--success-text); }
.kpi-box.violet .kpi-icon { background: var(--accent-violet-soft); color: var(--accent-violet-text); }
.kpi-meta span { display: block; color: var(--muted); font-size: 12px; font-weight: 600; }
.kpi-meta b {
  display: block;
  margin: 4px 0 3px;
  color: var(--text);
  font-size: 24px;
  font-weight: 750;
  line-height: 1.1;
  font-variant-numeric: tabular-nums;
}
.kpi-meta small { color: var(--muted-light); font-size: 11.5px; }

/* Charts Bento */
.charts-bento {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 18px;
  margin-bottom: 18px;
}
.chart-panel {
  display: flex;
  flex-direction: column;
  padding: 20px 22px;
}
.chart-body {
  flex: 1;
  display: flex;
  flex-direction: column;
  justify-content: center;
}

.panel-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 16px;
}
.panel-head.compact { margin-bottom: 12px; }
.panel-head h2 { margin: 0; font-size: 16.5px; font-weight: 750; }
.panel-head p { margin: 4px 0 0; color: var(--muted); font-size: 12px; line-height: 1.45; }
.panel-head code {
  padding: 1px 5px;
  border-radius: 4px;
  background: var(--surface-subtle);
  color: var(--text-secondary);
  font-size: 11px;
}

/* Social Graph Lab */
.graph-section {
  margin-bottom: 18px;
  padding: 20px 22px;
}
.graph-header {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: 14px;
  margin-bottom: 18px;
  padding-bottom: 16px;
  border-bottom: 1px solid var(--line);
}
.title-inline {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 9px;
}
.title-inline h2 { margin: 0; font-size: 17px; font-weight: 750; }
.graph-header p { margin: 6px 0 0; color: var(--muted); font-size: 12.5px; }
.graph-header strong { color: var(--brand-deep); }

.perspective-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
}
.perspective-bar > span { color: var(--muted); font-size: 12px; font-weight: 600; }
.perspective-bar button {
  padding: 4px 11px;
  border: 1px solid var(--line);
  border-radius: 999px;
  background: var(--surface-subtle);
  color: var(--text-secondary);
  cursor: pointer;
  font-size: 12px;
  font-weight: 600;
  transition: all 0.15s ease;
}
.perspective-bar button:hover { border-color: var(--brand); color: var(--brand-deep); }
.perspective-bar button.active {
  border-color: var(--brand);
  background: var(--brand);
  color: var(--on-brand-fill);
}

.graph-columns {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 18px;
}
.sub-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 12px;
}
.sub-head h3 {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  margin: 0;
  font-size: 14.5px;
  font-weight: 700;
}
.sub-head h3 :deep(svg) { color: var(--brand); }
.sub-head span { color: var(--muted-light); font-size: 11.5px; }

.rec-cards { display: grid; gap: 10px; }
.rec-card {
  display: grid;
  grid-template-columns: auto minmax(0, 1fr) auto;
  align-items: center;
  gap: 12px;
  padding: 12px 14px;
  border: 1px solid var(--line);
  border-radius: var(--radius-card);
  background: var(--surface-hover);
  transition: border-color 0.15s ease, background-color 0.15s ease;
}
.rec-card:hover {
  border-color: var(--brand-border);
  background: var(--surface);
}
.rec-body { min-width: 0; }
.rec-name-line {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 7px;
}
.rec-name {
  color: var(--text);
  font-size: 14px;
  font-weight: 700;
}
.rec-name:hover { color: var(--brand-deep); }
.path-badge {
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--brand-soft);
  color: var(--brand-deep);
  font-size: 11px;
  font-weight: 650;
}
.common-badge {
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--accent-blue-soft);
  color: var(--accent-blue-text);
  font-size: 11px;
  font-weight: 650;
}
.bridge-line {
  margin: 4px 0 0;
  color: var(--muted);
  font-size: 12px;
  line-height: 1.45;
}
.bridge-line b { color: var(--text-secondary); }
.mini-visit {
  padding: 5px 11px;
  border: 1px solid var(--line);
  border-radius: 8px;
  background: var(--surface);
  color: var(--text-secondary);
  font-size: 12px;
  font-weight: 600;
}
.mini-visit:hover { border-color: var(--brand); color: var(--brand-deep); }

/* Top 3 Horizontal Section */
.top3-panel {
  margin-bottom: 18px;
  padding: 20px 22px;
}

.cat-filter-strip {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin-bottom: 14px;
}
.cat-filter-strip button {
  padding: 5px 12px;
  border: 1px solid transparent;
  border-radius: 8px;
  background: var(--surface-subtle);
  color: var(--text-secondary);
  cursor: pointer;
  font-size: 12px;
  font-weight: 600;
}
.cat-filter-strip button.active {
  background: var(--brand);
  color: var(--on-brand-fill);
}

.top3-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 14px;
}
.top3-card {
  overflow: hidden;
  border: 1px solid var(--line);
  border-radius: 12px;
  background: var(--surface);
  transition: transform 0.16s ease, border-color 0.16s ease;
}
.top3-card:hover {
  transform: translateY(-3px);
  border-color: var(--brand);
}
.top3-thumb {
  position: relative;
  aspect-ratio: 16 / 9;
  background: var(--player);
}
.medal {
  position: absolute;
  top: 8px;
  left: 8px;
  padding: 2px 8px;
  border-radius: 999px;
  background: rgb(15 23 42 / 78%);
  color: #fff;
  font-size: 11px;
  font-weight: 700;
}
.medal.m-1 { background: var(--cta-bg); color: var(--on-brand-fill); }
.medal.m-2 { background: linear-gradient(135deg, #f59e0b, #d97706); }
.medal.m-3 {
  background: linear-gradient(
    135deg,
    var(--brand-complement),
    color-mix(in srgb, var(--brand-complement) 76%, #000)
  );
}

.top3-info { padding: 10px 12px; }
.top3-info h4 {
  margin: 0;
  font-size: 13.5px;
  font-weight: 650;
  line-height: 1.35;
  display: -webkit-box;
  overflow: hidden;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 1;
}
.top3-meta {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-top: 6px;
  color: var(--muted);
  font-size: 12px;
}
.top3-meta b {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  color: var(--brand-deep);
  font-variant-numeric: tabular-nums;
}

/* Side-by-Side Vertical Leaderboards */
.leaderboards-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 18px;
}
.compact-panel { padding: 20px 22px; }
.mini-rows { display: grid; gap: 8px; }
.mini-row {
  display: grid;
  grid-template-columns: auto minmax(0, 1fr) auto;
  align-items: center;
  gap: 10px;
  padding: 8px 10px;
  border-radius: 10px;
  background: var(--surface-subtle);
  transition: background-color 0.15s ease;
}
.mini-row:hover { background: var(--brand-soft); }
.mini-row-main { min-width: 0; }
.mini-row-main strong { display: block; font-size: 13px; font-weight: 650; }
.mini-row-main small { display: block; color: var(--muted); font-size: 11px; }
.days-pill {
  padding: 3px 8px;
  border-radius: 999px;
  background: var(--success-soft);
  color: var(--success-text);
  font-size: 11px;
  font-weight: 650;
}
.play-num {
  color: var(--text);
  font-size: 12.5px;
  font-variant-numeric: tabular-nums;
}

@media (max-width: 1120px) {
  .kpi-row { grid-template-columns: repeat(2, 1fr); }
  .charts-bento,
  .graph-columns,
  .leaderboards-grid { grid-template-columns: 1fr; }
}
@media (max-width: 900px) {
  .top3-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
}
@media (max-width: 600px) {
  .kpi-row,
  .top3-grid { grid-template-columns: 1fr; }
}
</style>
