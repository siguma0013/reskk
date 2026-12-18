;;; reskk-input.el --- SKK入力ロジック -*- lexical-binding: t; -*-

;;; Commentary:


;;; Code:
(require 'reskk-tree)
(require 'reskk-overlay)
(require 'reskk-dictionary)
(require 'reskk-state)

;; かな漢字変換中バッファ
(defvar-local reskk-convert-kanji-buffer nil)

;; 漢字変換選択肢リスト
(defvar-local reskk-input-options nil)

;; 漢字変換選択肢インデックス
(defvar-local reskk-input-option-index nil)

;; 漢字変換選択肢
(defvar-local reskk-input-option nil)

;; 送り仮名
(defvar-local reskk-input-okurigana nil)

;; フラグメントバッファ
(defvar-local reskk-input-fragment nil)

(defun reskk-insert-hiragana ()
  "ひらがな入力コマンド"
  (interactive)
  (reskk-insert-kana
    (lambda (node)
      (insert (reskk-tree-node-value node))
      )))

(defun reskk-insert-katakana ()
  "カタカナ入力コマンド"
  (interactive)
  (reskk-insert-kana
    (lambda (node)
      ;; ひらがな => カタカナ変換のために一度変数で受ける
      (let ((value (reskk-tree-node-value node)))
        ;; 変換して出力
        (insert (reskk-convert-hiragana-to-katakana value))
        ))))

;; オーバーレイ更新処理
(defun reskk-update-overlay ()
  (reskk-display-overlay-marker (reskk-get-marker))

  (reskk-display-overlay-option reskk-input-option)

  (let* ((fragment (concat (reskk-get-separater) reskk-input-fragment)))
    (message "DISPLAY-FRAGMENT:%s" fragment)
    ;; 表示するfragmentがseparaterと一緒だったら表示すべきものはない
    (reskk-display-overlay-fragment (if (string= fragment (reskk-get-separater)) nil fragment)))
  )

;; ローマ字→かなの1文字分の遷移(バッファや状態には触れない)
;; 戻り値は (確定ノード . 新しいfragment)。確定しないときノードはnil
(defun reskk-input-step (fragment char)
  (let* ((new-fragment (concat fragment char))
          (node (reskk-find-node new-fragment))) ; 木構造の検索結果
    (cond
      ((null node)                      ; ノードが取得できなかったとき
        (cons nil char))
      ((reskk-tree-is-leaf node)        ; ノードが末端のとき
        (cons node (reskk-tree-node-pending node)))
      (t                                ; ノードが途中のとき
        (cons nil new-fragment)))))

;; ひらがなorカタカナ入力関数
(defun reskk-insert-kana (call-back)
  (let* ((keycode last-command-event)       ; キーコード
          (char (char-to-string keycode))   ; 入力文字列
          (result (reskk-input-step reskk-input-fragment char)))
    (message "HIT: %d => %s" keycode char)

    (when (car result)
      (funcall call-back (car result)))
    (setq reskk-input-fragment (cdr result))
    )

  (reskk-update-overlay)
  )

;; 変換モード向け入力関数
(defun reskk-convert-insert ()
  (interactive)
  (message "[Re:skk-mode] reskk-convert-insert")

  (let* ((char (char-to-string last-command-event))
          (old-fragment reskk-input-fragment)
          (result (reskk-input-step old-fragment char)))

    (message "OLD-FRAGMENT:%s" old-fragment)
    (message "NEW-FRAGMENT:%s" (concat old-fragment char))

    (when (car result)
      (insert (reskk-tree-node-value (car result))))
    (setq reskk-input-fragment (cdr result))

    (when-let* ((is-auto-convert (and (reskk-is-convert-okurigana) (null reskk-input-fragment)))
                 (display-word (buffer-substring-no-properties (reskk-get-overlay-start) (point)))
                 (search-word (concat (substring display-word 0 -1) old-fragment)))
      ;; 自動変換のタイミング
      (message "AUTO-CONVERT")
      (message "DISPLAY-WORD:%s" display-word)
      (message "SEARCH-WORD:%s" search-word)

      ;; 状態遷移
      (reskk-state-select-event)

      ;; 辞書検索
      (setq reskk-input-options (reskk-search-dictionary search-word))

      ;; 送り仮名
      (setq reskk-input-okurigana (substring display-word -1 (length display-word)))

      (when reskk-input-options
        ;; 変換リストのインデックスの初期化
        (setq reskk-input-option-index 0)
        (setq reskk-input-option
          (concat
            (nth reskk-input-option-index reskk-input-options)
            reskk-input-okurigana
            )
          )
        )
      )
    )

  (reskk-update-overlay)
  )

(defun reskk-shift-insert ()
  (interactive)
  (message "[Re:skk-mode] reskk-shift-insert")

  (reskk-state-shift-event)

  (let* ((keycode last-command-event)       ; キーコード
          (char (char-to-string (reskk-convert-upper-to-lower keycode))) ; 入力文字列
          (result (reskk-input-step reskk-input-fragment char)))

    (when (car result)
      (insert (reskk-tree-node-value (car result))))
    (setq reskk-input-fragment (cdr result))

    (message "KEYCODE:%s" keycode)
    (message "CHAR:%s" char)
    (message "FRAGMENT:%s" reskk-input-fragment)
    )

  (reskk-update-overlay)
  )

(defun reskk-insert-convert-start ()
  (interactive)

  (when-let* ((search-word (buffer-substring-no-properties (reskk-get-overlay-start) (point))))
    ;; 状態遷移
    (reskk-state-select-event)

    ;; 辞書検索
    (setq reskk-input-options (reskk-search-dictionary search-word))

    (when reskk-input-options
      (setq reskk-input-option-index 0)
      (setq reskk-input-option (nth reskk-input-option-index reskk-input-options))
      )
    )

  (reskk-update-overlay)
  )

;; 漢字変換確定関数
(defun reskk-insert-convert-confirm ()
  (interactive)

  (let* ((end-marker (copy-marker (reskk-get-overlay-start))))
    ;; カーソルの挙動定義
    (set-marker-insertion-type end-marker t)

    ;; 文字列置換
    (replace-region-contents (reskk-get-overlay-start) (reskk-get-overlay-end)
      (lambda ()
        (set-marker end-marker (reskk-get-overlay-end))
        reskk-input-option))
    ;; カーソル移動
    (goto-char end-marker))

  (setq reskk-input-option nil)
  (setq reskk-input-okurigana nil)

  (reskk-reset-convert-state)
  (reskk-reset-overlay)
  )

;; 候補インデックスをdelta分移動する共通処理(範囲外なら何もしない)
(defun reskk-select-convert-by (delta)
  ;; 移動前のインデックスをログ出力
  (message "CURRENT-INDEX:%s" reskk-input-option-index)

  ;; 移動後のインデックスを算出
  (let ((new-index (+ reskk-input-option-index delta)))
    ;; 候補リストの範囲内のときだけ移動する
    (when (and (>= new-index 0) (< new-index (length reskk-input-options)))
      ;; 現在の候補インデックスを更新
      (setq reskk-input-option-index new-index)

      ;; 更新後のインデックスをログ出力
      (message "UPDATE-INDEX:%s" reskk-input-option-index)

      ;; 表示用候補を「選択中の候補 + 送り仮名」で再構築
      (setq reskk-input-option
        (concat
          ;; 選択中の候補
          (nth reskk-input-option-index reskk-input-options)
          ;; 送り仮名(無ければnil)
          reskk-input-okurigana
          )
        )
      )
    )

  ;; 範囲外でも表示は最新状態に更新
  (reskk-update-overlay)
  )

;; 次の候補を選択するコマンド
(defun reskk-select-next-convert ()
  (interactive)
  (message "[Re:skk-mode]reskk-select-next-convert")
  ;; インデックスを+1する
  (reskk-select-convert-by 1)
  )

;; 前の候補を選択するコマンド
(defun reskk-select-prev-convert ()
  (interactive)
  (message "[Re:skk-mode]reskk-select-prev-convert")
  ;; インデックスを-1する
  (reskk-select-convert-by -1)
  )

;; ひらがなをカタカナに変換する関数
(defun reskk-convert-hiragana-to-katakana (hiragana)
  (apply 'string
    (mapcar
      (lambda (char)
        (if (and (>= char #x3041) (<= char #x3096))
          (+ char (- #x30A1 #x3041))
          char
          )
        )
      (string-to-list hiragana))
    )
  )

;; アルファベットの大文字を小文字に変換する関数
(defun reskk-convert-upper-to-lower (char)
  (if (and (>= char ?A) (<= char ?Z))
    (+ char (- ?a ?A))
    char))

(defun reskk-backward-char ()
  "delete-backward-charのオーバーライド関数"
  (interactive)

  (if (> (length reskk-input-fragment) 0)
    ;; 変換中バッファに文字列がある時
    (let* ((fragment (substring reskk-input-fragment 0 -1)))
      (setq reskk-input-fragment fragment)
      (reskk-update-overlay))
    ;; 変換中バッファが空の時
    (call-interactively #'delete-backward-char)
    )
  )

;; 変換中バッファ削除関数
(defun reskk-clear-buffer ()
  (setq reskk-input-fragment nil)
  (reskk-update-overlay)
  )

(provide 'reskk-input)
