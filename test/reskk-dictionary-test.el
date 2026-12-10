;;; reskk-dictionary-test.el --- Tests for reskk-dictionary -*- lexical-binding: t; -*-

(require 'ert)

;; ユーザー辞書に依存しないよう、一時ファイルを使ってライブラリを読み込む。
(defvar reskk-dictionary-file-path)
(let ((reskk-dictionary-file-path
       (make-temp-file "reskk-dictionary-bootstrap-" nil ".json")))
  (unwind-protect
      (progn
        (with-temp-file reskk-dictionary-file-path
          (insert "{}"))
        (require 'reskk-dictionary))
    (delete-file reskk-dictionary-file-path)))

(defun reskk-dictionary-test--parse-json (json-string)
  "テスト用の JSON を一時ファイルに書き込み、辞書として読み込む。"
  (let ((file-path (make-temp-file "reskk-dictionary-test-" nil ".json")))
    (unwind-protect
        (progn
          (with-temp-file file-path
            (insert json-string))
          (reskk-dictionary-parse file-path))
      (delete-file file-path))))

(ert-deftest reskk-dictionary-parse-json-object ()
  ;; テスト観点: JSON オブジェクトがハッシュテーブルへ変換されること。
  (let ((dictionary
         (reskk-dictionary-test--parse-json
          "{\"あ\":[\"亜\"],\"あい\":[\"哀\",\"愛\"]}")))
    (should (hash-table-p dictionary))
    ;; テスト観点: 単一候補のキーが正しく読み込まれること。
    (should (equal (gethash "あ" dictionary) '("亜")))
    ;; テスト観点: 複数候補の配列と日本語キーが正しく読み込まれること。
    (should (equal (gethash "あい" dictionary) '("哀" "愛")))))

(ert-deftest reskk-search-dictionary-returns-candidates ()
  ;; テスト観点: 登録済みキーは候補配列を返し、未登録キーは候補を返さないこと。
  (let ((reskk-dictionary
         (reskk-dictionary-test--parse-json
          "{\"あい\":[\"哀\",\"愛\"]}")))
    (should (equal (reskk-search-dictionary "あい") '("哀" "愛")))
    (should-not (reskk-search-dictionary "ないキー"))))

(provide 'reskk-dictionary-test)
