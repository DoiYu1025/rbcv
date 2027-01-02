<script setup lang="ts">
import { withBase } from 'vitepress'

// Links to pages, each with an image from public/images
defineProps<{ items: { link: string; image: string; title: string; text: string }[] }>()
</script>

<template>
  <div class="cards">
    <a v-for="item in items" :key="item.link" :href="withBase(item.link)">
      <img :src="withBase(`/images/${item.image}`)" alt="" />
      <strong>{{ item.title }}</strong>
      <span>{{ item.text }}</span>
    </a>
  </div>
</template>

<style scoped>
.cards {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(190px, 1fr));
  gap: 16px;
  margin: 24px 0;
}

a {
  display: flex;
  flex-direction: column;
  overflow: hidden;
  border: 1px solid var(--vp-c-divider);
  border-radius: 8px;
  color: inherit;
  font-weight: inherit;
  text-decoration: none;
}

a:hover {
  border-color: var(--vp-c-brand-1);
}

img {
  width: 100%;
  height: 140px;
  object-fit: cover;
  object-position: top;
}

strong {
  padding: 12px 14px 0;
  line-height: 1.4;
}

span {
  padding: 4px 14px 14px;
  font-size: 14px;
  line-height: 1.5;
  color: var(--vp-c-text-2);
}
</style>
