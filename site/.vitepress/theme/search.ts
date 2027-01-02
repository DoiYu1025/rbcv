import { onMounted, ref, watch } from 'vue'

// cv::GaussianBlur, cv.GaussianBlur, GaussianBlur() and gaussian_blur are the same words for the search.
export function simplify(text: string) {
  return text.toLowerCase().replace(/^(cv2?|rbcv)(::|\.)/, '').replace(/\(.*$/, '').replace(/[_\s:]/g, '')
}

// 0 for the name itself, 1 for its beginning, 2 for another part of it, and 3 if it is not there
export function rank(names: string[], query: string) {
  return Math.min(...names.map((name) => {
    const last = simplify(name.split(/::|[.#]/).pop()!)
    const whole = simplify(name)
    return last === query || whole === query ? 0 : last.startsWith(query) ? 1 : whole.includes(query) ? 2 : 3
  }))
}

// The text of a search field, which the address keeps: ?q=cvtColor
export function useQuery() {
  const query = ref('')
  onMounted(() => {
    query.value = new URLSearchParams(location.search).get('q') ?? ''
    watch(query, (text) => {
      const url = new URL(location.href)
      if (text) url.searchParams.set('q', text)
      else url.searchParams.delete('q')
      history.replaceState(history.state, '', url)
    })
  })
  return query
}
