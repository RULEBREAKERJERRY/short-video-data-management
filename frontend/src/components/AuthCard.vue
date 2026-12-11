<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import http, { dataOf } from '../api/http'
import mascotLeftClosed from '../assets/mascots/mascot-left-closed.png'
import mascotLeftOpen from '../assets/mascots/mascot-left-open.png'
import mascotRightClosed from '../assets/mascots/mascot-right-closed.png'
import mascotRightOpen from '../assets/mascots/mascot-right-open.png'
import { useAuthStore, type AuthMode } from '../stores/auth'
import AppIcon from './AppIcon.vue'
import AuthMatrixCanvas from './AuthMatrixCanvas.vue'

const props = withDefaults(
  defineProps<{
    initialMode?: AuthMode
    closable?: boolean
  }>(),
  {
    initialMode: 'login',
    closable: true
  }
)

const emit = defineEmits<{
  (e: 'success'): void
  (e: 'close'): void
}>()

const auth = useAuthStore()
const mode = ref<AuthMode>(props.initialMode)
const busy = ref(false)
const showPassword = ref(false)
const passwordFocused = ref(false)
const form = reactive({ username: '', password: '', bio: '' })

function onPasswordFocusOut(event: FocusEvent) {
  const row = event.currentTarget as HTMLElement | null
  const next = event.relatedTarget as Node | null
  if (row && next && row.contains(next)) return
  passwordFocused.value = false
}

watch(
  () => props.initialMode,
  next => {
    mode.value = next
  }
)

const canSubmit = computed(() =>
  form.username.trim().length > 0 && form.password.length > 0
)

function switchMode(next: AuthMode) {
  if (mode.value === next) return
  mode.value = next
}

function showAgreement(type: 'terms' | 'privacy') {
  if (type === 'terms') {
    ElMessageBox.alert(
      '欢迎使用图哔哩（Tubili）短视频创作与分享平台。请自觉遵守社区友善互动规范，尊重原创内容，不发布违法违规或侵权作品。',
      '图哔哩用户协议',
      { confirmButtonText: '我知道了' }
    )
  } else {
    ElMessageBox.alert(
      '图哔哩仅收集账号登录、视频发布及站内播放/点赞/收藏/评论等互动必要数据，密码均经 BCrypt 单向加密存储，全力保障你的个人信息安全。',
      '图哔哩隐私政策',
      { confirmButtonText: '我知道了' }
    )
  }
}

async function submit() {
  if (busy.value) return
  const username = form.username.trim()
  if (!username) {
    ElMessage.warning(mode.value === 'login' ? '请输入账号' : '请输入注册账号')
    return
  }
  if (mode.value === 'register' && username.length > 32) {
    ElMessage.warning('账号长度不能超过 32 位')
    return
  }
  if (!form.password) {
    ElMessage.warning(mode.value === 'login' ? '请输入密码' : '请设置密码')
    return
  }
  if (mode.value === 'register' && (form.password.length < 8 || form.password.length > 16)) {
    ElMessage.warning('密码长度应为 8～16 位')
    return
  }

  busy.value = true
  try {
    const response = mode.value === 'login'
      ? await http.post('/auth/login', { username, password: form.password })
      : await http.post('/auth/register', { username, password: form.password, bio: form.bio.trim() })
    const result = dataOf<any>(response)
    auth.save(result.token, result)
    ElMessage.success(mode.value === 'login' ? '登录成功' : '注册成功')
    emit('success')
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="tubili-auth-card" role="dialog" aria-modal="true" :aria-label="mode === 'login' ? '密码登录' : '注册账号'">
    <button
      v-if="closable"
      type="button"
      class="card-close-btn"
      title="关闭"
      aria-label="关闭窗口"
      @click="emit('close')">
      <AppIcon name="close" :size="18" />
    </button>

    <div class="bili-auth-body">
      <!-- 左侧字符/像素点阵动画区（复刻 teriteri-client 双 Canvas 渲染） -->
      <div class="bili-left-stage">
        <AuthMatrixCanvas />
      </div>

      <!-- 经典居中竖向细分割线 -->
      <div class="bili-divider" aria-hidden="true" />

      <!-- 右侧密码登录 / 注册表单区 -->
      <div class="bili-right-form">
        <div class="bili-tabs" role="tablist" aria-label="登录注册切换">
          <button
            type="button"
            role="tab"
            :aria-selected="mode === 'login'"
            :class="{ active: mode === 'login' }"
            @click="switchMode('login')">
            密码登录
          </button>
          <span class="bili-tab-sep" aria-hidden="true" />
          <button
            type="button"
            role="tab"
            :aria-selected="mode === 'register'"
            :class="{ active: mode === 'register' }"
            @click="switchMode('register')">
            注册账号
          </button>
        </div>

        <form class="bili-form" @submit.prevent="submit">
          <div class="bili-input-box">
            <label class="bili-input-row">
              <span class="row-label">账号</span>
              <input
                v-model="form.username"
                type="text"
                :maxlength="mode === 'register' ? 32 : 50"
                autocomplete="username"
                :placeholder="mode === 'login' ? '请输入账号' : '请输入注册账号（最多32位）'" />
              <button
                v-if="form.username"
                type="button"
                class="row-icon-btn clear-btn"
                tabindex="-1"
                aria-label="清空账号"
                @mousedown.prevent
                @click="form.username = ''">
                <AppIcon name="close" :size="14" />
              </button>
            </label>

            <label
              class="bili-input-row"
              @focusin="passwordFocused = true"
              @focusout="onPasswordFocusOut">
              <span class="row-label">密码</span>
              <input
                v-model="form.password"
                :type="showPassword ? 'text' : 'password'"
                :maxlength="mode === 'register' ? 16 : 72"
                :autocomplete="mode === 'login' ? 'current-password' : 'new-password'"
                :placeholder="mode === 'login' ? '请输入密码' : '请输入密码（8～16位）'" />
              <button
                type="button"
                class="row-icon-btn eye-btn"
                :aria-label="showPassword ? '隐藏密码' : '显示密码'"
                @mousedown.prevent
                @click="showPassword = !showPassword">
                <AppIcon :name="showPassword ? 'eye' : 'eye-off'" :size="18" />
              </button>
            </label>

            <label v-if="mode === 'register'" class="bili-input-row">
              <span class="row-label">简介</span>
              <input
                v-model="form.bio"
                type="text"
                maxlength="255"
                placeholder="一句话介绍自己（选填）" />
            </label>
          </div>

          <div class="bili-btn-row">
            <template v-if="mode === 'login'">
              <button
                type="button"
                class="bili-btn secondary"
                @click="switchMode('register')">
                注册
              </button>
              <button
                type="submit"
                class="bili-btn primary"
                :class="{ 'is-ready': canSubmit }"
                :disabled="busy">
                {{ busy ? '登录中…' : '登录' }}
              </button>
            </template>

            <template v-else>
              <button
                type="button"
                class="bili-btn secondary"
                @click="switchMode('login')">
                返回登录
              </button>
              <button
                type="submit"
                class="bili-btn primary"
                :class="{ 'is-ready': canSubmit }"
                :disabled="busy">
                {{ busy ? '注册中…' : '立即注册' }}
              </button>
            </template>
          </div>
        </form>
      </div>
    </div>

    <!-- 底部跨栏居中协议说明（对齐 teriteri-client / B站弹窗底部排版） -->
    <div class="bili-card-footer">
      登录或完成注册即代表你同意
      <button type="button" class="agreement-link" @click="showAgreement('terms')">用户协议</button>
      和
      <button type="button" class="agreement-link" @click="showAgreement('privacy')">隐私政策</button>
    </div>

    <!-- 左下角与右下角互动吉祥物（光标聚焦密码行时同步闭眼） -->
    <div class="mascot-corner mascot-left" aria-hidden="true">
      <img :src="mascotLeftOpen" alt="" :class="{ visible: !passwordFocused }" draggable="false" />
      <img :src="mascotLeftClosed" alt="" :class="{ visible: passwordFocused }" draggable="false" />
    </div>
    <div class="mascot-corner mascot-right" aria-hidden="true">
      <img :src="mascotRightOpen" alt="" :class="{ visible: !passwordFocused }" draggable="false" />
      <img :src="mascotRightClosed" alt="" :class="{ visible: passwordFocused }" draggable="false" />
    </div>
  </div>
</template>

<style scoped>
.tubili-auth-card {
  position: relative;
  display: flex;
  width: min(820px, 100%);
  min-height: 430px;
  flex-direction: column;
  justify-content: space-between;
  padding: 52px 62px 28px 52px;
  overflow: hidden;
  border: 1px solid var(--line);
  border-radius: 12px;
  background: var(--surface);
  color: var(--text);
  box-shadow: 0 16px 48px rgb(0 0 0 / 16%);
  isolation: isolate;
}

.card-close-btn {
  position: absolute;
  top: 14px;
  right: 14px;
  display: inline-grid;
  width: 32px;
  height: 32px;
  place-items: center;
  border: 0;
  border-radius: 8px;
  background: transparent;
  color: var(--muted);
  cursor: pointer;
  transition: background-color 0.15s ease, color 0.15s ease;
}
.card-close-btn:hover {
  background: var(--surface-subtle);
  color: var(--text);
}

.bili-auth-body {
  display: flex;
  flex: 1;
  min-height: 296px;
  align-items: center;
}

/* 左侧字符点阵动画区 */
.bili-left-stage {
  position: relative;
  z-index: 2;
  display: flex;
  flex: 0 0 252px;
  align-items: center;
  justify-content: center;
}

/* B站标志性居中竖向分割线 */
.bili-divider {
  width: 1px;
  height: 228px;
  flex: none;
  align-self: center;
  margin: 0 44px;
  background: var(--line);
}

/* 右侧主交互区 */
.bili-right-form {
  display: flex;
  flex: 1;
  min-width: 0;
  min-height: 246px;
  flex-direction: column;
  justify-content: flex-start;
}

/* 顶部文字 Tab */
.bili-tabs {
  display: flex;
  align-items: center;
  justify-content: center;
  margin-bottom: 24px;
}
.bili-tabs button {
  padding: 0;
  border: 0;
  background: transparent;
  color: var(--text-secondary);
  cursor: pointer;
  font-size: 18px;
  font-weight: 500;
  line-height: 24px;
  transition: color 0.15s ease;
}
.bili-tabs button:hover {
  color: var(--brand);
}
.bili-tabs button.active {
  color: var(--brand);
  font-weight: 600;
}
.bili-tab-sep {
  width: 1px;
  height: 18px;
  margin: 0 22px;
  background: var(--line);
}

/* 上下一体式拼接输入框组 */
.bili-input-box {
  border: 1px solid var(--line-strong);
  border-radius: 8px;
  background: var(--surface);
  overflow: hidden;
  transition: border-color 0.16s ease;
}
.bili-input-box:focus-within {
  border-color: color-mix(in srgb, var(--brand) 55%, var(--line-strong));
}

.bili-input-row {
  display: flex;
  height: 44px;
  align-items: center;
  gap: 12px;
  padding: 0 16px;
  cursor: text;
}
.bili-input-row + .bili-input-row {
  border-top: 1px solid var(--line);
}

.row-label {
  width: 42px;
  flex: none;
  color: var(--text);
  font-size: 14px;
  font-weight: 500;
  user-select: none;
}

.bili-input-row input {
  flex: 1;
  min-width: 0;
  height: 100%;
  padding: 0;
  border: 0;
  outline: none;
  background: transparent;
  color: var(--text);
  font-size: 14px;
}
.bili-input-row input::placeholder {
  color: var(--muted-light);
}

.row-icon-btn {
  display: inline-grid;
  width: 24px;
  height: 24px;
  flex: none;
  place-items: center;
  padding: 0;
  border: 0;
  border-radius: 50%;
  background: transparent;
  color: var(--muted-light);
  cursor: pointer;
  transition: color 0.15s ease, background-color 0.15s ease;
}
.clear-btn {
  width: 18px;
  height: 18px;
  background: var(--surface-subtle);
  color: var(--muted);
}
.clear-btn:hover {
  background: var(--placeholder-bg);
  color: var(--text);
}
.eye-btn:hover {
  color: var(--brand);
}

/* 底部并排双按钮 */
.bili-btn-row {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 14px;
  margin-top: 22px;
}

.bili-btn {
  height: 40px;
  border-radius: 8px;
  cursor: pointer;
  font-size: 14px;
  font-weight: 500;
  transition: background-color 0.16s ease, border-color 0.16s ease, color 0.16s ease, opacity 0.16s ease;
}
.bili-btn.secondary {
  border: 1px solid var(--line-strong);
  background: var(--surface);
  color: var(--text);
}
.bili-btn.secondary:hover {
  border-color: var(--brand);
  color: var(--brand);
}

.bili-btn.primary {
  border: 0;
  background: color-mix(in srgb, var(--brand) 52%, var(--surface));
  color: var(--on-brand-fill);
}
.bili-btn.primary.is-ready {
  background: var(--brand);
}
.bili-btn.primary.is-ready:hover:not(:disabled) {
  background: var(--brand-hover);
}
.bili-btn:disabled {
  opacity: 0.65;
  cursor: not-allowed;
}

/* 整卡底部居中协议文案 */
.bili-card-footer {
  position: relative;
  z-index: 2;
  margin-top: 28px;
  padding: 0 96px;
  color: var(--muted-light);
  font-size: 13px;
  line-height: 1.6;
  text-align: center;
}
.agreement-link {
  padding: 0 2px;
  border: 0;
  background: transparent;
  color: var(--brand);
  cursor: pointer;
  font-size: 13px;
  transition: color 0.15s ease;
}
.agreement-link:hover {
  color: var(--brand-deep);
}

/* 左下/右下角睁闭眼人物挂件 */
.mascot-corner {
  position: absolute;
  bottom: 0;
  z-index: 1;
  width: 136px;
  height: 136px;
  pointer-events: none;
  user-select: none;
}
.mascot-left {
  left: 0;
}
.mascot-right {
  right: 0;
}
.mascot-corner img {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  object-fit: contain;
  opacity: 0;
}
.mascot-corner img.visible {
  opacity: 1;
}

@media (max-width: 780px) {
  .tubili-auth-card {
    width: min(440px, 100%);
    min-height: 0;
    padding: 44px 28px 26px;
  }
  .bili-auth-body {
    min-height: 0;
  }
  .bili-left-stage,
  .bili-divider {
    display: none;
  }
  .mascot-corner {
    width: 82px;
    height: 82px;
  }
  .bili-card-footer {
    padding: 0 58px;
    font-size: 12px;
  }
}
</style>
