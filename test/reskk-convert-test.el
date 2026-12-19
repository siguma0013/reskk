;;; reskk-convert-test.el --- Tests for reskk-convert -*- lexical-binding: t; -*-

(require 'ert)

;; ユーザー辞書に依存しないよう、一時ファイルを使ってライブラリを読み込む。
(defvar reskk-dictionary-file-path)
(let ((reskk-dictionary-file-path
       (make-temp-file "reskk-convert-bootstrap-" nil ".json")))
  (unwind-protect
      (progn
        (with-temp-file reskk-dictionary-file-path
          (insert "{}"))
        (require 'reskk-convert))
    (delete-file reskk-dictionary-file-path)))

(ert-deftest reskk-convert-start-initializes-candidates ()
  "候補検索結果の先頭を選択し、送り仮名を表示候補に付けること。"
  (with-temp-buffer
    (let ((calls nil))
      (cl-letf (((symbol-function 'reskk-state-select-event)
                 (lambda () (push 'select calls)))
                ((symbol-function 'reskk-search-dictionary)
                 (lambda (word)
                   (push (list 'search word) calls)
                   '("書" "描"))))
        (reskk-convert-start "か" "く")
        (should (equal reskk-convert-options '("書" "描")))
        (should (= reskk-convert-option-index 0))
        (should (equal reskk-convert-option "書く"))
        (should (equal reskk-convert-okurigana "く"))
        (should (equal (nreverse calls) '(select (search "か"))))))))

(ert-deftest reskk-convert-start-clears-selection-without-candidates ()
  "候補がない検索で前回の選択候補やインデックスを残さないこと。"
  (with-temp-buffer
    (let ((reskk-convert-options '("古い候補"))
          (reskk-convert-option-index 3)
          (reskk-convert-option "古い候補")
          (reskk-convert-okurigana "い"))
      (cl-letf (((symbol-function 'reskk-state-select-event) #'ignore)
                ((symbol-function 'reskk-search-dictionary) (lambda (_) nil)))
        (reskk-convert-start "未知")
        (should-not reskk-convert-options)
        (should-not reskk-convert-option-index)
        (should-not reskk-convert-option)
        (should-not reskk-convert-okurigana)))))

(ert-deftest reskk-convert-selects-candidates-with-boundaries ()
  "候補を前後に移動し、送り仮名を保ち、リスト境界では移動しないこと。"
  (with-temp-buffer
    (let ((reskk-convert-options '("書" "描" "掻"))
          (reskk-convert-option-index 0)
          (reskk-convert-option "書く")
          (reskk-convert-okurigana "く"))
      (reskk-convert-prev)
      (should (equal (list reskk-convert-option-index reskk-convert-option)
                     '(0 "書く")))
      (reskk-convert-next)
      (should (equal (list reskk-convert-option-index reskk-convert-option)
                     '(1 "描く")))
      (reskk-convert-next)
      (reskk-convert-next)
      (should (equal (list reskk-convert-option-index reskk-convert-option)
                     '(2 "掻く")))
      (reskk-convert-prev)
      (should (equal (list reskk-convert-option-index reskk-convert-option)
                     '(1 "描く"))))))

(ert-deftest reskk-convert-select-without-candidates-is-safe ()
  "候補が選択されていない場合でも前後移動でエラーにならないこと。"
  (with-temp-buffer
    (reskk-convert-next)
    (reskk-convert-prev)
    (should-not reskk-convert-option)))

(ert-deftest reskk-convert-confirm-replaces-region-and-resets ()
  "変換範囲だけを候補で置換し、カーソル・状態・オーバーレイをリセットすること。"
  (dolist (option '("愛" "長い候補"))
    (with-temp-buffer
      (insert "前あい後")
      (goto-char (point-max))
      (let ((reskk-convert-option option)
            (reskk-convert-okurigana "い")
            (reskk-convert-options '("愛" "藍"))
            (reskk-convert-option-index 1)
            (calls nil))
        (cl-letf (((symbol-function 'reskk-get-overlay-start) (lambda () 2))
                  ((symbol-function 'reskk-get-overlay-end) (lambda () 4))
                  ((symbol-function 'reskk-reset-convert-state)
                   (lambda () (push (list 'state reskk-convert-option
                                          reskk-convert-okurigana) calls)))
                  ((symbol-function 'reskk-reset-overlay)
                   (lambda () (push '(overlay) calls))))
          (reskk-convert-confirm)
          (should (equal (buffer-string) (concat "前" option "後")))
          (should (= (point) (+ 2 (length option))))
          (should-not reskk-convert-option)
          (should-not reskk-convert-okurigana)
          (should (equal reskk-convert-options '("愛" "藍")))
          (should (= reskk-convert-option-index 1))
          (should (equal (nreverse calls) '((state nil nil) (overlay)))))))))

(provide 'reskk-convert-test)
;;; reskk-convert-test.el ends here
