<script setup lang="ts">
import { computed, onMounted, shallowRef } from 'vue'
import { useData, withBase } from 'vitepress'
import { rank, simplify, useQuery } from './search'

interface SymbolList {
  id: string
  name: string
  flags: boolean
  members: [string, string][]
  used: [string, string][]
}

const TEXTS = {
  en: {
    label: 'Constant, symbol or method', loading: 'Loading…', count: (n: number) => `${n} lists`,
    none: 'Nothing found. Try a part of the name.', combine: 'An Array combines several.', symbol: 'Symbol', constant: 'Constant', used: 'Used by'
  },
  ja: {
    label: '定数、シンボル、メソッドの名前', loading: '読み込んでいます…', count: (n: number) => `${n} 件`,
    none: '見つかりませんでした。名前の一部だけで検索してみてください。', combine: '配列で組み合わせられます。', symbol: 'シンボル', constant: '定数', used: '使えるメソッド'
  }
}

const { lang } = useData()
const text = computed(() => TEXTS[lang.value === 'ja' ? 'ja' : 'en'])
const prefix = computed(() => (lang.value === 'ja' ? '/ja' : ''))
const query = useQuery()
const lists = shallowRef<SymbolList[]>([])

onMounted(async () => {
  lists.value = (await import('../../data/symbols.json')).default as unknown as SymbolList[]
})

const words = computed(() => simplify(query.value.trim().replace(/^:/, '')))
const found = computed(() => {
  if (!words.value) return lists.value
  return lists.value
    .map((list) => ({ list, rank: rank([list.name, ...list.members.flat().filter(Boolean), ...list.used.map(([method]) => method)], words.value) }))
    .filter((item) => item.rank < 3)
    .sort((a, b) => a.rank - b.rank)
    .map((item) => item.list)
})
// Those that were searched for come first.
const sorted = (list: SymbolList) => [...list.members].sort((a, b) => Number(isFound(b)) - Number(isFound(a)))
const isFound = (member: string[]) => !!words.value && member.some((name) => simplify(name).includes(words.value))
</script>

<template>
  <div class="lookup">
    <div class="lookup-fields">
      <input v-model="query" type="search" :aria-label="text.label" :placeholder="`${text.label}: COLOR_BGR2GRAY, threshold`" />
    </div>
    <p v-if="!lists.length">{{ text.loading }}</p>
    <p v-else-if="!found.length">{{ text.none }}</p>
    <template v-else>
      <p class="lookup-count" aria-live="polite">{{ text.count(found.length) }}</p>
      <details v-for="(list, i) in found" :key="list.id" :open="i === 0 && !!query">
        <summary>
          <strong>{{ list.name }}</strong>
          <span class="lookup-opencv">{{ sorted(list).slice(0, 4).map(([symbol]) => `:${symbol}`).join(' ') }}{{ list.members.length > 4 ? ' …' : '' }}</span>
        </summary>
        <p v-if="list.flags">{{ text.combine }}</p>
        <div class="lookup-table">
          <table>
            <thead><tr><th>{{ text.symbol }}</th><th>{{ text.constant }}</th></tr></thead>
            <tbody>
              <tr v-for="member in sorted(list)" :key="member[0]" :class="{ 'lookup-found': isFound(member) }">
                <td><code>:{{ member[0] }}</code></td>
                <td><code v-if="member[1]">RbCV::{{ member[1] }}</code></td>
              </tr>
            </tbody>
          </table>
        </div>
        <p>
          {{ text.used }}:
          <template v-for="([method, argument], j) in list.used" :key="method">{{ j ? ', ' : '' }}<a :href="withBase(`${prefix}/reference/methods?q=${encodeURIComponent(method)}`)">{{ method }}</a> ({{ argument }})</template>
        </p>
      </details>
    </template>
  </div>
</template>
