# アーキテクチャ調査

`app/` 配下の 6 ファイル（約 890 行）の依存関係と、機能境界の漏れを整理したもの。
状態遷移は [state.md](state.md) を参照。

## 1. ファイル(require)依存

```mermaid
flowchart TD
  reskk["reskk.el<br/>エントリ / minor-mode / キーバインド / hook配線"]
  input["reskk-input.el<br/>入力・変換・候補選択"]
  state["reskk-state.el<br/>状態 / keymap変数 / hook"]
  tree["reskk-tree.el<br/>ローマ字→かな trie"]
  overlay["reskk-overlay.el<br/>変換中オーバーレイ"]
  dict["reskk-dictionary.el<br/>JSONL辞書"]

  reskk -->|require| state
  reskk -->|require| input
  input -->|require| tree
  input -->|require| overlay
  input -->|require| dict
  input -->|require| state

  %% requireされていない実依存（境界漏れ）
  state -. "色defcustomを参照(未require)" .-> reskk
  overlay -. "reskk-get-color(未require)" .-> state
```

実線は `require`、点線は `require` なしの実依存。

## 2. メソッド単位の呼び出し関係

```mermaid
flowchart LR
  subgraph RESKK["reskk.el"]
    mode(["reskk-mode"])
    act_h["reskk-activate-half-alphabet"]
    act_hira["reskk-activate-hiragana"]
    act_kata["reskk-activate-katakana"]
    act_start["reskk-activate-start"]
    upd_km["reskk-update-keymap"]
    upd_cur["reskk-update-cursor-color"]
    force["reskk-convert-force-cancel"]
    hook_fn["(lambda) update-state-hook"]
  end

  subgraph INPUT["reskk-input.el"]
    ins_h["reskk-insert-hiragana"]
    ins_k["reskk-insert-katakana"]
    ins_kana["reskk-insert-kana"]
    conv_ins["reskk-convert-insert"]
    shift_ins["reskk-shift-insert"]
    conv_start["reskk-insert-convert-start"]
    conv_conf["reskk-insert-convert-confirm"]
    sel_next["reskk-select-next-convert"]
    sel_prev["reskk-select-prev-convert"]
    upd_ov["reskk-update-overlay"]
    h2k["reskk-convert-hiragana-to-katakana"]
    u2l["reskk-convert-upper-to-lower"]
    back["reskk-backward-char"]
    clear["reskk-clear-buffer"]
  end

  subgraph STATE["reskk-state.el"]
    set_state["reskk-set-state"]
    shift_ev["reskk-state-shift-event"]
    sel_ev["reskk-state-select-event"]
    reset_cs["reskk-reset-convert-state"]
    get_color["reskk-get-color"]
    get_km["reskk-get-keymap"]
    get_lighter["reskk-get-lighter"]
    get_marker["reskk-get-marker"]
    get_sep["reskk-get-separater"]
    is_okuri["reskk-is-convert-okurigana"]
    hook[/"reskk-update-state-hook"/]
  end

  subgraph OVERLAY["reskk-overlay.el"]
    d_marker["reskk-display-overlay-marker"]
    d_option["reskk-display-overlay-option"]
    d_frag["reskk-display-overlay-fragment"]
    mk_ov["reskk-make-overlay"]
    rst_ov["reskk-reset-overlay"]
    is_disp["reskk-is-display-overlay"]
    ov_start["reskk-get-overlay-start / end"]
    ov_acc["reskk-get-overlay-marker / option / fragment"]
    is_str["reskk-is-string"]
  end

  subgraph TREE["reskk-tree.el"]
    find["reskk-find-node"]
    find_s["reskk-find-something-node"]
    leaf["reskk-tree-is-leaf"]
    ins_node["reskk-insert-node"]
    ins_s["reskk-insert-something-node"]
    mk_node["reskk-make-node"]
  end

  subgraph DICT["reskk-dictionary.el"]
    search["reskk-search-dictionary"]
    parse["reskk-dictionary-parse"]
  end

  %% reskk.el
  mode --> set_state
  mode --> upd_cur
  mode -. "get-lighter(:lighter)" .-> get_lighter
  act_h --> set_state
  act_hira --> set_state
  act_kata --> set_state
  act_start --> set_state
  act_start --> conv_start
  act_start -. "convert-stateをsetqで直接変更" .-> hook
  hook_fn --> upd_km --> get_km
  hook_fn --> upd_cur --> get_color
  hook_fn --> force
  force --> clear

  %% state
  set_state --> hook
  shift_ev --> hook
  sel_ev --> hook
  reset_cs --> hook
  hook -.-> hook_fn
  get_color -. "色defcustom(reskk.el定義)" .-> mode

  %% input
  ins_h --> ins_kana
  ins_k --> ins_kana
  ins_k --> h2k
  ins_kana --> find
  ins_kana --> leaf
  ins_kana --> upd_ov
  conv_ins --> find
  conv_ins --> leaf
  conv_ins --> is_okuri
  conv_ins --> ov_start
  conv_ins --> sel_ev
  conv_ins --> search
  conv_ins --> upd_ov
  shift_ins --> shift_ev
  shift_ins --> u2l
  shift_ins --> find
  shift_ins --> leaf
  shift_ins --> upd_ov
  conv_start --> ov_start
  conv_start --> sel_ev
  conv_start --> search
  conv_start --> upd_ov
  conv_conf --> ov_start
  conv_conf --> reset_cs
  conv_conf --> rst_ov
  sel_next --> upd_ov
  sel_prev --> upd_ov
  back --> upd_ov
  clear --> upd_ov
  upd_ov --> get_marker
  upd_ov --> get_sep
  upd_ov --> d_marker
  upd_ov --> d_option
  upd_ov --> d_frag

  %% overlay
  d_marker --> mk_ov
  d_option --> mk_ov
  d_frag --> mk_ov
  d_frag --> get_color
  mk_ov --> is_disp --> ov_acc
  is_disp --> is_str
  mk_ov --> ov_start

  %% tree
  find --> find_s
  ins_node --> ins_s --> mk_node

  %% dict
  parse -. "ロード時に呼出(副作用)" .-> search
```

補足:
- `reskk-insert-hiragana` / `reskk-insert-katakana` / `reskk-backward-char` などのコマンドは `reskk.el` の keymap から `define-key` / `keymap-set` で束縛される（呼び出しグラフ上の矢印は省略）。
- `reskk-convert-force-cancel` が許可するコマンドは `this-command` の手書きリストで管理されている。

## 3. 境界の評価

| ファイル | 責務 | 独立性 | 評価 |
|---|---|---|---|
| `reskk-tree.el` | かな変換 trie | 他ファイルに依存しない | ◎ |
| `reskk-dictionary.el` | 辞書読み込み/検索 | 他ファイルに依存しない | ○（ロード時副作用あり） |
| `reskk-overlay.el` | 変換中表示 | state の `reskk-get-color` に暗黙依存 | △ |
| `reskk-state.el` | 状態・keymap 変数・hook | `reskk.el` の defcustom に暗黙依存 | △ |
| `reskk-input.el` | 入力/変換/選択 | 多機能で肥大 (294 行) | △ |
| `reskk.el` | エントリ・配線 | 状態遷移やキー定義、hook を一手に担う | △ |

## 4. 境界漏れ・問題点

1. **state → reskk.el の逆依存**
   `reskk-get-color` が `reskk-half-alphabet-color` 等を参照するが、defcustom は `reskk.el` にあり、`reskk-state.el` は `reskk.el` を `require` していない。ロード順に依存する。
2. **overlay → state が未 require**
   `reskk-display-overlay-fragment` が `reskk-get-color` を呼ぶが `require 'reskk-state` がない。overlay を単体でロードすると未定義になる。表示色の決定は呼び出し側 (input) から引数で渡す方が自然。
3. **`reskk-input.el` の肥大化**
   かな入力、Shift による変換開始、送り仮名の自動変換、候補選択・確定、カタカナ変換、バッファ操作が同居している。`reskk-input-*` の buffer-local 変数も同ファイルにあるため、変換 (convert) の責務が input に混ざっている。
4. **入力ロジックの重複**
   `reskk-insert-kana` / `reskk-convert-insert` / `reskk-shift-insert` は、trie 検索から `reskk-input-fragment` 更新までのほぼ同じ分岐を 3 回書いている。
   - 候補の組み立て（`nth` + 送り仮名）も `reskk-convert-insert` / `select-next` / `select-prev` で重複している。
5. **keymap の所在が分散**
   keymap の `defvar` は `reskk-state.el`、バインドは `reskk.el`、選択ロジックは `reskk-get-keymap` (state) にある。
   - `reskk-hiragana-convert-keymap` への `define-key` が重複している。
   - `reskk-katakana-convert-keymap` / `reskk-katakana-select-keymap` にはバインドがほぼなく、`reskk-get-keymap` の `KATAKANA` + `CONVERT-OKURIGANA` は `nil` を返す。
6. **状態遷移 API が一本化されていない**
   `reskk-activate-start` が `reskk-convert-state` を直接 `setq` し、`reskk-mode` も `setq` している。`reskk-state.el` の遷移関数（`reskk-set-state` 等）を経由していないため、hook が走らないケースがある。
7. **`reskk-convert-force-cancel` の許可リストが手書き**
   `reskk-insert` や `reskk-activate-convert` のように存在しないコマンド名が含まれる。コマンド追加時に更新漏れが起きる。
8. **`reskk-dictionary.el` の読み込み時副作用**
   `require` 時に `reskk-dictionary-file-path` を読み込むため、ファイルがないと `require` が失敗する。`reskk-dictionary-parse` の呼び出しは明示的な初期化関数か遅延ロードにするべき。
9. **hook 内のロジックが `reskk.el` に直書き**
   `reskk-update-state-hook` の購読が無名 lambda で、`pre-command-hook` の追加/削除ロジックも含む。名前付き関数にするとテスト・差し替えがしやすい。
10. **グローバルな hook 登録の重複**
    `reskk-mode` 有効化のたびに無名 lambda を `window-selection-change-functions` へ追加する（無名関数のため重複登録され、無効化時にも解除されない）。
11. **その他**
    - `message` のデバッグ出力が多数残っている（`KEY:%d` 等はロード時にも出る）。
    - ファイルヘッダ規約が不統一（`;;; ends here` は overlay のみ）。
    - 名前の揺れ: `separater`、`reskk-is-*` の述語命名、`reskk-search-dictionary` のプレフィックス不一致 (`reskk-dictionary-*` ではない)。
    - `FULL-ALPHABET` は lighter / コメントにあるが `reskk-get-color` / `reskk-get-keymap` が未対応。

## 5. 改善の方向性

- 色 defcustom を `reskk-state.el`（または `reskk-customize.el`）へ移し、依存方向を `reskk → input → {tree, overlay, dictionary, state}` に一方向化する。
- `reskk-input.el` から変換・候補選択を `reskk-convert.el` に分離し、trie 検索後のフラグメント更新を共通関数にする。
- 状態遷移は `reskk-state.el` の API に一本化し、hook は名前付き関数にする。
- 辞書のロードを明示的な初期化にする。
- キーバインドを `reskk-keymap.el` にまとめる。
