;;; reskk-convert.el --- かな漢字変換ロジック -*- lexical-binding: t; -*-

;;; Commentary:


;;; Code:
(require 'reskk-overlay)
(require 'reskk-dictionary)
(require 'reskk-state)

;; 漢字変換選択肢リスト
(defvar-local reskk-convert-options nil)

;; 漢字変換選択肢インデックス
(defvar-local reskk-convert-option-index nil)

;; 漢字変換選択肢
(defvar-local reskk-convert-option nil)

;; 送り仮名
(defvar-local reskk-convert-okurigana nil)

(defun reskk-convert-start (search-word &optional okurigana)
  (reskk-state-select-event)
  (setq reskk-convert-options (reskk-search-dictionary search-word))
  (setq reskk-convert-okurigana okurigana)
  (setq reskk-convert-option-index nil)
  (setq reskk-convert-option nil)
  (when reskk-convert-options
    (setq reskk-convert-option-index 0)
    (setq reskk-convert-option
      (concat (nth reskk-convert-option-index reskk-convert-options)
              reskk-convert-okurigana)))
  )

(defun reskk-convert-confirm ()
  (interactive)
  (let* ((end-marker (copy-marker (reskk-get-overlay-start))))
    ;; カーソルの挙動定義
    (set-marker-insertion-type end-marker t)

    ;; 文字列置換
    (replace-region-contents (reskk-get-overlay-start) (reskk-get-overlay-end)
      (lambda ()
        (set-marker end-marker (reskk-get-overlay-end))
        reskk-convert-option))
    ;; カーソル移動
    (goto-char end-marker))

  (setq reskk-convert-option nil)
  (setq reskk-convert-okurigana nil)

  (reskk-reset-convert-state)
  (reskk-reset-overlay)
  )

;; 候補インデックスをdelta分移動する共通処理(範囲外なら何もしない)
(defun reskk-convert-select-by (delta)
  ;; 移動前のインデックスをログ出力
  (message "CURRENT-INDEX:%s" reskk-convert-option-index)

  ;; 移動後のインデックスを算出
  (let ((new-index (and (numberp reskk-convert-option-index)
                        (+ reskk-convert-option-index delta))))
    ;; 候補リストの範囲内のときだけ移動する
    (when (and new-index
               (>= new-index 0)
               (< new-index (length reskk-convert-options)))
      ;; 現在の候補インデックスを更新
      (setq reskk-convert-option-index new-index)

      ;; 更新後のインデックスをログ出力
      (message "UPDATE-INDEX:%s" reskk-convert-option-index)

      ;; 表示用候補を「選択中の候補 + 送り仮名」で再構築
      (setq reskk-convert-option
        (concat
          ;; 選択中の候補
          (nth reskk-convert-option-index reskk-convert-options)
          ;; 送り仮名(無ければnil)
          reskk-convert-okurigana
          )
        )
      )
    )
  )

;; 次の候補を選択するコマンド
(defun reskk-convert-next ()
  (interactive)
  (message "[Re:skk-mode]reskk-convert-next")
  (reskk-convert-select-by 1)
  )

;; 前の候補を選択するコマンド
(defun reskk-convert-prev ()
  (interactive)
  (message "[Re:skk-mode]reskk-convert-prev")
  (reskk-convert-select-by -1)
  )

(provide 'reskk-convert)

;;; reskk-convert.el ends here
