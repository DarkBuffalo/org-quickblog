;;; org-quickblog-test.el --- Tests for org-quickblog -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'org-quickblog)

(ert-deftest org-quickblog-test-gallery-build ()
  (skip-unless (and (executable-find "magick") (require 'org-thtml nil t)))
  (org-quickblog-test--with-blog
    (let* ((org-publish-project-alist nil)
           (org-publish-timestamp-directory
            (expand-file-name ".timestamps/" org-quickblog-base-directory))
           (album (expand-file-name "gallery/nature/" org-quickblog-base-directory))
           (source (expand-file-name "photo.png" album))
           (output (expand-file-name "gallery/" org-quickblog-publish-directory)))
      (make-directory album t)
      (should (zerop (call-process "magick" nil nil nil "-size" "32x16" "xc:red"
                                   "-set" "comment" "private" source)))
      (with-temp-file (expand-file-name "index.org" album) (insert "#+TITLE: Nature\n"))
      (with-temp-file (expand-file-name "index.org" org-quickblog-base-directory)
        (insert "#+TITLE: Home\nHello\n"))
      (org-quickblog-build t)
      (should (file-regular-p (expand-file-name "index.html" output)))
      (should (file-regular-p (expand-file-name "nature/index.html" output)))
      (should-not (file-exists-p (expand-file-name "nature/photo.png" output)))
      (let ((images (directory-files (expand-file-name "_media" output) t "\\.jpg$")))
        (should images)
        (dolist (image images)
          (with-temp-buffer
            (should (zerop (call-process "magick" nil t nil "identify" "-quiet" "-format" "%[comment]" image)))
            (should (equal (buffer-string) "")))))
      (org-quickblog-build)
      (delete-file source)
      (org-quickblog-build)
      (should-not (file-exists-p (expand-file-name "index.html" output)))
      (should-not (directory-files (expand-file-name "_media" output) nil "\\.jpg$")))))

(ert-deftest org-quickblog-test-papermod-search-page ()
  (let ((themes (expand-file-name "../quickblog-themes" org-quickblog--package-directory)))
    (skip-unless (and (require 'org-thtml nil t)
                      (file-directory-p (expand-file-name "papermod/templates" themes))))
    (org-quickblog-test--with-blog
      (let ((org-quickblog-theme 'papermod)
            (org-quickblog-themes-directory themes)
            (org-publish-timestamp-directory
             (expand-file-name ".timestamps/" org-quickblog-base-directory)))
        (with-temp-file (expand-file-name "index.org" org-quickblog-base-directory)
          (insert "#+TITLE: Home\nHello\n"))
        (with-temp-file (expand-file-name "posts/test.org" org-quickblog-base-directory)
          (insert "#+TITLE: Test\nHello\n"))
        (org-quickblog-build t)
        (with-temp-buffer
          (insert-file-contents (expand-file-name "search.html" org-quickblog-publish-directory))
          (should (search-forward "data-qb-search-page" nil t))
          (goto-char (point-min))
          (should (search-forward "quickblog-features.js" nil t)))
        (with-temp-buffer
          (insert-file-contents (expand-file-name "index.html" org-quickblog-publish-directory))
          (should (search-forward "data-qb-theme-toggle" nil t))
          (should (search-forward "search.html" nil t)))))))

(ert-deftest org-quickblog-test-curl-unicode-path ()
  (let* ((dir (make-temp-file "quickblog-test-" t))
         (file (expand-file-name "écran.html" dir))
         (system-type 'windows-nt)
         staged)
    (unwind-protect
        (progn
          (with-temp-file file (insert "Contenu"))
          (cl-letf (((symbol-function 'call-process-region)
                     (lambda (_start _end program _delete _buffer _display &rest args)
                       (should (equal program "curl"))
                       (let ((upload (cadr (member "--upload-file" args))))
                         (should (string-prefix-p "quickblog-upload-" upload))
                         (setq staged (expand-file-name upload default-directory))
                         (should (file-regular-p staged))
                         (should (equal (with-temp-buffer (insert-file-contents staged) (buffer-string))
                                        "Contenu")))
                       0)))
            (should (zerop (org-quickblog--curl-upload file "ftp://example.org/test" "" nil))))
          (should-not (file-exists-p staged)))
      (delete-directory dir t))))

(ert-deftest org-quickblog-test-publish-deploys-only-after-build ()
  (let ((org-quickblog-ftp-url "ftp://example.org/public_html/") calls)
    (cl-letf (((symbol-function 'org-quickblog--ensure-blog) #'ignore)
              ((symbol-function 'org-quickblog-build)
               (lambda (&optional force) (push (list 'build force) calls)))
              ((symbol-function 'org-quickblog-deploy-ftp)
               (lambda () (push 'ftp calls))))
      (org-quickblog-publish t)
      (should (equal (reverse calls) '((build t) ftp)))
      (setq calls nil)
      (cl-letf (((symbol-function 'org-quickblog-build)
                 (lambda (&optional _) (error "Build failed"))))
        (should-error (org-quickblog-publish))
        (should-not calls)))))

(ert-deftest org-quickblog-test-publish-requires-ftp ()
  (let ((org-quickblog-ftp-url nil))
    (cl-letf (((symbol-function 'org-quickblog--ensure-blog) #'ignore)
              ((symbol-function 'org-quickblog-build)
               (lambda (&optional _) (error "Unexpected build"))))
      (should-error (org-quickblog-publish) :type 'user-error))))

(ert-deftest org-quickblog-test-giscus ()
  (org-quickblog-test--with-blog
    (let* ((org-quickblog-giscus '(:repo "owner/blog" :repo-id "R_id"
                                  :category "Announcements" :category-id "C_id"))
           (source (expand-file-name "posts/test.org" org-quickblog-base-directory))
           (output (expand-file-name "test.html" org-quickblog-publish-directory)))
      (with-temp-file source (insert "#+TITLE: Test\n"))
      (with-temp-file output
        (insert "<html><head></head><body><article>Article"
                "<div id=\"footnotes\">Notes</div></article>"
                "<footer>Site</footer></body></html>"))
      (org-quickblog--enrich-page "test.html" source)
      (org-quickblog--enrich-page "test.html" source)
      (with-temp-buffer
        (insert-file-contents output)
        (should (search-forward "id=\"footnotes\"" nil t))
        (should (search-forward "qb-giscus-start" nil t))
        (should (search-forward "data-repo=\"owner/blog\"" nil t))
        (should (search-forward "</article>" nil t))
        (should (search-forward "<footer>" nil t))
        (goto-char (point-min))
        (should (search-forward "qb-giscus-start" nil t))
        (should-not (search-forward "qb-giscus-start" nil t)))
      (with-temp-file source (insert "#+TITLE: Test\n#+GISCUS: no\n"))
      (org-quickblog--enrich-page "test.html" source)
      (with-temp-buffer
        (insert-file-contents output)
        (should-not (search-forward "qb-giscus-start" nil t))))))

(ert-deftest org-quickblog-test-ftp-credentials-and-files ()
  (should (equal (org-quickblog--curl-quote "a\"b\\c") "\"a\\\"b\\\\c\""))
  (should-error (org-quickblog--curl-quote "a\nb") :type 'user-error)
  (org-quickblog-test--with-blog
    (with-temp-file (expand-file-name "index.html" org-quickblog-publish-directory)
      (insert "site"))
    (with-temp-file (expand-file-name ".quickblog-manifest.json" org-quickblog-publish-directory)
      (insert "{}"))
    (should (equal (mapcar #'file-name-nondirectory
                           (org-quickblog--ftp-files org-quickblog-publish-directory))
                   '("index.html")))))

(defun org-quickblog-test--load-template (name)
  "Return a simple generated-page form for tests with a mocked exporter."
  (if (equal name "navigation.html")
      '(concat "<nav class=\"quickblog-navigation\" data-qb-index=\""
               (org-quickblog--output-name "search-index.json")
               "\" data-qb-version=\""
               (org-quickblog--output-name "build-version.txt") "\"></nav>")
    '(concat "<html><head><title>" title
             "</title></head><body>" (org-quickblog--navigation-html root)
             contents "</body></html>")))

(ert-deftest org-quickblog-test-generated-page-thtml ()
  (skip-unless (require 'org-thtml nil t))
  (org-quickblog-test--with-blog
    (let ((dir (expand-file-name "templates" org-quickblog-base-directory)))
      (with-temp-file (expand-file-name "archives.html" dir)
        (insert "<html><head>{{:include header.html}}</head><body>"
                "{{:include head.html}}<h1>{{title}}</h1>{{contents}}"
                "{{:include footer.html}}</body></html>"))
      (with-temp-file (expand-file-name "header.html" dir)
        (insert "<title>{{title}}</title>"))
      (with-temp-file (expand-file-name "head.html" dir)
        (insert "<nav>{{root}}</nav>"))
      (with-temp-file (expand-file-name "footer.html" dir)
        (insert "{{:if title}}<footer>{{format-time-string \"%Y\" date}}</footer>{{:endif}}"))
      (let ((html (org-quickblog--index-page "Archives" "<ul></ul>" "")))
        (should (string-match-p "<title>Archives</title>" html))
        (should (string-match-p "<nav></nav>" html))
        (should (string-match-p "<footer>[0-9]+</footer>" html))
        (should-not (string-match-p "{{" html))))))

(defun org-quickblog-test--export-with-navigation (original args)
  "Simulate a template's navigation when using the HTML test backend."
  (let* ((file (apply original 'html args))
         (root (file-relative-name org-quickblog-publish-directory
                                   (file-name-directory file)))
         (root (if (equal root "./") "" (file-name-as-directory root))))
    (with-temp-buffer
      (insert-file-contents file)
      (goto-char (point-min))
      (when (search-forward "</body>" nil t)
        (replace-match (concat (org-quickblog--navigation-html root) "</body>") t t))
      (write-region (point-min) (point-max) file nil 'silent))
    file))

(ert-deftest org-quickblog-test-custom-navigation-and-list-templates ()
  (org-quickblog-test--with-blog
    (org-quickblog-create-templates)
    (let ((dir (expand-file-name "templates" org-quickblog-base-directory))
          (org-quickblog-navigation '(("Accueil" . "index.html")))
          (org-quickblog-theme 'test-theme))
      (with-temp-file (expand-file-name "navigation.html" dir)
        (insert "<aside>{{links}}</aside>"))
      (with-temp-file (expand-file-name "navigation-link.html" dir)
        (insert "<b><a href=\"{{url}}\">{{label}}</a></b>"))
      (with-temp-file (expand-file-name "tag.html" dir)
        (insert "<section>{{title}}|{{root}}|{{contents}}</section>"))
      (should (equal (org-quickblog--navigation-html "../")
                     "<aside><b><a href=\"../index.html\">Accueil</a></b></aside>"))
      (should (equal (org-quickblog--index-page "A & B" "<ul></ul>" "../" "tag.html")
                     "<section>A &amp; B|../|<ul></ul></section>")))))

(defmacro org-quickblog-test--with-blog (&rest body)
  (declare (indent 0))
  `(let* ((org-quickblog-base-directory (make-temp-file "quickblog-test-" t))
          (org-quickblog-theme 'test-theme)
          (org-quickblog-themes-directory
           (expand-file-name "tests/fixtures"
                             (file-name-directory (locate-library "org-quickblog"))))
          (org-quickblog-publish-directory
           (expand-file-name "www" org-quickblog-base-directory)))
     (unwind-protect
         (progn (org-quickblog-create-directories) ,@body)
       (delete-directory org-quickblog-base-directory t))))

(ert-deftest org-quickblog-test-github-workflow ()
  (org-quickblog-test--with-blog
    (let ((org-quickblog-github-repository "example/quickblog")
          (org-quickblog-github-thtml-repository "example/thtml")
          (org-quickblog-github-themes-repository "example/themes")
          (workflow (expand-file-name ".github/workflows/publish.yml" org-quickblog-base-directory))
          (script (expand-file-name ".github/build.el" org-quickblog-base-directory)))
      (org-quickblog-create-github-workflow)
      (should (file-regular-p workflow))
      (should (file-regular-p script))
      (with-temp-buffer
        (insert-file-contents workflow)
        (should (search-forward "actions/checkout@v6" nil t))
        (should (search-forward "actions/configure-pages@v6" nil t))
        (should (search-forward "example/themes" nil t))
        (should (search-forward "actions/deploy-pages@v4" nil t)))
      (with-temp-buffer
        (insert-file-contents script)
        (should (search-forward "org-quickblog-build t" nil t)))
      (should-error (org-quickblog-create-github-workflow) :type 'user-error)
      (should-error (org-quickblog--github-repository-value
                     "invalid;command" nil nil "") :type 'user-error))))

(ert-deftest org-quickblog-test-missing-index ()
  (org-quickblog-test--with-blog
    (should-error (org-quickblog--validate-config) :type 'user-error)
    (org-quickblog-create-index)
    (should (file-regular-p (expand-file-name "index.org" org-quickblog-base-directory)))
    (should-error (org-quickblog-create-index) :type 'user-error)
    (should (progn (org-quickblog--validate-config) t))))

(ert-deftest org-quickblog-test-preview-waits-after-failure ()
  (let ((org-quickblog--source-snapshot nil)
        (attempts 0))
    (cl-letf (((symbol-function 'org-quickblog--source-snapshot) (lambda () '(changed)))
              ((symbol-function 'org-quickblog-build)
               (lambda () (cl-incf attempts) (error "Missing source"))))
      (org-quickblog--check-and-rebuild)
      (org-quickblog--check-and-rebuild)
      (should (= attempts 1)))))

(ert-deftest org-quickblog-test-native-navigation-template ()
  (skip-unless (require 'org-thtml nil t))
  (org-quickblog-test--with-blog
    (org-quickblog-create-templates)
    (let ((org-quickblog-navigation '(("A & B" . "index.html")
                                      ("RSS" . "feed.xml")
                                      ("Externe" . "https://example.org")))
          (org-quickblog--feed-output "quickblog-feed.xml"))
      (let ((html (org-quickblog--navigation-html "../")))
        (should (string-match-p "href=\"../index.html\">A &amp; B" html))
        (should (string-match-p "href=\"../quickblog-feed.xml\"" html))
        (should (string-match-p "href=\"https://example.org\"" html))
        (should-not (string-match-p "{{" html))))))

(ert-deftest org-quickblog-test-layered-theme ()
  (skip-unless (require 'org-thtml nil t))
  (org-quickblog-test--with-blog
    (let* ((org-quickblog-theme 'minimal)
           (org-quickblog-themes-directory nil)
           (theme (expand-file-name "themes/minimal" org-quickblog-base-directory))
           (templates (expand-file-name "templates" theme))
           (local (expand-file-name "templates/partials" org-quickblog-base-directory)))
      (make-directory (expand-file-name "partials" templates) t)
      (make-directory local t)
      (with-temp-file (expand-file-name "archives.html" templates)
        (insert "{{:include partials/header.html}} {{contents}}"))
      (with-temp-file (expand-file-name "partials/header.html" templates)
        (insert "{{:include menu.html}}"))
      (with-temp-file (expand-file-name "partials/menu.html" templates)
        (insert "Theme menu"))
      (with-temp-file (expand-file-name "menu.html" local)
        (insert "Local menu"))
      (should (equal (org-quickblog--index-page "Archives" "Body" "")
                     "Local menu Body"))
      (delete-file (expand-file-name "menu.html" local))
      (should (equal (org-quickblog--index-page "Archives" "Body" "")
                     "Theme menu Body"))
      (org-quickblog-create-templates)
      (should (file-exists-p (expand-file-name "templates/archives.html"
                                              org-quickblog-base-directory)))
      (should (file-exists-p (org-quickblog--resolve-template "archives.html"))))))

(ert-deftest org-quickblog-test-theme-publication ()
  (skip-unless (require 'org-thtml nil t))
  (org-quickblog-test--with-blog
    (let* ((org-quickblog-theme 'minimal)
           (org-quickblog-themes-directory nil)
           (org-publish-project-alist nil)
           (org-publish-cache nil)
           (org-publish-timestamp-directory
            (expand-file-name ".timestamps/" org-quickblog-base-directory))
           (source (expand-file-name
                    "tests/fixtures/test-theme"
                    (file-name-directory (locate-library "org-quickblog"))))
           (target (expand-file-name "themes/minimal" org-quickblog-base-directory)))
      (copy-directory source target nil t t)
      (org-quickblog-create-templates)
      (org-quickblog-create-sample-content)
      (org-quickblog-build)
      (should (file-regular-p (expand-file-name "css/minimal.css" org-quickblog-publish-directory)))
      (should (file-regular-p (expand-file-name "archives.html" org-quickblog-publish-directory)))
      (with-temp-buffer
        (insert-file-contents (expand-file-name "archives.html" org-quickblog-publish-directory))
        (should (search-forward "class=\"quickblog-navigation\"" nil t))
        (should-not (search-forward "{{" nil t))))))

(ert-deftest org-quickblog-test-initialization-preserves-files ()
  (org-quickblog-test--with-blog
    (let ((file (expand-file-name "index.org" org-quickblog-base-directory)))
      (with-temp-file file (insert "Mon contenu"))
      (org-quickblog-create-templates)
      (org-quickblog--install-feature-assets)
      (org-quickblog-create-sample-content)
      (org-quickblog-create-sample-content)
      (should (equal (with-temp-buffer
                       (insert-file-contents file)
                       (buffer-string))
                     "Mon contenu")))))

(ert-deftest org-quickblog-test-new-post-rejects-collision ()
  (org-quickblog-test--with-blog
    (let ((file (expand-file-name
                 (format "posts/%s-test.org" (format-time-string "%Y-%m-%d"))
                 org-quickblog-base-directory)))
      (with-temp-file file (insert "Existant"))
      (should-error (org-quickblog-new-post "Test") :type 'user-error)
      (should (equal (with-temp-buffer
                       (insert-file-contents file)
                       (buffer-string))
                     "Existant")))))

(ert-deftest org-quickblog-test-drafts-are-not-exported ()
  (org-quickblog-test--with-blog
    (let ((file (expand-file-name "posts/test.org" org-quickblog-base-directory))
          (calls 0))
      (with-temp-file file (insert "#+TITLE: Test\n#+DRAFT: t\n"))
      (cl-letf (((symbol-function 'org-publish-org-to)
                 (lambda (&rest _) (cl-incf calls))))
        (org-quickblog-publish-to-html nil file org-quickblog-publish-directory)
        (should (zerop calls))
        (with-temp-file file (insert "#+TITLE: Test\n#+DRAFT: nil\n"))
        (org-quickblog-publish-to-html nil file org-quickblog-publish-directory)
        (should (= calls 1))))))

(ert-deftest org-quickblog-test-clean-protects-sources ()
  (org-quickblog-test--with-blog
    (should (org-quickblog--safe-clean-directory-p org-quickblog-publish-directory))
    (should-not (org-quickblog--safe-clean-directory-p org-quickblog-base-directory))
    (should-not (org-quickblog--safe-clean-directory-p
                 (expand-file-name "posts" org-quickblog-base-directory)))
    (should-not (org-quickblog--safe-clean-directory-p (expand-file-name "~")))
    (let ((org-quickblog-publish-directory org-quickblog-base-directory))
      (should-error (org-quickblog-clean) :type 'user-error))))

(ert-deftest org-quickblog-test-ui-metadata ()
  (org-quickblog-test--with-blog
    (let ((file (expand-file-name "posts/test.org" org-quickblog-base-directory)))
      (with-temp-file file
        (insert "#+title: Test\n#+date: 2026-01-01\n#+keywords: emacs, org\n#+draft: t\n"))
      (let ((post (car (org-quickblog--get-posts))))
        (should (equal (plist-get post :title) "Test"))
        (should (equal (plist-get post :tags) '("emacs" "org")))
        (should (plist-get post :draft)))
      (with-temp-file file (insert "#+TAGS: :one:two:\n"))
      (should (equal (plist-get (org-quickblog--parse-post file) :tags)
                     '("one" "two"))))))

(ert-deftest org-quickblog-test-watcher-detects-deletions ()
  (org-quickblog-test--with-blog
    (let ((file (expand-file-name "posts/test.org" org-quickblog-base-directory)))
      (with-temp-file file (insert "Test"))
      (let ((org-quickblog--source-snapshot (org-quickblog--source-snapshot)))
        (should-not (org-quickblog--files-changed-p))
        (delete-file file)
        (should (org-quickblog--files-changed-p))))))

(ert-deftest org-quickblog-test-index-and-static-projects ()
  (org-quickblog-test--with-blog
    (let ((org-publish-project-alist nil))
      (dolist (name '("index.org" "other.org" "images/test.svg" "images/test.webp"))
        (with-temp-file (expand-file-name name org-quickblog-base-directory)
          (insert "Test")))
      (cl-letf (((symbol-function 'org-quickblog--require-org-thtml) #'ignore)
                ((symbol-function 'templated-html-load-template) #'ignore)
                ((symbol-function 'org-quickblog--load-template) #'org-quickblog-test--load-template)
                ((symbol-function 'templated-html--byte-compile) #'ignore))
        (org-quickblog-setup-project))
      (let ((index (org-publish-get-base-files
                    (assoc "org-quickblog-index" org-publish-project-alist)))
            (static (org-publish-get-base-files
                     (assoc "org-quickblog-static" org-publish-project-alist))))
        (should (= (length index) 1))
        (should (equal (file-name-nondirectory (car index)) "index.org"))
        (should (member "test.svg" (mapcar #'file-name-nondirectory static)))
        (should (member "test.webp" (mapcar #'file-name-nondirectory static)))))))

(ert-deftest org-quickblog-test-preview-selects-current-line ()
  (org-quickblog-test--with-blog
    (let ((file (expand-file-name "posts/test.org" org-quickblog-base-directory))
          opened)
      (with-temp-file file (insert "#+TITLE: Test\n"))
      (with-temp-buffer
        (insert (propertize "Test" 'org-quickblog-file "test.org"))
        (goto-char (point-min))
        (cl-letf (((symbol-function 'org-quickblog-build)
                   (lambda (&rest _)
                     (let ((dir (expand-file-name "posts" org-quickblog-publish-directory)))
                       (make-directory dir t)
                       (with-temp-file (expand-file-name "test.html" dir) (insert "HTML")))))
                  ((symbol-function 'browse-url-of-file)
                   (lambda (path) (setq opened path))))
          (call-interactively #'org-quickblog-preview-post)))
      (should (equal opened
                     (expand-file-name "posts/test.html" org-quickblog-publish-directory))))))

(ert-deftest org-quickblog-test-preview-selected ()
  (should (eq (lookup-key org-quickblog-mode-map (kbd "p"))
              #'org-quickblog-preview-start))
  (should (eq (lookup-key org-quickblog-mode-map (kbd "v")) #'undefined))
  (with-temp-buffer
    (insert "Header\n" (propertize "Article" 'org-quickblog-file "test.org") "\n")
    (goto-char (point-min))
    (should-error (org-quickblog-preview-selected) :type 'user-error)
    (forward-line 1)
    (let (selected)
      (cl-letf (((symbol-function 'org-quickblog-preview-post)
                 (lambda (post) (setq selected post))))
        (org-quickblog-preview-selected))
      (should (equal selected '(:file "test.org"))))))

(ert-deftest org-quickblog-test-incremental-publish-and-prune ()
  (org-quickblog-test--with-blog
    (let* ((org-publish-project-alist nil)
           (org-publish-timestamp-directory
            (expand-file-name ".timestamps/" org-quickblog-base-directory))
           (post (expand-file-name "posts/test.org" org-quickblog-base-directory))
           (output (expand-file-name "posts/test.html" org-quickblog-publish-directory))
           (unmanaged (expand-file-name "manual.html" org-quickblog-publish-directory))
           (original (symbol-function 'org-publish-org-to))
           version first-html
           (exports 0))
      (with-temp-file (expand-file-name "index.org" org-quickblog-base-directory)
        (insert "#+TITLE: Index\nHello\n"))
      (with-temp-file post (insert "#+TITLE: Test\nHello\n"))
      (with-temp-file unmanaged (insert "Keep"))
      (cl-letf (((symbol-function 'org-quickblog--require-org-thtml) #'ignore)
                ((symbol-function 'templated-html-load-template) #'ignore)
                ((symbol-function 'org-quickblog--load-template) #'org-quickblog-test--load-template)
                ((symbol-function 'templated-html--byte-compile) #'ignore)
                ((symbol-function 'org-publish-org-to)
                 (lambda (_backend &rest args)
                   (cl-incf exports)
                   (org-quickblog-test--export-with-navigation original args))))
        (org-quickblog-build)
        (should (file-exists-p output))
        (let ((source (expand-file-name "sources/posts/test.org" org-quickblog-publish-directory))
              (metadata (org-quickblog-post-metadata post nil)))
          (should (file-regular-p source))
          (should (equal (with-temp-buffer (insert-file-contents source) (buffer-string))
                         (with-temp-buffer (insert-file-contents post) (buffer-string))))
          (should (string-match-p "../sources/posts/test.org" metadata))
          (should (string-match-p "download" metadata)))
        (setq version (with-temp-buffer
                        (insert-file-contents
                         (expand-file-name "build-version.txt" org-quickblog-publish-directory))
                        (buffer-string)))
        (let ((html (with-temp-buffer (insert-file-contents output) (buffer-string))))
          (setq first-html html)
          (should (string-match-p "quickblog-navigation" html))
          (should (string-match-p "og:image" html))
          (should (file-exists-p (expand-file-name "search-index.json" org-quickblog-publish-directory))))
        (should (> exports 0))
        (setq exports 0)
        (org-quickblog-build)
        (should (zerop exports))
        (let* ((second (with-temp-buffer (insert-file-contents output) (buffer-string)))
               (mismatch (cl-mismatch first-html second)))
          (when mismatch
            (error "HTML mismatch %d: %S / %S" mismatch
                   (substring first-html (max 0 (- mismatch 30)) (min (length first-html) (+ mismatch 60)))
                   (substring second (max 0 (- mismatch 30)) (min (length second) (+ mismatch 60))))))
        (should (equal version
                       (with-temp-buffer
                         (insert-file-contents
                          (expand-file-name "build-version.txt" org-quickblog-publish-directory))
                         (buffer-string))))
        (with-temp-buffer
          (insert-file-contents output)
          (goto-char (point-min))
          (should (search-forward "<!-- qb-head-start -->" nil t))
          (should-not (search-forward "<!-- qb-head-start -->" nil t)))
        (with-temp-file (expand-file-name "templates/page.html" org-quickblog-base-directory)
          (insert "Changed template"))
        (org-quickblog-build)
        (should (> exports 0))
        (delete-file post)
        (cl-letf (((symbol-function 'org-publish-project)
                   (lambda (&rest _) (error "Build failed"))))
          (should-error (org-quickblog-build))
          (should (file-exists-p output)))
        (org-quickblog-build)
        (should-not (file-exists-p output))
        (should-not (file-exists-p
                     (expand-file-name "sources/posts/test.org" org-quickblog-publish-directory)))
        (should (file-exists-p unmanaged))))))

(ert-deftest org-quickblog-test-ui-filters-and-draft-status ()
  (let* ((posts '((:title "Emacs Lisp" :file "one.org" :tags ("code") :draft t)
                  (:title "Org Guide" :file "two.org" :tags ("org") :draft nil)))
         (org-quickblog--ui-state '(:filter-draft draft :filter-tag nil :query nil)))
    (should (equal (org-quickblog--filter-posts posts) (list (car posts))))
    (setq org-quickblog--ui-state '(:filter-draft ready :filter-tag "org" :query "GUIDE"))
    (should (equal (org-quickblog--filter-posts posts) (list (cadr posts))))
    (setq org-quickblog--ui-state '(:filter-draft nil :filter-tag nil :query "["))
    (should-not (org-quickblog--filter-posts posts))
    (let ((status (aref (cadr (org-quickblog--entry (car posts))) 3)))
      (should (equal status "Brouillon"))
      (should (eq (get-text-property 0 'face status) 'org-quickblog-draft-face)))))

(ert-deftest org-quickblog-test-clear-ui-filters ()
  (let ((org-quickblog--ui-state
         '(:sort-method date :filter-draft draft :filter-tag "code" :query "test")))
    (cl-letf (((symbol-function 'org-quickblog-refresh) #'ignore))
      (org-quickblog-clear-filters))
    (should-not (plist-get org-quickblog--ui-state :filter-draft))
    (should-not (plist-get org-quickblog--ui-state :filter-tag))
    (should-not (plist-get org-quickblog--ui-state :query))
    (should (eq (plist-get org-quickblog--ui-state :sort-method) 'date))))

(ert-deftest org-quickblog-test-transient-menu ()
  (require 'org-quickblog-menu)
  (should (eq (lookup-key org-quickblog-mode-map (kbd "m")) #'org-quickblog-menu))
  (dolist (key '("n" "e" "j" "k" "p" "P" "D" "F"))
    (should (transient-get-suffix 'org-quickblog--menu key))))

(ert-deftest org-quickblog-test-menu-style-selection ()
  (let ((org-quickblog-menu-style 'dashboard)
        opened)
    (cl-letf (((symbol-function 'org-quickblog-menu) (lambda () (setq opened t)))
              ((symbol-function 'org-quickblog--read-menu-style) (lambda (&rest _) 'transient)))
      (org-quickblog--open-menu-style)
      (should-not opened)
      (setq org-quickblog-menu-style 'ask)
      (org-quickblog--open-menu-style)
      (should opened)
      (should (eq org-quickblog-menu-style 'ask)))))

(ert-deftest org-quickblog-test-tabulated-dashboard ()
  (org-quickblog-test--with-blog
    (with-temp-file (expand-file-name "posts/test.org" org-quickblog-base-directory)
      (insert "#+TITLE: Test\n#+DATE: 2026-01-01\n#+DRAFT: t\n"))
    (with-temp-buffer
      (org-quickblog-mode)
      (org-quickblog-refresh)
      (should (derived-mode-p 'tabulated-list-mode))
      (should (equal (get-text-property (point) 'org-quickblog-file) "test.org"))
      (should (equal (tabulated-list-get-id) "test.org"))
      (should (string-match-p "Brouillon" (buffer-string)))
      (org-quickblog-refresh)
      (should (equal (tabulated-list-get-id) "test.org")))))

(ert-deftest org-quickblog-test-switch-blogs ()
  (let ((org-quickblog--default-blog-settings nil)
        (org-quickblog--current-blog nil)
        (org-quickblog--blog-selection-initialized nil)
        (org-quickblog--ui-state nil)
        (org-quickblog--preview-process nil)
        (org-quickblog--preview-timer nil)
        (org-quickblog-bloglist
         '(("Second" (base-directory . "~/second-blog/") (title . "Second"))
           ("Invalid" (base-directory . "")))))
    (cl-progv (mapcar #'cdr org-quickblog--blog-settings)
        (mapcar (lambda (item) (symbol-value (cdr item))) org-quickblog--blog-settings)
      (let ((original org-quickblog-base-directory))
        (cl-letf (((symbol-function 'org-quickblog) #'ignore))
          (org-quickblog-select-blog "Second")
          (should (equal org-quickblog-title "Second"))
          (should (equal org-quickblog-publish-directory
                         (expand-file-name "www" org-quickblog-base-directory)))
          (should-error (org-quickblog-select-blog "Invalid") :type 'user-error)
          (should (equal org-quickblog--current-blog "Second"))
          (org-quickblog-select-blog "")
          (should (equal org-quickblog-base-directory original))
          (should-not org-quickblog--current-blog))))))

(ert-deftest org-quickblog-test-selects-first-blog-on-first-use ()
  (let ((org-quickblog--default-blog-settings nil)
        (org-quickblog--current-blog nil)
        (org-quickblog--blog-selection-initialized nil)
        (org-quickblog--ui-state nil)
        (org-quickblog-bloglist
         '(("Personnel" (base-directory . "~/perso/")
            (publish-directory . "~/public-perso/") (title . "Studio Buffalo"))
           ("Technique" (base-directory . "~/tech/")))))
    (cl-progv (mapcar #'cdr org-quickblog--blog-settings)
        (mapcar (lambda (item) (symbol-value (cdr item))) org-quickblog--blog-settings)
      (org-quickblog--ensure-blog)
      (should (equal org-quickblog--current-blog "Personnel"))
      (should (equal org-quickblog-base-directory (expand-file-name "~/perso/")))
      (should (equal org-quickblog-publish-directory (expand-file-name "~/public-perso/")))
      (should (equal org-quickblog-title "Studio Buffalo"))
      (setq org-quickblog-bloglist nil)
      (org-quickblog--ensure-blog)
      (should (equal org-quickblog--current-blog "Personnel")))))

(ert-deftest org-quickblog-test-generated-indexes ()
  (require 'xml)
  (org-quickblog-test--with-blog
    (let ((org-publish-project-alist nil)
          (org-publish-cache nil)
          (org-publish-timestamp-directory
           (expand-file-name ".timestamps/" org-quickblog-base-directory)))
      (with-temp-file (expand-file-name "posts/public.org" org-quickblog-base-directory)
        (insert "#+TITLE: A & B\n#+DATE: 2026-01-01\n#+TAGS: :emacs:\n#+DESCRIPTION: A < B\n"))
      (with-temp-file (expand-file-name "posts/draft.org" org-quickblog-base-directory)
        (insert "#+TITLE: Secret\n#+DRAFT: t\n#+TAGS: :secret:\n"))
      (cl-letf (((symbol-function 'org-quickblog--require-org-thtml) #'ignore)
                ((symbol-function 'templated-html-load-template) #'ignore)
                ((symbol-function 'org-quickblog--load-template) #'org-quickblog-test--load-template)
                ((symbol-function 'templated-html--byte-compile) #'ignore))
        (org-quickblog-setup-project))
      (let* ((indexes (org-quickblog--generated-indexes))
             (feed (cdr (assoc "feed.xml" indexes)))
             (archive (cdr (assoc "archives.html" indexes))))
        (should (assoc (org-quickblog--tag-page "emacs") indexes))
        (should-not (assoc (org-quickblog--tag-page "secret") indexes))
        (should (string-match-p "A &amp; B" feed))
        (should (string-match-p "A &lt; B" feed))
        (should-not (string-match-p "Secret" archive))
        (with-temp-buffer
          (insert feed)
          (should (xml-parse-region (point-min) (point-max))))))))

(ert-deftest org-quickblog-test-accessibility-lint ()
  (org-quickblog-test--with-blog
    (let ((file (expand-file-name "test.html" org-quickblog-publish-directory)))
      (with-temp-file file
        (insert "<h1>Title</h1><h3>Skip</h3><img src=\"missing.png\">"))
      (let ((warnings (org-quickblog--lint-page file)))
        (should (cl-some (lambda (s) (string-match-p "h3" s)) warnings))
        (should (member "Image sans attribut alt" warnings))
        (should (cl-some (lambda (s) (string-match-p "missing.png" s)) warnings))))))

(ert-deftest org-quickblog-test-feature-assets-preserve-existing ()
  (org-quickblog-test--with-blog
    (let ((css (expand-file-name "css/quickblog-features.css" org-quickblog-base-directory)))
      (org-quickblog--install-feature-assets)
      (should (file-regular-p css))
      (with-temp-file css (insert "Custom CSS"))
      (org-quickblog--install-feature-assets)
      (should (equal "Custom CSS" (with-temp-buffer (insert-file-contents css) (buffer-string))))
      (should (file-regular-p
               (expand-file-name "js/quickblog-features.js" org-quickblog-base-directory))))))

(ert-deftest org-quickblog-test-external-theme-required ()
  (org-quickblog-test--with-blog
    (let ((org-quickblog-theme 'missing-theme))
      (should-error (org-quickblog--require-theme) :type 'user-error)
      (org-quickblog--install-feature-assets)
      (should (file-exists-p (expand-file-name "css/quickblog-features.css"
                                               org-quickblog-base-directory))))))
(ert-deftest org-quickblog-test-archive-collision-recovery ()
  (org-quickblog-test--with-blog
    (let ((org-quickblog--archive-output "archives.html")
          (org-quickblog-navigation '(("Archives" . "archives.html")))
          (archive (expand-file-name "archives.html" org-quickblog-publish-directory)))
      (with-temp-file archive (insert "Existing archive"))
      (let ((indexes (org-quickblog--resolve-archive-index
                      (list (cons "archives.html" "Existing archive")) nil nil)))
        (should (assoc "archives.html" indexes)))
      (let ((indexes (org-quickblog--resolve-archive-index
                      (list (cons "archives.html" "New archive")) nil nil)))
        (should (assoc "quickblog-archives.html" indexes))
        (should (string-match-p "quickblog-archives.html" (org-quickblog--navigation-html ""))))
      (should (equal "Existing archive"
                     (with-temp-buffer (insert-file-contents archive) (buffer-string)))))))

(ert-deftest org-quickblog-test-feed-collision-recovery ()
  (org-quickblog-test--with-blog
    (let ((feed (expand-file-name "feed.xml" org-quickblog-publish-directory))
          (org-quickblog--feed-output "feed.xml")
          (org-quickblog-navigation '(("RSS" . "feed.xml"))))
      (with-temp-file feed (insert "Existing feed"))
      (let ((indexes (list (cons "feed.xml" "New feed"))))
        (setq org-quickblog--feed-output
              (org-quickblog--resolve-named-index
               indexes "feed.xml" "quickblog-feed.xml" nil nil))
        (should (assoc "quickblog-feed.xml" indexes))
        (should (string-match-p "quickblog-feed.xml" (org-quickblog--navigation-html ""))))
      (should (equal "Existing feed"
                     (with-temp-buffer (insert-file-contents feed) (buffer-string)))))))

(ert-deftest org-quickblog-test-recover-all-generated-outputs ()
  (org-quickblog-test--with-blog
    (let* ((org-publish-project-alist nil)
           (org-publish-cache nil)
           (org-publish-timestamp-directory
            (expand-file-name ".timestamps/" org-quickblog-base-directory))
           (post (expand-file-name "posts/test.org" org-quickblog-base-directory))
           (card (org-quickblog--card-name post))
           (original (symbol-function 'org-publish-org-to)))
      (with-temp-file (expand-file-name "index.org" org-quickblog-base-directory)
        (insert "#+TITLE: Index\nHello\n"))
      (with-temp-file post (insert "#+TITLE: Test\n#+TAGS: :emacs:\nHello\n"))
      (dolist (name (list "archives.html" "feed.xml" "search-index.json" "build-version.txt" card))
        (let ((file (expand-file-name name org-quickblog-publish-directory)))
          (make-directory (file-name-directory file) t)
          (with-temp-file file (insert "Personal file"))))
      (cl-letf (((symbol-function 'org-quickblog--require-org-thtml) #'ignore)
                ((symbol-function 'templated-html-load-template) #'ignore)
                ((symbol-function 'org-quickblog--load-template) #'org-quickblog-test--load-template)
                ((symbol-function 'templated-html--byte-compile) #'ignore)
                ((symbol-function 'org-publish-org-to)
                 (lambda (_backend &rest args)
                   (org-quickblog-test--export-with-navigation original args))))
        (org-quickblog-build)
        (org-quickblog-build))
      (dolist (name (list "archives.html" "feed.xml" "search-index.json" "build-version.txt" card))
        (should (equal "Personal file"
                       (with-temp-buffer
                         (insert-file-contents (expand-file-name name org-quickblog-publish-directory))
                         (buffer-string)))))
      (should (file-exists-p (expand-file-name "quickblog-search-index.json"
                                               org-quickblog-publish-directory)))
      (should (file-exists-p (expand-file-name "quickblog-build-version.txt"
                                               org-quickblog-publish-directory)))
      (with-temp-buffer
        (insert-file-contents (expand-file-name "posts/test.html" org-quickblog-publish-directory))
        (should (search-forward "quickblog-search-index.json" nil t))
        (goto-char (point-min))
        (should (search-forward "cards/quickblog-" nil t))))))

;;; org-quickblog-test.el ends here
