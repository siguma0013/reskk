;;; reskk-tree-test.el --- Tests for reskk-tree -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'reskk-tree)

(ert-deftest reskk-tree-node-creation ()
  "ハッシュテーブルを子に持つノードを作成し、値と未消費文字は nil であること。"
  (let ((node (reskk-make-node)))
    (should (reskk-tree-node-p node))
    (should (hash-table-p (reskk-tree-node-children node)))
    (should-not (reskk-tree-node-value node))
    (should-not (reskk-tree-node-pending node))
    (should (zerop (hash-table-count (reskk-tree-node-children node))))))

(ert-deftest reskk-tree-node-insertion-creates-structure ()
  "文字ごとの層を作成し、末端に値を設定すること。
未消費文字は nil に設定されること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "abc" "result" nil)
    (let ((a-node (gethash ?a (reskk-tree-node-children root))))
      (should a-node)
      (let ((b-node (gethash ?b (reskk-tree-node-children a-node))))
        (should b-node)
        (let ((c-node (gethash ?c (reskk-tree-node-children b-node))))
          (should c-node)
          (should (equal (reskk-tree-node-value c-node) "result"))
          (should-not (reskk-tree-node-pending c-node)))))))

(ert-deftest reskk-tree-node-insertion-with-pending ()
  "未消費文字を指定して登録し、末端に値と pending を設定すること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "kk" "X" "k")
    (let ((k-node (gethash ?k (reskk-tree-node-children root))))
      (should k-node)
      (let ((final-node (gethash ?k (reskk-tree-node-children k-node))))
        (should final-node)
        (should (equal (reskk-tree-node-value final-node) "X"))
        (should (equal (reskk-tree-node-pending final-node) "k"))))))

(ert-deftest reskk-tree-node-insertion-overwrites ()
  "既存のキーに再度登録すると値と pending が上書きされること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "a" "first" nil)
    (should (equal (reskk-tree-node-value
                    (gethash ?a (reskk-tree-node-children root))) "first"))
    (reskk-insert-something-node root "a" "second" "p")
    (let ((a-node (gethash ?a (reskk-tree-node-children root))))
      (should (equal (reskk-tree-node-value a-node) "second"))
      (should (equal (reskk-tree-node-pending a-node) "p")))))

(ert-deftest reskk-tree-search-finds-registered-key ()
  "登録済みキーを検索すると、正しいノードが返ること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "test" "value" nil)
    (let ((found (reskk-find-something-node root "test")))
      (should found)
      (should (equal (reskk-tree-node-value found) "value")))))

(ert-deftest reskk-tree-search-returns-nil-for-completely-unregistered ()
  "完全に未登録のキーを検索すると nil が返ること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "abc" "result" nil)
    (should-not (reskk-find-something-node root "xyz"))))

(ert-deftest reskk-tree-search-intermediate-node-returns-node ()
  "中間ノードを検索すると、値がなくてもノードが返ること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "abc" "result" nil)
    (let ((a-node (reskk-find-something-node root "a"))
          (ab-node (reskk-find-something-node root "ab")))
      (should a-node)
      (should ab-node)
      (should-not (reskk-tree-node-value a-node))
      (should-not (reskk-tree-node-value ab-node)))))

(ert-deftest reskk-tree-is-leaf-identifies-terminal-nodes ()
  "子ノードを持たないノードは末端と判定されること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "a" "leaf-value" nil)
    (let ((a-node (gethash ?a (reskk-tree-node-children root))))
      (should (reskk-tree-is-leaf a-node)))))

(ert-deftest reskk-tree-is-leaf-identifies-branch-nodes ()
  "子ノードを持つノードは末端ではないと判定されること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "ab" "result" nil)
    (let ((a-node (gethash ?a (reskk-tree-node-children root))))
      (should-not (reskk-tree-is-leaf a-node)))))

(ert-deftest reskk-tree-is-leaf-on-root ()
  "空のルートノードは末端と判定されること。"
  (let ((root (reskk-make-node)))
    (should (reskk-tree-is-leaf root))))

(ert-deftest reskk-tree-multiple-siblings ()
  "同じレベルの複数の兄弟ノードが正しく管理されること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "apple" "1" nil)
    (reskk-insert-something-node root "apply" "2" nil)
    (reskk-insert-something-node root "banana" "3" nil)
    (should (equal (reskk-tree-node-value (reskk-find-something-node root "apple")) "1"))
    (should (equal (reskk-tree-node-value (reskk-find-something-node root "apply")) "2"))
    (should (equal (reskk-tree-node-value (reskk-find-something-node root "banana")) "3"))))

(ert-deftest reskk-tree-common-prefix-divergence ()
  "共通接頭辞を持つキーが正しく分岐されること。"
  (let ((root (reskk-make-node)))
    (reskk-insert-something-node root "cat" "1" nil)
    (reskk-insert-something-node root "car" "2" nil)
    (reskk-insert-something-node root "can" "3" nil)
    (let ((ca-node (gethash ?c (reskk-tree-node-children root))))
      (should (not (reskk-tree-is-leaf ca-node)))
      (let ((a-node (gethash ?a (reskk-tree-node-children ca-node))))
        (should (not (reskk-tree-is-leaf a-node)))
        (let ((t-node (gethash ?t (reskk-tree-node-children a-node)))
              (r-node (gethash ?r (reskk-tree-node-children a-node)))
              (n-node (gethash ?n (reskk-tree-node-children a-node))))
          (should (equal (reskk-tree-node-value t-node) "1"))
          (should (equal (reskk-tree-node-value r-node) "2"))
          (should (equal (reskk-tree-node-value n-node) "3")))))))

(ert-deftest reskk-tree-long-keys ()
  "長いキーを正しく登録・検索できること。"
  (let ((root (reskk-make-node))
        (long-key (make-string 100 ?x))
        (long-value "very-long-value"))
    (reskk-insert-something-node root long-key long-value nil)
    (should (equal (reskk-tree-node-value (reskk-find-something-node root long-key))
                   long-value))))

(ert-deftest reskk-tree-builtin-entries-are-searchable ()
  "組み込みデータがグローバルツリーに登録されていること。"
  (should (reskk-find-node "a"))
  (should (reskk-find-node "ka"))
  (should (reskk-find-node "nn"))
  (should (reskk-find-node "kya")))

(ert-deftest reskk-tree-builtin-double-consonants ()
  "ダブルコンソナント（kk, ss等）で小書き文字と pending が登録されていること。"
  (dolist (char '("k" "s" "t" "h" "m" "y" "r" "w" "g" "z" "d" "b" "p" "f" "j" "v"))
    (let ((double-key (concat char char)))
      (should (reskk-find-node double-key))
      (should (equal (reskk-tree-node-pending (reskk-find-node double-key)) char)))))

(ert-deftest reskk-tree-symbols-registered ()
  "記号が正しく登録されていること。"
  (should (reskk-find-node ","))
  (should (reskk-find-node "."))
  (should (reskk-find-node "["))
  (should (reskk-find-node "]")))

(provide 'reskk-tree-test)
;;; reskk-tree-test.el ends here
