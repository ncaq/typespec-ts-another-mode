;;; typespec-ts-another-mode.el --- Major mode for TypeSpec using tree-sitter  -*- lexical-binding: t; -*-

;; Copyright (C) 2024 ncaq.

;; Author: ncaq <ncaq@ncaq.net>
;; Maintainer: ncaq <ncaq@ncaq.net>
;; URL: https://github.com/ncaq/typespec-ts-another-mode

;; Package: typespec-ts-another-mode
;; Keywords: typespec languages tree-sitter

;; Package-Version: 2.0.0
;; Package-Requires: ((emacs "29.1"))

;; This file is not part of GNU Emacs.

;; This file is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation; either version 3, or (at your option)
;; any later version.

;; This file is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Major mode for [TypeSpec](https://typespec.io/) using [tree-sitter](https://tree-sitter.github.io/tree-sitter/).

;; This package was inspired by and includes code from the following project:
;; - [typespec](https://github.com/microsoft/typespec/)
;;   Copyright (c) Microsoft Corporation.
;;   Licensed under the [MIT License](https://github.com/microsoft/typespec/blob/12266404f18bdf42ac570b25ad17b92b99ca890a/LICENSE)
;; - [tree-sitter-typespec](https://github.com/happenslol/tree-sitter-typespec)
;;   Copyright (c) 2024 Hilmar Wiegand
;;   Licensed under the [MIT License](https://github.com/happenslol/tree-sitter-typespec/blob/0ee05546d73d8eb64635ed8125de6f35c77759fe/LICENSE)

;;; Code:

(require 'treesit)

(require 'c-ts-common)

;; Emacs 29 does not have this variable.
(defvar treesit-primary-parser)

(defcustom typespec-ts-another-mode-grammar
  '("https://github.com/happenslol/tree-sitter-typespec/")
  "URL or a cons cell of URL and revision.
Configuration for downloading and installing
the tree-sitter `typespec-ts-another-mode' grammar."
  :type '(choice (string :tag "URL")
           (cons :tag "URL and Revision"
             (string :tag "URL")
             (string :tag "Revision")))
  :group 'typespec-ts-another)

(defcustom typespec-ts-another-mode-comment-grammar
  '("https://github.com/stsewd/tree-sitter-comment/")
  "URL or a cons cell of URL and revision.
Configuration for downloading and installing
the tree-sitter `comment' grammar.
`typespec-ts-another-mode' uses it to highlight
tags and links inside comments."
  :type '(choice (string :tag "URL")
           (cons :tag "URL and Revision"
             (string :tag "URL")
             (string :tag "Revision")))
  :group 'typespec-ts-another)

(defcustom typespec-ts-another-mode-indent-offset 2
  "Number of spaces for each indentation step in `typespec-ts-another-mode'."
  :type 'integer
  :safe 'integerp
  :group 'typespec-ts-another)

(defvar typespec-ts-another-mode--syntax-table
  (let ((table (make-syntax-table)))
    ;; Taken from the cc-langs version
    (modify-syntax-entry ?_    "_"      table)
    (modify-syntax-entry ?\\   "\\"     table)
    (modify-syntax-entry ?+    "."      table)
    (modify-syntax-entry ?-    "."      table)
    (modify-syntax-entry ?=    "."      table)
    (modify-syntax-entry ?%    "."      table)
    (modify-syntax-entry ?<    "."      table)
    (modify-syntax-entry ?>    "."      table)
    (modify-syntax-entry ?&    "."      table)
    (modify-syntax-entry ?|    "."      table)
    (modify-syntax-entry ?\'   "\""     table)
    (modify-syntax-entry ?\240 "."      table)
    (modify-syntax-entry ?/    ". 124b" table)
    (modify-syntax-entry ?*    ". 23"   table)
    (modify-syntax-entry ?\n   "> b"    table)
    (modify-syntax-entry ?\^m  "> b"    table)
    (modify-syntax-entry ?$    "_"      table)
    (modify-syntax-entry ?`    "\""     table)
    table)
  "Syntax table for `typespec-ts-another-mode'.")

(defvar typespec-ts-another-mode--indent-rules
  `((typespec
      ((parent-is "source_file") column-0 0)
      ((node-is "}") parent-bol 0)
      ((node-is ")") parent-bol 0)
      ((node-is ">") parent-bol 0)
      ((node-is "]") parent-bol 0)
      ((and (parent-is "comment") c-ts-common-looking-at-star)
        c-ts-common-comment-start-after-first-star -1)
      ((parent-is "comment") prev-adaptive-prefix 0)
      ((parent-is "model_expression") parent-bol typespec-ts-another-mode-indent-offset)
      ((parent-is "tuple_expression") parent-bol typespec-ts-another-mode-indent-offset)
      ((parent-is "namespace_body") parent-bol typespec-ts-another-mode-indent-offset)
      ((parent-is "interface_body") parent-bol typespec-ts-another-mode-indent-offset)
      ((parent-is "union_body") parent-bol typespec-ts-another-mode-indent-offset)
      ((parent-is "enum_body") parent-bol typespec-ts-another-mode-indent-offset)
      ((parent-is "template_arguments") parent-bol typespec-ts-another-mode-indent-offset)
      ((parent-is "template_parameters") parent-bol typespec-ts-another-mode-indent-offset)
      ((parent-is "operation_arguments") parent-bol typespec-ts-another-mode-indent-offset)))
  "`typespec-ts-another-mode' Rules used for indentation.")

(defvar typespec-ts-another-mode--keyword-operator
  '("is" "extends" "valueof")
  "`typespec-ts-another-mode' @keyword.operator by query.")

(defvar typespec-ts-another-mode--keyword-type
  '("namespace" "model" "scalar" "interface" "enum" "union" "alias")
  "`typespec-ts-another-mode' @keyword.operator by query.")

(defvar typespec-ts-another-mode--keyword-function
  '("op" "fn" "dec")
  "`typespec-ts-another-mode' @keyword.function by query.")

(defvar typespec-ts-another-mode--keyword-modifier
  '("extern")
  "`typespec-ts-another-mode' @keyword.modifier by query.")

(defvar typespec-ts-another-mode--keyword-import
  '("import" "using")
  "`typespec-ts-another-mode' @keyword.import by query.")

(defvar typespec-ts-another-mode--punctuation-bracket
  '("(" ")" "{" "}" "<" ">" "[" "]")
  "`typespec-ts-another-mode' @punctuation.bracket by query.")

(defvar typespec-ts-another-mode--punctuation-delimiter
  '("," ";" "." ":")
  "`typespec-ts-another-mode' @punctuation.delimiter by query.")

(defvar typespec-ts-another-mode--operator
  '("|" "&" "=" "...")
  "`typespec-ts-another-mode' @operator by query.")

(defvar typespec-ts-another-mode--punctuation-special
  '("?")
  "`typespec-ts-another-mode' @punctuation.special by query.")

(defvar typespec-ts-another-mode--font-lock-settings
  (treesit-font-lock-rules
    :language 'typespec
    :feature 'type
    `([ (identifier_or_member_expression)
        (builtin_type)
        ]
       @font-lock-type-face
       (model_statement     name: (identifier) @font-lock-type-face)
       (union_statement     name: (identifier) @font-lock-type-face)
       (scalar_statement    name: (identifier) @font-lock-type-face)
       (interface_statement name: (identifier) @font-lock-type-face)
       (enum_statement      name: (identifier) @font-lock-type-face)
       (template_parameter  name: (identifier) @font-lock-type-face)
       (alias_statement     name: (identifier) @font-lock-type-face))

    :language 'typespec
    :feature 'operator
    `([,@typespec-ts-another-mode--operator] @font-lock-operator-face)

    :language 'typespec
    :feature 'keyword
    `([ ,@typespec-ts-another-mode--keyword-operator
        ,@typespec-ts-another-mode--keyword-type
        ,@typespec-ts-another-mode--keyword-function
        ,@typespec-ts-another-mode--keyword-modifier
        ,@typespec-ts-another-mode--keyword-import
        ]
       @font-lock-keyword-face)

    :language 'typespec
    :feature 'bracket
    `([,@typespec-ts-another-mode--punctuation-bracket] @font-lock-bracket-face)

    :language 'typespec
    :feature 'delimiter
    `( [,@typespec-ts-another-mode--punctuation-delimiter] @font-lock-delimiter-face
       [,@typespec-ts-another-mode--punctuation-special  ] @font-lock-misc-punctuation-face)

    :language 'typespec
    :feature 'comment
    `([(single_line_comment) (multi_line_comment)] @font-lock-comment-face)

    :language 'typespec
    :feature 'string
    `([(quoted_string_literal) (triple_quoted_string_literal)] @font-lock-string-face)

    :language 'typespec
    :feature 'constant
    `(((boolean_literal) @font-lock-constant-face)
       (enum_member name: (identifier) @font-lock-constant-face))

    :language 'typespec
    :feature 'number
    `([(decimal_literal) (hex_integer_literal) (binary_integer_literal)] @font-lock-number-face)

    :language 'typespec
    :feature 'escape-sequence
    `((escape_sequence) @font-lock-escape-face)

    :language 'typespec
    :feature 'attribute
    `( (decorator
         ("@") @font-lock-property-name-face
         name: (identifier_or_member_expression) @font-lock-property-name-face)
       (augment_decorator_statement     name: (identifier_or_member_expression) @font-lock-property-name-face)
       (decorator_declaration_statement name: (identifier) @font-lock-property-name-face))

    :language 'typespec
    :feature 'module
    `( (using_statement module: (identifier_or_member_expression) @font-lock-type-face)
       (namespace_statement name: (identifier_or_member_expression) @font-lock-type-face))

    :language 'typespec
    :feature 'variable-member
    `( (model_property name: (identifier) @font-lock-variable-name-face)
       (union_variant  name: (identifier) @font-lock-variable-name-face))

    :language 'typespec
    :feature 'variable-parameter
    `( (function_parameter name: (identifier) @font-lock-variable-use-face)
       (operation_arguments name: (identifier) @font-lock-variable-use-face))

    :language 'typespec
    :feature 'function
    `((operation_statement name: (identifier) @font-lock-function-name-face)))
  "Tree-sitter font-lock settings for `typespec-ts-another-mode'.")

(defun typespec-ts-another-mode--fontify-uri (node override start end &rest _)
  "Fontify the uri NODE of the `comment' language with the `link' face.
OVERRIDE, START and END are the same as the ones of
the capture functions of `treesit-font-lock-rules'.

The face never goes out of the comment where NODE starts.
When nothing separates a URL from the end of its comment
and the comment from the code after it,
NODE goes on into the next comment and covers the code between them."
  (let* ((node-start (treesit-node-start node))
          (comment-end (treesit-node-end (treesit-node-at node-start 'typespec)))
          (face-start (max start node-start))
          (face-end (min end (treesit-node-end node) comment-end)))
    (when (< face-start face-end)
      (treesit-fontify-with-override face-start face-end 'link override))))

(defvar typespec-ts-another-mode--comment-font-lock-settings
  (treesit-font-lock-rules
    :language 'comment
    :feature 'comment-tag
    ;; The host language already paints the whole comment.
    :override t
    `( (tag (name) @font-lock-warning-face)
       (tag (user) @font-lock-constant-face)
       (uri) @typespec-ts-another-mode--fontify-uri))
  "Tree-sitter font-lock settings for the `comment' language.
It is embedded in the comments of `typespec-ts-another-mode'.")

(defvar typespec-ts-another-mode--comment-range-query
  (treesit-query-compile
    'typespec
    '([(single_line_comment) (multi_line_comment)] @capture))
  "Tree-sitter query that captures the comments of `typespec-ts-another-mode'.
It follows the injection query of tree-sitter-typespec,
which parses the comments with the `comment' language.")

(defun typespec-ts-another-mode--comment-ranges ()
  "Return the ranges of all the comments of the buffer.
Each range also covers the whitespace character that follows the comment.
A parser reads its ranges as one continuous text,
so without a separator a token could go on into the next comment.
For example, a URL at the end of a comment would swallow
the `//' of the next comment and all the code between them."
  (mapcar
    (lambda (range)
      (let ((end (cdr range)))
        (cons (car range) (if (memq (char-after end) '(?\n ?\r ?\s ?\t)) (1+ end) end))))
    (treesit-query-range 'typespec typespec-ts-another-mode--comment-range-query)))

(defun typespec-ts-another-mode--update-comment-ranges (_beg _end)
  "Make the `comment' parser read all the comments of the buffer.
The region between _BEG and _END is ignored
and the ranges are always computed for the whole buffer.

This function is used instead of the `:embed' and `:host' keywords
of `treesit-range-rules' to keep the embedding private to font-lock.
With these keywords, Emacs 31 marks the embedded ranges with overlays,
and `treesit-node-at' without a language prefers the embedded parser there.
Then commands that expect a node of the host language,
such as `fill-paragraph' by `c-ts-common', stop working inside comments."
  (dolist (parser (treesit-parser-list nil 'comment))
    (treesit-parser-set-included-ranges
      parser
      (or (typespec-ts-another-mode--comment-ranges)
        ;; Without any range, the parser would read the whole buffer.
        `((,(point-min) . ,(point-min)))))))

(defvar typespec-ts-another-mode--range-settings
  (treesit-range-rules #'typespec-ts-another-mode--update-comment-ranges)
  "Tree-sitter range settings for `typespec-ts-another-mode'.")

(defvar typespec-ts-another-mode--font-lock-feature-list
  '( (comment comment-tag module variable-member)
     (keyword string escape-sequence)
     (constant identifier number pattern attribute type)
     (function bracket delimiter))
  "Tree-sitter font-lock feature list for `typespec-ts-another-mode'.")

;;;###autoload
(defun typespec-ts-another-mode-grammar-install ()
  "Install the tree-sitter grammars for `typespec-ts-another-mode'.
They are the `typespec' grammar and the `comment' grammar.
The `comment' grammar is optional,
so only a failure to install the `typespec' grammar is an error."
  (interactive)
  (let ((treesit-language-source-alist
          `( (typespec . ,(ensure-list typespec-ts-another-mode-grammar))
             (comment . ,(ensure-list typespec-ts-another-mode-comment-grammar)))))
    (treesit-install-language-grammar 'typespec)
    (treesit-install-language-grammar 'comment))
  (unless (treesit-ready-p 'typespec)
    (error "Tree-sitter for TypeSpec isn't available")))

(defun typespec-ts-another-mode--language-at-point (_point)
  "Return the language at _POINT, which is always `typespec'.
The `comment' language is embedded only for font-lock.
Indentation and the comment commands need the host language
even inside comments.
Without this function, Emacs 30 would take the language
of the most recently created parser, which is `comment',
and look for its indent rules."
  'typespec)

;;;###autoload
(define-derived-mode typespec-ts-another-mode prog-mode "TypeSpec"
  "Major mode for TypeSpec using tree-sitter."
  :syntax-table typespec-ts-another-mode--syntax-table
  :group 'typespec-ts-another

  (when (treesit-ready-p 'typespec)
    ;; Emacs can not guess the primary parser
    ;; when `treesit-range-settings' holds a function.
    (setq-local treesit-primary-parser (treesit-parser-create 'typespec))

    ;; Comments.
    (c-ts-common-comment-setup)

    ;; Font-lock.
    (setq-local treesit-font-lock-settings typespec-ts-another-mode--font-lock-settings)
    (setq-local treesit-font-lock-feature-list typespec-ts-another-mode--font-lock-feature-list)

    ;; Injections.
    ;; The `comment' grammar is optional.
    (when (treesit-ready-p 'comment t)
      (treesit-parser-create 'comment)
      (setq-local treesit-language-at-point-function #'typespec-ts-another-mode--language-at-point)
      (setq-local treesit-range-settings typespec-ts-another-mode--range-settings)
      (setq-local treesit-font-lock-settings
        (append treesit-font-lock-settings typespec-ts-another-mode--comment-font-lock-settings)))

    ;; Indent.
    (setq-local treesit-simple-indent-rules typespec-ts-another-mode--indent-rules)

    (treesit-major-mode-setup)

    ;; To compatible with typespec-ts-mode.
    (when (boundp 'typespec-ts-mode-hook)
      (run-hooks 'typespec-ts-mode-hook))))

;;; Top-level execute code.

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.tsp\\'" . typespec-ts-another-mode))

(provide 'typespec-ts-another-mode)

;;; typespec-ts-another-mode.el ends here
