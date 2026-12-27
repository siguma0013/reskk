;;; reskk-input.el --- SKK入力ロジック -*- lexical-binding: t; -*-

;;; Commentary:


;;; Code:
(require 'reskk-tree)
(require 'reskk-overlay)
(require 'reskk-convert)
(require 'reskk-state)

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
          (result (reskk-input-step reskk-input-fragment char))) ; ローマ字→かな変換の結果

    (message "HIT: %d => %s" keycode char)

    ;; 末端ノードが見つかった場合
    (when (car result)
      (funcall call-back (car result)))

    ;; フラグメントバッファの更新
    (setq reskk-input-fragment (cdr result))
    )

  (reskk-update-overlay reskk-input-fragment nil)
  )

;; 変換モード向け入力関数
(defun reskk-convert-insert ()
  (interactive)
  (message "[Re:skk-mode] reskk-convert-insert")

  (let* ((char (char-to-string last-command-event)) ; 入力文字列
          (old-fragment reskk-input-fragment)       ; 旧フラグメント
          (result (reskk-input-step old-fragment char))) ; ローマ字→かな変換の結果

    (message "OLD-FRAGMENT:%s" old-fragment)
    (message "NEW-FRAGMENT:%s" (concat old-fragment char))

    ;; 末端ノードが見つかった場合
    (when (car result)
      (insert (reskk-tree-node-value (car result))))

    ;; フラグメントバッファの更新
    (setq reskk-input-fragment (cdr result))

    (when-let* ((is-auto-convert (and (reskk-is-convert-okurigana) (null reskk-input-fragment)))
                 (display-word (buffer-substring-no-properties (reskk-get-overlay-start) (point)))
                 (search-word (concat (substring display-word 0 -1) old-fragment)))
      ;; 自動変換のタイミング
      (message "AUTO-CONVERT")
      (message "DISPLAY-WORD:%s" display-word)
      (message "SEARCH-WORD:%s" search-word)

      (reskk-convert-start search-word
        (substring display-word -1 (length display-word)))
      )
    )

  (reskk-update-overlay reskk-input-fragment reskk-convert-option)
  )

;; モード切り替えタイムミング向け入力関数
(defun reskk-shift-insert ()
  (interactive)
  (message "[Re:skk-mode] reskk-shift-insert")

  (reskk-state-shift-event)

  (let* ((keycode last-command-event)   ; キーコード
          (char (char-to-string (reskk-convert-upper-to-lower keycode))) ; 入力文字列
          (result (reskk-input-step reskk-input-fragment char)) ; ローマ字→かな変換の結果
          (okurigana-first-fragment (or reskk-input-fragment char)) ; 送り仮名の1音目
          )

    ;; 末端ノードが見つかった場合
    (when (car result)
      ;; overlayの作成
      (reskk-display-overlay-marker (reskk-get-marker))
      ;; 文字の入力
      (insert (reskk-tree-node-value (car result))))

    ;; フラグメントバッファの更新
    (setq reskk-input-fragment (cdr result))

    ;; 送り仮名の自動変換
    (when-let* (
                 ;; モードの整合性確認
                 (is-auto-convert (and (reskk-is-convert-okurigana) (null reskk-input-fragment)))
                 ;; 表示文字列の取得
                 (display-word (buffer-substring-no-properties (reskk-get-overlay-start) (point)))
                 ;; 辞書検索キーワードの生成
                 (search-word (concat (substring display-word 0 -1) okurigana-first-fragment)))
      (reskk-convert-start search-word
        (substring display-word -1 (length display-word)))
      )
    )

  (reskk-update-overlay reskk-input-fragment reskk-convert-option)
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
      (reskk-update-overlay reskk-input-fragment nil))
    ;; 変換中バッファが空の時
    (call-interactively #'delete-backward-char)
    )
  )

;; 変換中バッファ削除関数
(defun reskk-clear-buffer ()
  (setq reskk-input-fragment nil)
  (reskk-update-overlay reskk-input-fragment reskk-convert-option)
  )

(provide 'reskk-input)
