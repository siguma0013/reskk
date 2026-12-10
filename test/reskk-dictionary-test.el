;;; reskk-dictionary-test.el --- Tests for reskk-dictionary -*- lexical-binding: t; -*-

(require 'ert)

;; Load the library with a temporary file so tests do not depend on a user's dictionary.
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
  (let ((file-path (make-temp-file "reskk-dictionary-test-" nil ".json")))
    (unwind-protect
        (progn
          (with-temp-file file-path
            (insert json-string))
          (reskk-dictionary-parse file-path))
      (delete-file file-path))))

(ert-deftest reskk-dictionary-parse-json-object ()
  (let ((dictionary
         (reskk-dictionary-test--parse-json
          "{\"あ\":[\"亜\"],\"あい\":[\"哀\",\"愛\"]}")))
    (should (hash-table-p dictionary))
    (should (equal (gethash "あ" dictionary) '("亜")))
    (should (equal (gethash "あい" dictionary) '("哀" "愛")))))

(ert-deftest reskk-search-dictionary-returns-candidates ()
  (let ((reskk-dictionary
         (reskk-dictionary-test--parse-json
          "{\"あい\":[\"哀\",\"愛\"]}")))
    (should (equal (reskk-search-dictionary "あい") '("哀" "愛")))
    (should-not (reskk-search-dictionary "ないキー"))))

(provide 'reskk-dictionary-test)
