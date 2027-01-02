<script setup lang="ts">
import { computed, onMounted, ref, shallowRef, watch } from 'vue'
import { useData } from 'vitepress'
import { rank, simplify, useQuery } from './search'

interface Method {
  opencv: string[]
  ruby: string
  module: string
  contrib: boolean
  forms: string[]
  results: Record<string, Record<string, string[]>>
  symbols: Record<string, string>
}
interface SymbolList {
  id: string
  flags: boolean
  members: [string, string][]
}

const TEXTS = {
  en: {
    label: 'Name in OpenCV or RbCV', all: 'All modules', main: 'Main modules', contrib: 'opencv_contrib', loading: 'Loading…',
    count: (n: number) => `${n} methods`, none: 'Nothing found. Try a part of the name.', more: 'Show more',
    members: 'has', combine: 'An Array combines several.', module: 'Module',
    modules: {
      calib: 'camera calibration', core: 'matrices and arithmetic', dnn: 'neural networks', features: 'keypoints and matching',
      flann: 'nearest neighbors', geometry: 'shapes and geometry', highgui: 'windows', imgcodecs: 'image files',
      imgproc: 'image processing', objdetect: 'detection of faces, codes and markers', photo: 'photos', ptcloud: 'point clouds',
      stereo: 'stereo', stitching: 'panoramas', video: 'motion and tracking', videoio: 'video files and cameras'
    }
  },
  ja: {
    label: 'OpenCV か RbCV での名前', all: 'すべてのモジュール', main: '主要モジュール', contrib: 'opencv_contrib', loading: '読み込んでいます…',
    count: (n: number) => `${n} 件`, none: '見つかりませんでした。名前の一部だけで検索してみてください。', more: '続きを表示',
    members: 'の項目', combine: '配列で組み合わせられます。', module: 'モジュール',
    modules: {
      calib: 'カメラの校正', core: '行列と計算', dnn: 'ニューラルネットワーク', features: '特徴点と照合',
      flann: '近傍探索', geometry: '図形と幾何', highgui: 'ウィンドウ', imgcodecs: '画像ファイル',
      imgproc: '画像処理', objdetect: '顔、コード、マーカーの検出', photo: '写真の加工', ptcloud: '点群',
      stereo: 'ステレオ', stitching: 'パノラマ', video: '動きの解析と追跡', videoio: '動画ファイルとカメラ'
    }
  }
}
const PAGE = 50

const { lang } = useData()
const text = computed(() => TEXTS[lang.value === 'ja' ? 'ja' : 'en'])
const query = useQuery()
const module = ref('')
const shown = ref(PAGE)
const methods = shallowRef<Method[]>([])
const symbols = shallowRef<Record<string, SymbolList>>({})

onMounted(async () => {
  const [found, lists] = await Promise.all([import('../../data/methods.json'), import('../../data/symbols.json')])
  symbols.value = Object.fromEntries((lists.default as unknown as SymbolList[]).map((list) => [list.id, list]))
  methods.value = found.default as unknown as Method[]
})

const modules = computed(() => {
  const names = (contrib: boolean) =>
    [...new Set(methods.value.filter((method) => method.contrib === contrib).map((method) => method.module))].sort()
  return { main: names(false), contrib: names(true) }
})

const found = computed(() => {
  const words = simplify(query.value.trim())
  const inModule = methods.value.filter((method) => !module.value || method.module === module.value)
  if (!words) return inModule
  return inModule
    .map((method) => ({ method, rank: rank(method.opencv, words), ruby: rank([method.ruby], words) }))
    .filter((item) => item.rank < 3 || item.ruby < 3)
    // cv::threshold comes before CalibrateRobertson#threshold, which is getThreshold in OpenCV.
    .sort((a, b) => Math.min(a.rank, a.ruby + 0.5) - Math.min(b.rank, b.ruby + 0.5))
    .map((item) => item.method)
})

watch([query, module], () => { shown.value = PAGE })

const title = (name: string) => {
  const meaning = (text.value.modules as Record<string, string>)[name]
  return meaning ? `${name} (${meaning})` : name
}
</script>

<template>
  <div class="lookup">
    <div class="lookup-fields">
      <input v-model="query" type="search" :aria-label="text.label" :placeholder="`${text.label}: cvtColor, find_contours`" />
      <select v-model="module" :aria-label="text.module">
        <option value="">{{ text.all }}</option>
        <optgroup :label="text.main">
          <option v-for="name in modules.main" :key="name" :value="name">{{ title(name) }}</option>
        </optgroup>
        <optgroup :label="text.contrib">
          <option v-for="name in modules.contrib" :key="name" :value="name">{{ name }}</option>
        </optgroup>
      </select>
    </div>
    <p v-if="!methods.length">{{ text.loading }}</p>
    <p v-else-if="!found.length">{{ text.none }}</p>
    <template v-else>
      <p class="lookup-count" aria-live="polite">{{ text.count(found.length) }}</p>
      <details v-for="(method, i) in found.slice(0, shown)" :key="method.ruby + method.opencv[0]" :open="i === 0 && !!query">
        <summary>
          <span class="lookup-opencv">{{ method.opencv.join(', ') }}</span>
          <strong>{{ method.ruby }}</strong>
        </summary>
        <pre><code>{{ method.forms.join('\n') }}</code></pre>
        <p v-for="(members, name) in method.results" :key="name">
          <code>{{ name }}</code> {{ text.members }}:
          <template v-for="(types, member, j) in members" :key="member">{{ j ? ', ' : ' ' }}<code>{{ member }}</code></template>
        </p>
        <p v-for="(list, argument) in method.symbols" :key="argument">
          <code>{{ argument }}</code>:
          <template v-for="[symbol] in symbols[list].members" :key="symbol"><code class="lookup-symbol">:{{ symbol }}</code>{{ ' ' }}</template>
          <template v-if="symbols[list].flags">{{ text.combine }}</template>
        </p>
        <p class="lookup-module">{{ text.module }}: {{ title(method.module) }}{{ method.contrib ? ' — opencv_contrib' : '' }}</p>
      </details>
      <button v-if="found.length > shown" type="button" @click="shown += PAGE * 2">{{ text.more }}</button>
    </template>
  </div>
</template>
