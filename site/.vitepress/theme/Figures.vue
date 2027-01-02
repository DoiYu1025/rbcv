<script setup lang="ts">
import { withBase } from 'vitepress'

// Images from public/images next to each other, each with its caption
defineProps<{ items: [string, string][] }>()
</script>

<template>
  <div class="figures">
    <figure v-for="[file, caption] in items" :key="file">
      <a :href="withBase(`/images/${file}`)" target="_blank"><img :src="withBase(`/images/${file}`)" :alt="caption" /></a>
      <figcaption>{{ caption }}</figcaption>
    </figure>
  </div>
</template>

<style scoped>
.figures {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
  gap: 16px;
  margin: 24px 0;
}

figure {
  margin: 0;
}

img {
  width: 100%;
  max-height: 320px;
  object-fit: contain;
  border: 1px solid var(--vp-c-divider);
  border-radius: 8px;
}

figcaption {
  margin-top: 6px;
  font-size: 14px;
  line-height: 1.5;
  color: var(--vp-c-text-2);
}
</style>
