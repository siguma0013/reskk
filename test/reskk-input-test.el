;;; reskk-input-test.el --- Tests for reskk-input -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)

;; 辞書の初期化時にユーザーのファイルを参照しない。
(defvar reskk-dictionary-file-path)
(let ((reskk-dictionary-file-path
       (make-temp-file "reskk-input-bootstrap-" nil ".json")))
  (unwind-protect
      (progn
        (with-temp-file reskk-dictionary-file-path
          (insert "{}"))
        (require 'reskk-input))
    (delete-file reskk-dictionary-file-path)))

(defun reskk-input-test--input-result (command fragment event kind value pending)
  "COMMAND の入力結果と外部呼び出しを、指定されたノードの条件で返す。"
  (with-temp-buffer
    (let ((reskk-input-fragment fragment)
          (last-command-event event)
          (node (make-reskk-tree-node :value value :pending pending))
          (calls nil))
      (cl-letf (((symbol-function 'reskk-find-node)
                 (lambda (key)
                   (push (list 'find key) calls)
                   (unless (eq kind 'missing) node)))
                ((symbol-function 'reskk-tree-is-leaf)
                 (lambda (found)
                   (should (eq found node))
                   (eq kind 'leaf)))
                ((symbol-function 'reskk-state-shift-event)
                 (lambda () (push '(shift) calls)))
                ((symbol-function 'reskk-is-convert-okurigana)
                 (lambda () nil))
                ((symbol-function 'reskk-update-overlay)
                 (lambda (&rest _) (push '(update) calls))))
        (funcall command)
        (list (buffer-string) reskk-input-fragment (nreverse calls))))))

(ert-deftest reskk-input-kana-node-branches ()
  "各入力コマンドが検索結果に応じて文字列と未確定文字を更新すること。
大文字入力では状態遷移後に小文字で検索し、カタカナ入力では出力を変換する。
ノードなしでは今回の文字を残し、中間ノードでは入力を連結して保持する。
末端ノードでは文字を挿入し、pending があれば次の入力に引き継ぐこと。"
  (dolist (command '(reskk-insert-hiragana reskk-insert-katakana
                     reskk-convert-insert reskk-shift-insert))
    (let ((event (if (eq command 'reskk-shift-insert) ?A ?a))
          (prefix (if (eq command 'reskk-shift-insert) '((shift)) nil))
          (output (if (eq command 'reskk-insert-katakana) "ッ" "っ")))
      (should (equal (reskk-input-test--input-result
                      command "k" event 'missing nil nil)
                     (list "" "a" (append prefix '((find "ka") (update))))))
      (should (equal (reskk-input-test--input-result
                      command "k" event 'branch nil nil)
                     (list "" "ka" (append prefix '((find "ka") (update))))))
      (should (equal (reskk-input-test--input-result
                      command "k" event 'leaf "っ" "k")
                     (list output "k"
                           (append prefix '((find "ka") (update))))))
      (should (equal (reskk-input-test--input-result
                      command nil event 'leaf "あ" nil)
                     (list (if (eq command 'reskk-insert-katakana) "ア" "あ")
                           nil (append prefix '((find "a") (update)))))))))

(ert-deftest reskk-input-kana-callback-receives-leaf ()
  "末端ノードをコールバック関数に渡し、表示を一度更新すること。"
  (with-temp-buffer
    (let ((last-command-event ?a)
          (reskk-input-fragment nil)
          (node (make-reskk-tree-node))
          (received nil)
          (updates 0))
      (cl-letf (((symbol-function 'reskk-find-node) (lambda (_) node))
                ((symbol-function 'reskk-tree-is-leaf) (lambda (_) t))
                ((symbol-function 'reskk-update-overlay)
                 (lambda (&rest _) (cl-incf updates))))
        (reskk-insert-kana (lambda (node) (setq received node)))
        (should (eq received node))
        (should (= updates 1))))))

(ert-deftest reskk-input-update-overlay-displays-current-values ()
  "マーカー・候補・区切り付き未確定文字を順に表示すること。
未確定文字と区切りが nil または空文字の場合の表示値も確認すること。"
  (dolist (case '(("k" "*" "*k") (nil "*" nil) ("" nil "")
                  (nil "" nil)
                  ("n" nil "n")))
    (let ((calls nil))
      (cl-letf (((symbol-function 'reskk-get-marker) (lambda () "▽"))
                ((symbol-function 'reskk-get-separater) (lambda () (nth 1 case)))
                ((symbol-function 'reskk-display-overlay-marker)
                 (lambda (value) (push (list 'marker value) calls)))
                ((symbol-function 'reskk-display-overlay-option)
                 (lambda (value) (push (list 'option value) calls)))
                ((symbol-function 'reskk-display-overlay-fragment)
                 (lambda (value) (push (list 'fragment value) calls))))
        (reskk-update-overlay (nth 0 case) "候補")
        (should (equal (nreverse calls)
                       (list '(marker "▽") '(option "候補")
                             (list 'fragment (nth 2 case)))))))))

(ert-deftest reskk-input-convert-auto-select-with-okurigana ()
  "送り仮名の入力完了時に検索語と送り仮名を変換境界へ渡すこと。"
  (with-temp-buffer
    (insert "か")
    (let ((last-command-event ?u)
          (reskk-input-fragment "k")
          (node (make-reskk-tree-node :value "く"))
          (calls nil))
      (cl-letf (((symbol-function 'reskk-find-node)
                 (lambda (key) (should (equal key "ku")) node))
                ((symbol-function 'reskk-tree-is-leaf) (lambda (_) t))
                ((symbol-function 'reskk-is-convert-okurigana) (lambda () t))
                ((symbol-function 'reskk-get-overlay-start) (lambda () (point-min)))
                ((symbol-function 'reskk-convert-start)
                 (lambda (word &optional okurigana)
                   (push (list 'start word okurigana) calls)))
                ((symbol-function 'reskk-update-overlay)
                 (lambda (&rest _) (push '(update) calls))))
        (reskk-convert-insert)
        (should (equal (buffer-string) "かく"))
        (should-not reskk-input-fragment)
        (should (equal (nreverse calls) '((start "かk" "く") (update))))))))

(ert-deftest reskk-input-convert-does-not-auto-select-with-pending-fragment ()
  "送り仮名入力中でも未確定文字が残る場合は自動変換しないこと。"
  (with-temp-buffer
    (let ((last-command-event ?k)
          (reskk-input-fragment "k")
          (node (make-reskk-tree-node :value "っ" :pending "k"))
          (calls nil))
      (cl-letf (((symbol-function 'reskk-find-node) (lambda (_) node))
                ((symbol-function 'reskk-tree-is-leaf) (lambda (_) t))
                ((symbol-function 'reskk-is-convert-okurigana) (lambda () t))
                ((symbol-function 'reskk-convert-start)
                 (lambda (&rest _) (push 'start calls)))
                ((symbol-function 'reskk-update-overlay)
                 (lambda (&rest _) (push 'update calls))))
        (reskk-convert-insert)
        (should (equal (buffer-string) "っ"))
        (should (equal reskk-input-fragment "k"))
        (should (equal calls '(update)))))))

(ert-deftest reskk-input-character-conversion-boundaries ()
  "変換対象の境界文字だけを変換し、対象外と空文字をそのまま扱うこと。"
  (should (equal (reskk-convert-hiragana-to-katakana "ぁあゖ ゔゝA")
                 "ァアヶ ヴゝA"))
  (should (equal (reskk-convert-hiragana-to-katakana "") ""))
  (dolist (case '((?A . ?a) (?Z . ?z) (?a . ?a) (?@ . ?@)
                  (?\[ . ?\[) (?あ . ?あ)))
    (should (= (reskk-convert-upper-to-lower (car case)) (cdr case)))))

(ert-deftest reskk-input-backward-char-handles-fragment-and-buffer ()
  "未確定文字があれば末尾を削り、なければバッファの文字を削ること。
表示更新は未確定文字を削った場合のみ行うこと。"
  (dolist (fragment '("ka" "" nil))
    (with-temp-buffer
      (insert "文字")
      (let ((reskk-input-fragment fragment)
            (updates 0))
        (cl-letf (((symbol-function 'reskk-update-overlay)
                   (lambda (&rest _) (cl-incf updates))))
          (reskk-backward-char)
          (if (equal fragment "ka")
              (progn
                (should (equal reskk-input-fragment "k"))
                (should (equal (buffer-string) "文字"))
                (should (= updates 1)))
            (should (equal reskk-input-fragment fragment))
            (should (equal (buffer-string) "文"))
            (should (= updates 0))))))))

(ert-deftest reskk-input-clear-buffer-updates-overlay ()
  "未確定文字を消去してから表示を更新すること。"
  (let ((reskk-input-fragment "abc")
        (seen 'not-called))
    (cl-letf (((symbol-function 'reskk-update-overlay)
               (lambda (&rest _) (setq seen reskk-input-fragment))))
      (reskk-clear-buffer)
      (should-not reskk-input-fragment)
      (should-not seen))))

(provide 'reskk-input-test)
;;; reskk-input-test.el ends here
