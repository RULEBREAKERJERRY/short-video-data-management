<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { ElMessage } from 'element-plus'
import http, { dataOf, requestId } from '../../api/http'
import AppIcon, { type IconName } from '../../components/AppIcon.vue'
import EmptyState from '../../components/EmptyState.vue'
import ProfileEditDialog from '../../components/ProfileEditDialog.vue'
import UserAvatar from '../../components/UserAvatar.vue'
import VideoCard from '../../components/VideoCard.vue'
import profileBanner from '../../assets/profile-waterfront-banner.webp'
import { useAuthStore } from '../../stores/auth'
import type { DataRow, PageResult } from '../../types'

const route = useRoute()
const auth = useAuthStore()

const profile = ref<DataRow>({})
const stats = ref<DataRow>({})
const videos = ref<DataRow[]>([])
const followingList = ref<DataRow[]>([])
const followerList = ref<DataRow[]>([])
const activeTab = ref('works')
const isFollowing = ref(false)
const followBusy = ref(false)
const editDialogOpen = ref(false)

function onProfileSaved(payload: { nickname: string; bio: string }) {
  profile.value = {
    ...profile.value,
    nickname: payload.nickname,
    bio: payload.bio
  }
}

const userId = computed(() => Number(route.params.id))
const isSelf = computed(() => auth.user?.userId === userId.value)
const value = (row: DataRow, camel: string, snake: string) => row[camel] ?? row[snake] ?? 0
const fmt = (t?: string) => (t ? String(t).replace('T', ' ').slice(0, 16) : '')
const profileName = computed(() => String(profile.value.nickname || '?'))
const profileBio = computed(() => profile.value.bio || '这位创作者还没有填写个人简介。')

const statCards = computed<{ key: string; label: string; count: number; icon: IconName; tone: string; tab?: 'followers' | 'following' }[]>(() => [
  { key: 'followers', label: '粉丝数', count: Number(value(stats.value, 'followerCount', 'follower_count')), icon: 'users', tone: 'coral', tab: 'followers' },
  { key: 'following', label: '关注数', count: Number(value(stats.value, 'followingCount', 'following_count')), icon: 'user', tone: 'blue', tab: 'following' },
  { key: 'likes', label: '作品获赞', count: Number(value(stats.value, 'receivedLikeCount', 'received_like_count')), icon: 'heart', tone: 'rose' },
  { key: 'plays', label: '作品播放量', count: Number(value(stats.value, 'receivedPlayCount', 'received_play_count')), icon: 'eye', tone: 'emerald' },
  { key: 'favorites', label: '作品被收藏', count: Number(value(stats.value, 'receivedFavoriteCount', 'received_favorite_count')), icon: 'star', tone: 'amber' },
  { key: 'shares', label: '作品被转发', count: Number(value(stats.value, 'receivedShareCount', 'received_share_count')), icon: 'share', tone: 'violet' },
  { key: 'comments', label: '收到评论', count: Number(value(stats.value, 'receivedCommentCount', 'received_comment_count')), icon: 'comment', tone: 'cyan' }
])

const loaded = { following: false, followers: false }

async function loadRelations(which: 'following' | 'followers') {
  if (loaded[which]) return
  loaded[which] = true
  const rows = dataOf<DataRow[]>(await http.get(`/users/${userId.value}/${which}`))
  if (which === 'following') followingList.value = rows
  else followerList.value = rows
}

function onTabChange(name: string | number) {
  if (name === 'following' || name === 'followers') loadRelations(name)
}

function jumpTab(tab?: 'followers' | 'following') {
  if (!tab) return
  activeTab.value = tab
  loadRelations(tab)
}

async function load() {
  loaded.following = false
  loaded.followers = false
  followingList.value = []
  followerList.value = []
  activeTab.value = 'works'

  profile.value = dataOf(await http.get(`/users/${userId.value}`))
  stats.value = dataOf(await http.get(`/users/${userId.value}/statistics`))
  videos.value = dataOf<PageResult<DataRow>>(
    await http.get('/videos', { params: { authorId: userId.value, size: 50 } })
  ).items

  isFollowing.value = false
  if (auth.loggedIn && !isSelf.value) {
    const state = dataOf<{ following: boolean }>(await http.get(`/follows/${userId.value}/state`))
    isFollowing.value = state.following
  }
}

async function toggleFollow() {
  if (!auth.loggedIn) {
    auth.openAuth('login')
    return
  }
  followBusy.value = true
  try {
    const config = { headers: { 'Idempotency-Key': requestId() } }
    if (isFollowing.value) await http.delete(`/follows/${userId.value}`, config)
    else await http.post(`/follows/${userId.value}`, null, config)
    isFollowing.value = !isFollowing.value
    stats.value = dataOf(await http.get(`/users/${userId.value}/statistics`))
    if (loaded.followers) {
      followerList.value = dataOf<DataRow[]>(await http.get(`/users/${userId.value}/followers`))
    }
    ElMessage.success(isFollowing.value ? '已关注' : '已取消关注')
  } finally {
    followBusy.value = false
  }
}

onMounted(load)
watch(() => route.params.id, load)
watch(() => auth.user?.userId, uid => {
  if (uid) load()
})
</script>

<template>
  <div class="page profile-page">
    <!-- teriteri-client Creator Space Header -->
    <section class="space-banner-card">
      <div class="banner-cover" aria-hidden="true">
        <img class="banner-image" :src="profileBanner" alt="" />
      </div>

      <div class="space-body">
        <div class="avatar-ring">
          <UserAvatar :name="profileName" :size="84" />
        </div>

        <div class="hero-main">
          <div class="name-row">
            <h1>{{ profile.nickname }}</h1>
            <span class="handle-chip">@{{ profile.username }}</span>
            <span v-if="profile.role === 'ADMIN'" class="admin-chip">平台管理员</span>
          </div>
          <p>{{ profileBio }}</p>
        </div>

        <div class="hero-actions">
          <el-button
            v-if="auth.loggedIn && !isSelf"
            :type="isFollowing ? 'default' : 'primary'"
            :loading="followBusy"
            @click="toggleFollow">
            <AppIcon v-if="!isFollowing" name="plus" :size="15" />
            {{ isFollowing ? '已关注' : '关注 TA' }}
          </el-button>
          <el-button v-else-if="isSelf" @click="editDialogOpen = true">编辑资料</el-button>
        </div>
      </div>
    </section>

    <!-- art-design-pro KPI Cards -->
    <div class="stats-grid" aria-label="用户统计">
      <component
        :is="item.tab ? 'button' : 'div'"
        v-for="item in statCards"
        :key="item.key"
        :type="item.tab ? 'button' : undefined"
        class="kpi-card"
        :class="[item.tone, { clickable: Boolean(item.tab) }]"
        @click="jumpTab(item.tab)">
        <span class="kpi-badge"><AppIcon :name="item.icon" :size="24" /></span>
        <div class="kpi-text">
          <b>{{ item.count }}</b>
          <span>{{ item.label }}</span>
        </div>
      </component>
    </div>

    <!-- Content Tabs -->
    <section class="panel space-tabs-panel">
      <el-tabs v-model="activeTab" class="profile-tabs" @tab-change="onTabChange">
        <el-tab-pane :label="`公开作品 (${videos.length})`" name="works">
          <div v-if="videos.length" class="video-grid">
            <VideoCard v-for="video in videos" :key="video.id" :video="video" :show-author="false" />
          </div>
          <EmptyState v-else icon="video" title="暂无公开作品" />
        </el-tab-pane>

        <el-tab-pane :label="`关注 (${value(stats, 'followingCount', 'following_count')})`" name="following">
          <div v-if="followingList.length" class="user-list">
            <router-link v-for="user in followingList" :key="user.id" :to="`/users/${user.id}`" class="user-row">
              <UserAvatar :name="user.nickname" :size="46" />
              <div class="user-info">
                <div class="user-title">
                  <strong :title="user.nickname">{{ user.nickname }}</strong>
                  <span :title="`@${user.username}`">@{{ user.username }}</span>
                </div>
                <p :title="user.bio || ''">{{ user.bio || '这个人还没有填写简介。' }}</p>
              </div>
              <time>关注于 {{ fmt(user.followedAt || user.followed_at) }}</time>
            </router-link>
          </div>
          <EmptyState v-else icon="users" title="还没有关注任何人" />
        </el-tab-pane>

        <el-tab-pane :label="`粉丝 (${value(stats, 'followerCount', 'follower_count')})`" name="followers">
          <div v-if="followerList.length" class="user-list">
            <router-link v-for="user in followerList" :key="user.id" :to="`/users/${user.id}`" class="user-row">
              <UserAvatar :name="user.nickname" :size="46" />
              <div class="user-info">
                <div class="user-title">
                  <strong :title="user.nickname">{{ user.nickname }}</strong>
                  <span :title="`@${user.username}`">@{{ user.username }}</span>
                </div>
                <p :title="user.bio || ''">{{ user.bio || '这个人还没有填写简介。' }}</p>
              </div>
              <time>关注于 {{ fmt(user.followedAt || user.followed_at) }}</time>
            </router-link>
          </div>
          <EmptyState v-else icon="users" title="还没有粉丝" />
        </el-tab-pane>
      </el-tabs>
    </section>

    <ProfileEditDialog
      v-model="editDialogOpen"
      :profile="profile"
      @saved="onProfileSaved" />
  </div>
</template>

<style scoped>
.space-banner-card {
  overflow: hidden;
  border: 1px solid var(--line);
  border-radius: var(--radius-panel);
  background: var(--surface);
  box-shadow: var(--shadow-panel);
}

.banner-cover {
  position: relative;
  height: clamp(128px, 11.6vw, 160px);
  overflow: hidden;
  background: linear-gradient(125deg, #6b72a8 0%, #c988a5 55%, #8489c5 100%);
}
.banner-image {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center;
  transition: filter 0.2s ease;
}
:global(html.dark) .banner-image {
  filter: brightness(0.86) saturate(0.95);
}

.space-body {
  display: grid;
  grid-template-columns: auto minmax(0, 1fr) auto;
  gap: 20px;
  align-items: center;
  padding: 0 28px 24px;
}
.avatar-ring {
  position: relative;
  z-index: 1;
  margin-top: -34px;
  padding: 4px;
  border-radius: 50%;
  background: var(--surface);
  box-shadow: 0 8px 20px rgb(15 23 42 / 12%);
}

.hero-main {
  min-width: 0;
  padding-top: 14px;
}
.name-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 9px;
}
h1 {
  margin: 0;
  color: var(--text);
  font-size: clamp(22px, 2.5vw, 28px);
  font-weight: 750;
  letter-spacing: -0.025em;
}
.handle-chip {
  padding: 2px 9px;
  border-radius: 999px;
  background: var(--surface-subtle);
  color: var(--muted);
  font-size: 12.5px;
  font-weight: 500;
}
.admin-chip {
  padding: 2px 9px;
  border-radius: 999px;
  background: var(--brand-soft);
  color: var(--brand-deep);
  font-size: 12px;
  font-weight: 650;
}
.hero-main p {
  max-width: 680px;
  margin: 8px 0 0;
  color: var(--text-secondary);
  font-size: 13.5px;
  line-height: 1.6;
  overflow-wrap: anywhere;
}
.hero-actions { padding-top: 14px; }

/* KPI Strip */
.stats-grid {
  display: grid;
  grid-template-columns: repeat(7, minmax(0, 1fr));
  gap: 12px;
  margin: 16px 0 20px;
}
.kpi-card {
  display: flex;
  min-width: 0;
  align-items: center;
  gap: 11px;
  padding: 14px 13px;
  border: 1px solid var(--line);
  border-radius: var(--radius-card);
  background: var(--surface);
  box-shadow: var(--shadow-xs);
  text-align: left;
  transition: transform 0.16s ease, border-color 0.16s ease, box-shadow 0.16s ease;
}
button.kpi-card { cursor: pointer; }
.kpi-card.clickable:hover {
  transform: translateY(-2px);
  border-color: var(--brand);
  box-shadow: var(--shadow-panel);
}
.kpi-badge {
  display: grid;
  width: 36px;
  height: 36px;
  flex: none;
  place-items: center;
  border-radius: 10px;
}
.kpi-card.coral .kpi-badge,
.kpi-card.rose .kpi-badge { background: var(--brand-soft); color: var(--brand-deep); }
.kpi-card.blue .kpi-badge,
.kpi-card.cyan .kpi-badge { background: var(--accent-blue-soft); color: var(--accent-blue-text); }
.kpi-card.emerald .kpi-badge { background: var(--success-soft); color: var(--success-text); }
.kpi-card.amber .kpi-badge { background: var(--warning-soft); color: var(--warning-text); }
.kpi-card.violet .kpi-badge { background: var(--accent-violet-soft); color: var(--accent-violet-text); }

.kpi-text { min-width: 0; }
.kpi-text b {
  display: block;
  color: var(--text);
  font-size: 19px;
  font-weight: 750;
  line-height: 1.15;
  font-variant-numeric: tabular-nums;
}
.kpi-text span {
  display: block;
  margin-top: 3px;
  color: var(--muted);
  font-size: 11.5px;
  white-space: nowrap;
}

.space-tabs-panel { padding: 18px 22px 26px; }
.profile-tabs :deep(.el-tabs__content) { padding-top: 10px; }

.user-list {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(360px, 100%), 1fr));
  gap: 12px;
}
.user-row {
  display: grid;
  grid-template-columns: auto minmax(0, 1fr) auto;
  gap: 12px;
  align-items: center;
  padding: 14px 16px;
  border: 1px solid var(--line);
  border-radius: var(--radius-card);
  background: var(--surface-hover);
  transition: border-color 0.16s ease, background-color 0.16s ease, transform 0.16s ease;
}
.user-row:hover {
  transform: translateY(-2px);
  border-color: var(--brand);
  background: var(--surface);
}
.user-info { min-width: 0; }
.user-title {
  display: flex;
  min-width: 0;
  align-items: baseline;
  gap: 7px;
}
.user-title strong {
  flex: 0 1 auto;
  min-width: 0;
  overflow: hidden;
  color: var(--text);
  font-size: 14px;
  font-weight: 650;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.user-title span {
  flex: 0 2 auto;
  min-width: 0;
  overflow: hidden;
  color: var(--muted);
  font-size: 12px;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.user-info p {
  overflow: hidden;
  margin: 4px 0 0;
  color: var(--muted);
  font-size: 12.5px;
  text-overflow: ellipsis;
  white-space: nowrap;
}
time { color: var(--muted-light); font-size: 11.5px; white-space: nowrap; }

@media (max-width: 1180px) {
  .stats-grid { grid-template-columns: repeat(4, 1fr); }
}
@media (max-width: 680px) {
  .space-body { grid-template-columns: auto 1fr; padding: 0 18px 20px; }
  .hero-actions { grid-column: 1 / -1; padding-top: 0; }
  .stats-grid { grid-template-columns: repeat(2, 1fr); }
  .user-row { grid-template-columns: auto 1fr; }
  .user-row time { grid-column: 2; }
}
</style>
