import DefaultTheme from 'vitepress/theme'
import type { Theme } from 'vitepress'
import Cards from './Cards.vue'
import Figures from './Figures.vue'
import MethodSearch from './MethodSearch.vue'
import SymbolSearch from './SymbolSearch.vue'
import './style.css'

export default {
  extends: DefaultTheme,
  enhanceApp({ app }) {
    app.component('Cards', Cards)
    app.component('Figures', Figures)
    app.component('MethodSearch', MethodSearch)
    app.component('SymbolSearch', SymbolSearch)
  }
} satisfies Theme
