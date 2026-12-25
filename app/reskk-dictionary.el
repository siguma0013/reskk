;;; reskk-dictionary.el --- 辞書管理 -*- lexical-binding: t; -*-

;;; Commentary:


;;; Code:
(require 'json)

(defcustom reskk-dictionary-file-path "~/.emacs.d/reskk.json"
  "辞書ファイルのパス"
  :type 'file
  :group 'reskk-mode)

(defvar reskk-dictionary (make-hash-table :test 'equal))

;; 辞書ファイルのパース関数
(defun reskk-dictionary-parse (file-path)
  "Parse the JSON dictionary at FILE-PATH and return it as a hash table."
  (with-temp-buffer
    (insert-file-contents file-path)
    (json-parse-buffer :object-type 'hash-table
                       :array-type 'list
                       :null-object nil
                       :false-object :json-false)))

;; 辞書検索関数
(defun reskk-search-dictionary (key)
  (gethash key reskk-dictionary))

(defun reskk-load-dictionary ()
  "設定された辞書ファイルを読み込み、現在の辞書を置き換える。"
  (interactive)
  (setq reskk-dictionary (reskk-dictionary-parse reskk-dictionary-file-path)))

(provide 'reskk-dictionary)
