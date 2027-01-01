# 公開の手順

RubyGems.org に新しい版を公開する手順。公開するのは `DoiYu1025` 本人だけで、CI からは公開しない。

同じ番号の版は、公開したら取り消しても二度と使えない。「3. 公開前の確認」までは何度でもやり直せる。

## 1. 最初の 1 回だけの準備

- [RubyGems.org](https://rubygems.org/sign_up) のアカウントを作る。プロフィールの編集画面で、メールアドレスを公開しない設定になっているか確かめる。
- 多要素認証を有効にする。gemspec の `rubygems_mfa_required` により、無効のままでは公開できない。リカバリーコードは安全な場所に保管する。
- 手元で `gem signin` を実行する。
- GitHub のリポジトリの Settings で「Private vulnerability reporting」を有効にする。`SECURITY.md` がこの窓口を案内している。次の結果が `{"enabled":true}` になればよい。

  ```sh
  gh api repos/DoiYu1025/rbcv/private-vulnerability-reporting
  ```

- README を公開後の内容にする（0.1.0 のときだけ）。「The gem is not on RubyGems.org yet. Install it from git:」とその下の例を、次に置き換える。2 の PR に含める。

  ````markdown
  ```bash
  bundle add rbcv
  ```

  Without Bundler, run `gem install rbcv`.
  ````

## 2. 公開する版の PR

1. 番号を決める。[セマンティックバージョニング](https://semver.org/lang/ja/)に従う。1.0.0 までは、今のコードが動かなくなる変更があれば 2 番目、なければ 3 番目の数を上げる。
2. `lib/rbcv/version.rb` を書き換え、`bundle install` で `Gemfile.lock` にも反映する。0.1.0 はすでにこの番号なので、変更は要らない。
3. `CHANGELOG.md` の `## [Unreleased]` を `## [0.1.0] - 2027-01-31` のように番号と公開日に変え、その上に空の `## [Unreleased]` を足す。
4. PR を作り、CI がすべて通ったらマージする。

## 3. 公開前の確認

マージした `main` で行う。OpenCV 5 が必要（macOS は `brew install opencv`、Linux は README のとおり）。

```sh
git switch main
git pull --ff-only
git status            # 変更も、追加していないファイルもないこと
bundle install
bundle exec rake      # テスト、型定義、RuboCop
bin/check-gem         # gem を空の場所に入れて動かす
gem build rbcv.gemspec -o /tmp/rbcv.gem
tar xOf /tmp/rbcv.gem data.tar.gz | tar tz    # gem に入るファイル。秘密の情報や不要なものがないこと
```

`git status` に出るファイルは gem に入らない（gemspec は `git ls-files` で集める）。

## 4. 公開

```sh
bundle exec rake release
```

次の順に進む。

1. gem を作る（`pkg/`）。
2. タグ `v0.1.0` を作り、`main` とタグを GitHub に push する。
3. gem を RubyGems.org に送る。多要素認証のコードを聞かれる。**ここで公開される。**

3 だけ失敗したときは、原因を直してもう一度 `bundle exec rake release` を実行する。タグが手元にあれば 2 は飛ばされる。直すためにコミットを足す必要があるときは、そのままだとタグと中身がずれる。まだ公開されていないことを確かめてから、タグを消して 3 章からやり直す。

```sh
git tag -d v0.1.0
git push origin :refs/tags/v0.1.0
```

## 5. 公開した後

- 公開されたものを入れて確かめる。

  ```sh
  gem install rbcv
  cd /tmp && ruby -rrbcv -e 'puts RbCV::VERSION, RbCV::OPENCV_VERSION'
  ```

- GitHub の Release を作る。「opencv-」で始まる Release は、CI が使うビルド済みの OpenCV で、gem の公開とは関係がない。消さない。

  ```sh
  gh release create v0.1.0 --verify-tag --latest --title "0.1.0" --notes "$(sed -n '/^## \[0.1.0\]/,/^## \[/p' CHANGELOG.md | sed '/^## \[/d')"
  ```

- [rubygems.org/gems/rbcv](https://rubygems.org/gems/rbcv) の説明とリンク、[rubydoc.info](https://www.rubydoc.info/gems/rbcv) の引数の名前を見る。

## 問題が見つかったとき

直した版を、番号を上げて公開する。入れると危険な版だけ `gem yank rbcv -v 0.1.0` で取り下げる。取り下げても、すでに入れた人の手元には残り、その番号は再利用できない。
