;;; reskk-log-test.el --- Tests for reskk-log -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'reskk-log)

(ert-deftest reskk-log-level-methods-format-output ()
  "各メソッドのログレベルと変数値を含む出力形式を確認する。"
  (let ((reskk-log-level 'debug)
        (messages nil))
    (cl-letf (((symbol-function 'message)
               (lambda (format-string &rest arguments)
                 (push (apply #'format format-string arguments) messages))))
      (reskk-log-debug "state=%s" 'HIRAGANA)
      (reskk-log-info "started")
      (reskk-log-warn "missing=%s" "entry")
      (reskk-log-error "failed"))
    (should (equal (nreverse messages)
                   '("[Re:SKK][DEBUG] state=HIRAGANA"
                     "[Re:SKK][INFO] started"
                     "[Re:SKK][WARN] missing=entry"
                     "[Re:SKK][ERROR] failed")))))

(ert-deftest reskk-log-level-filters-below-threshold ()
  "設定したログレベル以上のみ出力する。"
  (let ((reskk-log-level 'warn)
        (messages nil))
    (cl-letf (((symbol-function 'message)
               (lambda (format-string &rest arguments)
                 (push (apply #'format format-string arguments) messages))))
      (reskk-log-debug "debug")
      (reskk-log-info "info")
      (reskk-log-warn "warn")
      (reskk-log-error "error"))
    (should (equal (nreverse messages)
                   '("[Re:SKK][WARN] warn"
                     "[Re:SKK][ERROR] error")))))

(ert-deftest reskk-log-is-disabled-by-default ()
  "既定ではログを出力しない。"
  (let ((messages nil))
    (cl-letf (((symbol-function 'message)
               (lambda (format-string &rest arguments)
                 (push (apply #'format format-string arguments) messages))))
      (reskk-log-debug "debug")
      (reskk-log-error "error"))
    (should (eq reskk-log-level 'off))
    (should-not messages)))

(provide 'reskk-log-test)
;;; reskk-log-test.el ends here
