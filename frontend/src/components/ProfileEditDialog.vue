<script setup lang="ts">
import { computed, onBeforeUnmount, reactive, ref, watch } from 'vue'
import { ElMessage } from 'element-plus'
import http from '../api/http'
import { useAuthStore } from '../stores/auth'
import type { DataRow } from '../types'
import UserAvatar from './UserAvatar.vue'

const props = defineProps<{
  modelValue: boolean
  profile: DataRow
}>()

const emit = defineEmits<{
  (e: 'update:modelValue', value: boolean): void
  (e: 'saved', payload: { nickname: string; bio: string }): void
}>()

const auth = useAuthStore()
const saving = ref(false)
const form = reactive({
  nickname: '',
  bio: ''
})

const displayName = computed(() => form.nickname.trim() || String(props.profile.username || auth.user?.nickname || '?'))

function close() {
  if (saving.value) return
  emit('update:modelValue', false)
}

function onKeydown(event: KeyboardEvent) {
  if (event.key === 'Escape' && props.modelValue) {
    close()
  }
}

watch(
  () => props.modelValue,
  visible => {
    if (visible) {
      form.nickname = String(props.profile.nickname || '')
      form.bio = String(props.profile.bio || '')
      window.addEventListener('keydown', onKeydown)
    } else {
      window.removeEventListener('keydown', onKeydown)
    }
  },
  { immediate: true }
)

onBeforeUnmount(() => {
  window.removeEventListener('keydown', onKeydown)
})

async function saveProfile() {
  const nickname = form.nickname.trim()
  if (!nickname) {
    ElMessage.warning('请输入公开昵称')
    return
  }
  const bio = form.bio.trim()
  saving.value = true
  try {
    await http.put('/me/profile', { nickname, bio })
    if (auth.user) {
      auth.user.nickname = nickname
      localStorage.setItem('user', JSON.stringify(auth.user))
    }
    ElMessage.success('个人资料已保存')
    emit('saved', { nickname, bio })
    emit('update:modelValue', false)
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <Teleport to="body">
    <Transition name="profile-modal">
      <div
        v-if="modelValue"
        class="profile-modal-mask"
        @mousedown.self="close">
        <section class="edit-card" role="dialog" aria-modal="true" aria-label="编辑资料">
          <div class="edit-card-head">
            <UserAvatar :name="displayName" :size="56" />
            <div class="edit-identity">
              <div class="edit-name-row">
                <h2>{{ displayName }}</h2>
                <span v-if="profile.role === 'ADMIN'" class="role-badge">平台管理员</span>
              </div>
              <p v-if="profile.username">@{{ profile.username }}</p>
            </div>
          </div>

          <el-form label-position="top" class="edit-form" @submit.prevent="saveProfile">
            <el-form-item label="公开昵称">
              <el-input
                v-model="form.nickname"
                maxlength="50"
                placeholder="请输入公开昵称"
                clearable />
            </el-form-item>

            <el-form-item label="个人简介">
              <el-input
                v-model="form.bio"
                type="textarea"
                :rows="4"
                maxlength="255"
                show-word-limit
                placeholder="写一句简短的介绍，让观众更了解你" />
            </el-form-item>

            <div class="edit-actions">
              <el-button @click="close">取消</el-button>
              <el-button type="primary" :loading="saving" @click="saveProfile">
                保存资料修改
              </el-button>
            </div>
          </el-form>
        </section>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
.profile-modal-mask {
  position: fixed;
  inset: 0;
  z-index: 2000;
  display: grid;
  place-items: center;
  padding: 20px;
  background: rgb(0 0 0 / 50%);
}

.edit-card {
  width: min(380px, 100%);
  padding: 24px 24px 22px;
  border: 1px solid var(--line);
  border-radius: 16px;
  background: var(--surface);
  box-shadow: var(--shadow-card);
}

.edit-card-head {
  display: flex;
  align-items: center;
  gap: 14px;
  margin-bottom: 22px;
  padding-bottom: 18px;
  border-bottom: 1px solid var(--line);
}

.edit-identity {
  min-width: 0;
}

.edit-name-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}

.edit-name-row h2 {
  margin: 0;
  color: var(--text);
  font-size: 20px;
  font-weight: 750;
  line-height: 1.25;
  overflow-wrap: anywhere;
}

.role-badge {
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--brand-soft);
  color: var(--brand-deep);
  font-size: 11px;
  font-weight: 650;
}

.edit-identity p {
  margin: 4px 0 0;
  color: var(--muted);
  font-size: 12.5px;
}

.edit-form :deep(.el-form-item__label) {
  color: var(--text-secondary);
  font-weight: 600;
}

.edit-actions {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 10px;
  margin-top: 22px;
}

.edit-actions :deep(.el-button) {
  height: 40px;
  margin: 0;
  border-radius: 10px;
  font-weight: 650;
}

.profile-modal-enter-active,
.profile-modal-leave-active {
  transition: opacity 0.18s ease;
}
.profile-modal-enter-active .edit-card,
.profile-modal-leave-active .edit-card {
  transition: transform 0.18s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.18s ease;
}
.profile-modal-enter-from,
.profile-modal-leave-to {
  opacity: 0;
}
.profile-modal-enter-from .edit-card,
.profile-modal-leave-to .edit-card {
  transform: scale(0.96);
  opacity: 0;
}

@media (max-width: 560px) {
  .edit-card {
    padding: 22px 20px;
  }
  .edit-actions {
    grid-template-columns: 1fr;
  }
}
</style>
