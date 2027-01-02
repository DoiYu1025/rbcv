import DefaultTheme from 'vitepress/theme'
import type { Theme } from 'vitepress'
import Cards from './Cards.vue'
import Figures from './Figures.vue'
import './style.css'

export default {
  extends: DefaultTheme,
  enhanceApp({ app }) {
    app.component('Cards', Cards)
    app.component('Figures', Figures)
  }
} satisfies Theme
