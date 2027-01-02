import { defineConfig, type DefaultTheme } from 'vitepress'

const repository = 'https://github.com/Doiyun/rbcv'

// The same pages in both languages
function sidebar(prefix: string, text: Record<string, string>): DefaultTheme.SidebarItem[] {
  const page = (path: string) => ({ text: text[path], link: `${prefix}/${path}` })
  return [
    { text: text.guide, items: ['guide/getting-started', 'guide/installation', 'guide/notes', 'guide/security'].map(page) },
    { text: text.examples, items: ['examples/', 'examples/find-color', 'examples/outlines', 'examples/straighten-page'].map(page) },
    {
      text: text.fromOpenCV,
      items: ['', 'names', 'arguments', 'results', 'mat', 'shapes', 'classes', 'missing'].map((name) => page(`from-opencv/${name}`))
    },
    { text: text.reference, items: ['reference/methods', 'reference/symbols'].map(page) }
  ]
}

export default defineConfig({
  title: 'RbCV',
  base: '/rbcv/',
  cleanUrls: true,
  lastUpdated: true,
  sitemap: { hostname: 'https://doiyun.github.io/rbcv/' },
  themeConfig: {
    outline: [2, 3],
    socialLinks: [{ icon: 'github', link: repository }],
    search: {
      provider: 'local',
      options: {
        miniSearch: {
          options: {
            // Japanese has no spaces between words. The browser runs this too, so it cannot use anything from outside.
            tokenize: (text: string) =>
              Array.from(new Intl.Segmenter('ja', { granularity: 'word' }).segment(text))
                .filter((part) => part.isWordLike)
                .flatMap((part) => [part.segment, ...(part.segment.includes('_') ? part.segment.split('_') : [])])
                .filter(Boolean)
          }
        },
        locales: {
          ja: {
            translations: {
              button: { buttonText: '検索', buttonAriaLabel: '検索' },
              modal: {
                displayDetails: '詳しい一覧を表示',
                resetButtonTitle: '入力を消す',
                backButtonTitle: '閉じる',
                noResultsText: '見つかりませんでした:',
                footer: { selectText: '開く', navigateText: '移動', closeText: '閉じる' }
              }
            }
          }
        }
      }
    }
  },
  locales: {
    root: {
      label: 'English',
      lang: 'en',
      description: 'OpenCV 5 bindings for Ruby',
      themeConfig: {
        nav: [
          { text: 'Guide', link: '/guide/getting-started', activeMatch: '/guide/' },
          { text: 'Examples', link: '/examples/', activeMatch: '/examples/' },
          { text: 'Coming from OpenCV', link: '/from-opencv/', activeMatch: '/from-opencv/' },
          { text: 'Method search', link: '/reference/methods', activeMatch: '/reference/' },
          { text: 'Changelog', link: `${repository}/blob/main/CHANGELOG.md` }
        ],
        sidebar: sidebar('', {
          guide: 'Guide',
          'guide/getting-started': 'Getting started',
          'guide/installation': 'Installation',
          'guide/notes': 'Good to know',
          'guide/security': 'Security',
          examples: 'Examples',
          'examples/': 'Overview',
          'examples/find-color': 'Find things by color',
          'examples/outlines': 'Outline and recognize shapes',
          'examples/straighten-page': 'Straighten a photo of a page',
          reference: 'Reference',
          'reference/methods': 'Method search',
          'reference/symbols': 'Symbol search',
          fromOpenCV: 'Coming from OpenCV',
          'from-opencv/': 'Overview',
          'from-opencv/names': 'Names',
          'from-opencv/arguments': 'Arguments and symbols',
          'from-opencv/results': 'Results',
          'from-opencv/mat': 'Mat and colors',
          'from-opencv/shapes': 'Points, rectangles and drawing',
          'from-opencv/classes': 'Classes, errors and threads',
          'from-opencv/missing': 'What is missing'
        })
      }
    },
    ja: {
      label: '日本語',
      lang: 'ja',
      description: 'Ruby から OpenCV 5 を使うための gem',
      themeConfig: {
        nav: [
          { text: 'ガイド', link: '/ja/guide/getting-started', activeMatch: '/ja/guide/' },
          { text: '使用例', link: '/ja/examples/', activeMatch: '/ja/examples/' },
          { text: 'OpenCV との違い', link: '/ja/from-opencv/', activeMatch: '/ja/from-opencv/' },
          { text: 'メソッドの検索', link: '/ja/reference/methods', activeMatch: '/ja/reference/' },
          { text: '変更履歴', link: `${repository}/blob/main/CHANGELOG.md` }
        ],
        sidebar: sidebar('/ja', {
          guide: 'ガイド',
          'guide/getting-started': 'クイックスタート',
          'guide/installation': 'インストール',
          'guide/notes': '注意点',
          'guide/security': 'セキュリティ',
          examples: '使用例',
          'examples/': '一覧',
          'examples/find-color': '赤いボールを見つける',
          'examples/outlines': '図形の輪郭を描いて見分ける',
          'examples/straighten-page': '書類の写真をまっすぐにする',
          reference: 'リファレンス',
          'reference/methods': 'メソッドの検索',
          'reference/symbols': 'シンボルの検索',
          fromOpenCV: 'OpenCV との違い',
          'from-opencv/': '概要',
          'from-opencv/names': '名前の付け方',
          'from-opencv/arguments': '引数とシンボル',
          'from-opencv/results': '戻り値',
          'from-opencv/mat': 'Mat と色',
          'from-opencv/shapes': '点、四角形、描画',
          'from-opencv/classes': 'クラス、例外、スレッド',
          'from-opencv/missing': '対応していない機能'
        }),
        outline: { level: [2, 3], label: 'このページの内容' },
        docFooter: { prev: '前のページ', next: '次のページ' },
        lastUpdated: { text: '最終更新' },
        darkModeSwitchLabel: '表示の切り替え',
        lightModeSwitchTitle: '明るい表示にする',
        darkModeSwitchTitle: '暗い表示にする',
        sidebarMenuLabel: 'メニュー',
        returnToTopLabel: '先頭に戻る',
        langMenuLabel: '言語の変更'
      }
    }
  }
})
