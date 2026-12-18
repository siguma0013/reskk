;;; reskk-log.el --- ログ出力 -*- lexical-binding: t; -*-

;;; Commentary:
;; メッセージ中に変数の値を出力するには、書式指定子と引数を使う:
;; (reskk-log-debug "STATE:%s" reskk-state)

;;; Code:

(defgroup reskk-log nil
  "Re:SKK のログ出力設定."
  :group 'applications)

(defcustom reskk-log-level 'off
  "出力する最小ログレベル。off の場合はログを出力しない。"
  :type '(choice (const :tag "出力しない" off)
                 (const :tag "Debug 以上" debug)
                 (const :tag "Info 以上" info)
                 (const :tag "Warn 以上" warn)
                 (const :tag "Error のみ" error))
  :group 'reskk-log)

(defconst reskk-log-app-tag "Re:SKK"
  "ログに付加するアプリケーションタグ.")

(defconst reskk-log--levels '((debug . 0)
                              (info . 1)
                              (warn . 2)
                              (error . 3)
                              (off . 4)))

(defun reskk-log--write (level format-string arguments)
  "LEVEL が設定された出力レベル以上の場合にログを出力する。
FORMAT-STRING と ARGUMENTS は `format' に渡される。"
  (let ((level-value (cdr (assq level reskk-log--levels)))
        (threshold (cdr (assq reskk-log-level reskk-log--levels))))
    (when (and level-value threshold (>= level-value threshold))
      (message "[%s][%s] %s"
               reskk-log-app-tag
               (upcase (symbol-name level))
               (apply #'format format-string arguments)))))

(defun reskk-log-debug (format-string &rest arguments)
  "FORMAT-STRING と ARGUMENTS を Debug レベルで出力する。"
  (reskk-log--write 'debug format-string arguments))

(defun reskk-log-info (format-string &rest arguments)
  "FORMAT-STRING と ARGUMENTS を Info レベルで出力する。"
  (reskk-log--write 'info format-string arguments))

(defun reskk-log-warn (format-string &rest arguments)
  "FORMAT-STRING と ARGUMENTS を Warn レベルで出力する。"
  (reskk-log--write 'warn format-string arguments))

(defun reskk-log-error (format-string &rest arguments)
  "FORMAT-STRING と ARGUMENTS を Error レベルで出力する。"
  (reskk-log--write 'error format-string arguments))

(provide 'reskk-log)
;;; reskk-log.el ends here
