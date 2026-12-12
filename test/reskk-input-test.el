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
                 (lambda () (push '(update) calls))))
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
                 (lambda () (cl-incf updates))))
        (reskk-insert-kana (lambda (node) (setq received node)))
        (should (eq received node))
        (should (= updates 1))))))

(ert-deftest reskk-input-update-overlay-displays-current-values ()
  "マーカー・候補・区切り付き未確定文字を順に表示すること。
未確定文字と区切りが nil または空文字の場合の表示値も確認すること。"
  (dolist (case '(("k" "*" "*k") (nil "*" nil) ("" nil "")
                  (nil "" nil)
                  ("n" nil "n")))
    (let ((reskk-input-fragment (nth 0 case))
          (reskk-input-option "候補")
          (calls nil))
      (cl-letf (((symbol-function 'reskk-get-marker) (lambda () "▽"))
                ((symbol-function 'reskk-get-separater) (lambda () (nth 1 case)))
                ((symbol-function 'reskk-display-overlay-marker)
                 (lambda (value) (push (list 'marker value) calls)))
                ((symbol-function 'reskk-display-overlay-option)
                 (lambda (value) (push (list 'option value) calls)))
                ((symbol-function 'reskk-display-overlay-fragment)
                 (lambda (value) (push (list 'fragment value) calls))))
        (reskk-update-overlay)
        (should (equal (nreverse calls)
                       (list '(marker "▽") '(option "候補")
                             (list 'fragment (nth 2 case)))))))))

(ert-deftest reskk-input-convert-auto-select-with-okurigana ()
  "送り仮名の入力完了時に検索語を組み立て、自動的に候補を検索すること。
候補ありでは先頭に送り仮名を付け、候補なしでは既存の選択値を維持すること。"
  (dolist (candidates '(("書" "描") nil))
    (with-temp-buffer
      (insert "か")
      (let ((last-command-event ?u)
            (reskk-input-fragment "k")
            (reskk-input-options '("old"))
            (reskk-input-option-index 7)
            (reskk-input-option "old")
            (reskk-input-okurigana nil)
            (node (make-reskk-tree-node :value "く"))
            (calls nil))
        (cl-letf (((symbol-function 'reskk-find-node)
                   (lambda (key) (should (equal key "ku")) node))
                  ((symbol-function 'reskk-tree-is-leaf) (lambda (_) t))
                  ((symbol-function 'reskk-is-convert-okurigana) (lambda () t))
                  ((symbol-function 'reskk-get-overlay-start) (lambda () (point-min)))
                  ((symbol-function 'reskk-state-select-event)
                   (lambda () (push '(select) calls)))
                  ((symbol-function 'reskk-search-dictionary)
                   (lambda (key) (push (list 'search key) calls) candidates))
                  ((symbol-function 'reskk-update-overlay)
                   (lambda () (push '(update) calls))))
          (reskk-convert-insert)
          (should (equal (buffer-string) "かく"))
          (should-not reskk-input-fragment)
          (should (equal reskk-input-options candidates))
          (should (equal reskk-input-okurigana "く"))
          (should (equal reskk-input-option-index (if candidates 0 7)))
          (should (equal reskk-input-option (if candidates "書く" "old")))
          (should (equal (nreverse calls) '((select) (search "かk") (update)))))))))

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
                ((symbol-function 'reskk-state-select-event)
                 (lambda () (push 'select calls)))
                ((symbol-function 'reskk-search-dictionary)
                 (lambda (_) (push 'search calls)))
                ((symbol-function 'reskk-update-overlay)
                 (lambda () (push 'update calls))))
        (reskk-convert-insert)
        (should (equal (buffer-string) "っ"))
        (should (equal reskk-input-fragment "k"))
        (should (equal calls '(update)))))))

(ert-deftest reskk-input-convert-start-searches-overlay-region ()
  "オーバーレイ開始位置からポイントまでを辞書検索すること。
候補の有無による選択値の変化、呼び出し順序、バッファが変わらないことを確認すること。"
  (dolist (candidates '(("愛" "藍") nil))
    (with-temp-buffer
      (insert "前あい後")
      (goto-char 4)
      (let ((reskk-input-options '("old"))
            (reskk-input-option-index 7)
            (reskk-input-option "old")
            (calls nil))
        (cl-letf (((symbol-function 'reskk-get-overlay-start) (lambda () 2))
                  ((symbol-function 'reskk-state-select-event)
                   (lambda () (push '(select) calls)))
                  ((symbol-function 'reskk-search-dictionary)
                   (lambda (key) (push (list 'search key) calls) candidates))
                  ((symbol-function 'reskk-update-overlay)
                   (lambda () (push '(update) calls))))
          (reskk-insert-convert-start)
          (should (equal reskk-input-options candidates))
          (should (equal reskk-input-option-index (if candidates 0 7)))
          (should (equal reskk-input-option (if candidates "愛" "old")))
          (should (equal (nreverse calls) '((select) (search "あい") (update))))
          (should (equal (buffer-string) "前あい後")))))))

(ert-deftest reskk-input-select-candidates-and-boundaries ()
  "送り仮名を維持して候補を前後に移動すること。
両端では移動せず、移動できない場合も表示を更新すること。"
  (with-temp-buffer
    (let ((reskk-input-options '("書" "描" "掻"))
          (reskk-input-option-index 0)
          (reskk-input-option "書く")
          (reskk-input-okurigana "く")
          (updates 0))
      (cl-letf (((symbol-function 'reskk-update-overlay)
                 (lambda () (cl-incf updates))))
        (reskk-select-prev-convert)
        (should (equal (list reskk-input-option-index reskk-input-option) '(0 "書く")))
        (reskk-select-next-convert)
        (should (equal (list reskk-input-option-index reskk-input-option) '(1 "描く")))
        (reskk-select-next-convert)
        (reskk-select-next-convert)
        (should (equal (list reskk-input-option-index reskk-input-option) '(2 "掻く")))
        (reskk-select-prev-convert)
        (should (equal (list reskk-input-option-index reskk-input-option) '(1 "描く")))
        (should (= updates 5))))))

(ert-deftest reskk-input-select-candidate-without-okurigana ()
  "送り仮名がない候補も前後に選択できること。"
  (let ((reskk-input-options '("愛" "藍"))
        (reskk-input-option-index 0)
        (reskk-input-option "愛")
        (reskk-input-okurigana nil))
    (cl-letf (((symbol-function 'reskk-update-overlay) #'ignore))
      (reskk-select-next-convert)
      (should (equal reskk-input-option "藍"))
      (reskk-select-prev-convert)
      (should (equal reskk-input-option "愛")))))

(ert-deftest reskk-input-confirm-replaces-region-and-resets ()
  "異なる長さの候補で変換範囲のみを置換し、末尾にポイントを移すこと。
選択値と送り仮名を消去し、候補一覧とインデックスは維持した上で
状態と表示をリセットすること。"
  (dolist (option '("愛" "長い候補"))
    (with-temp-buffer
      (insert "前あい後")
      (goto-char (point-max))
      (let ((reskk-input-option option)
            (reskk-input-okurigana "い")
            (reskk-input-options '("愛" "藍"))
            (reskk-input-option-index 1)
            (calls nil))
        (cl-letf (((symbol-function 'reskk-get-overlay-start) (lambda () 2))
                  ((symbol-function 'reskk-get-overlay-end) (lambda () 4))
                  ((symbol-function 'reskk-reset-convert-state)
                   (lambda () (push (list 'state reskk-input-option
                                          reskk-input-okurigana) calls)))
                  ((symbol-function 'reskk-reset-overlay)
                   (lambda () (push '(overlay) calls))))
          (reskk-insert-convert-confirm)
          (should (equal (buffer-string) (concat "前" option "後")))
          (should (= (point) (+ 2 (length option))))
          (should-not reskk-input-option)
          (should-not reskk-input-okurigana)
          (should (equal reskk-input-options '("愛" "藍")))
          (should (= reskk-input-option-index 1))
          (should (equal (nreverse calls) '((state nil nil) (overlay)))))))))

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
                   (lambda () (cl-incf updates))))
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
               (lambda () (setq seen reskk-input-fragment))))
      (reskk-clear-buffer)
      (should-not reskk-input-fragment)
      (should-not seen))))

(provide 'reskk-input-test)
;;; reskk-input-test.el ends here
