;;; org-quickblog-github.el --- GitHub Pages workflows -*- lexical-binding: t; -*-
;;; Code:

(require 'subr-x)

(defgroup org-quickblog-github nil
  "GitHub Pages workflow generation for Quickblog."
  :group 'org-quickblog)

(defcustom org-quickblog-github-repository nil
  "GitHub owner/repository for Quickblog, or nil to infer it from Git."
  :type '(choice (const nil) string) :group 'org-quickblog-github)

(defcustom org-quickblog-github-thtml-repository nil
  "GitHub owner/repository for org-thtml, or nil to infer it from Git."
  :type '(choice (const nil) string) :group 'org-quickblog-github)

(defcustom org-quickblog-github-themes-repository nil
  "GitHub owner/repository containing Quickblog themes."
  :type '(choice (const nil) string) :group 'org-quickblog-github)

(defun org-quickblog--github-repository (directory)
  "Return the GitHub owner/repository for DIRECTORY's origin, if available."
  (when (and directory (file-directory-p directory) (executable-find "git"))
    (condition-case nil
        (let ((url (car (process-lines "git" "-C" directory "remote" "get-url" "origin"))))
          (when (and url (string-match "github\\.com[:/]\\([^/]+/[^/]+\\)$" url))
            (string-remove-suffix ".git" (match-string 1 url))))
      (error nil))))

(defun org-quickblog--github-repository-value (value directory fallback prompt)
  "Resolve and validate a repository VALUE using DIRECTORY, FALLBACK or PROMPT."
  (let ((repo (or value (org-quickblog--github-repository directory) fallback
                  (read-string prompt))))
    (unless (and (stringp repo)
                 (string-match-p "^[[:alnum:]_-]+/[[:alnum:]_.-]+$" repo)
                 (not (string-match-p "[\r\n]" repo)))
      (user-error "Dépôt GitHub invalide : %S (format propriétaire/dépôt)" repo))
    repo))

(defun org-quickblog--github-workflow (quickblog thtml themes)
  "Return a GitHub Actions workflow for the three repositories."
  (format
   (concat
    "name: Publish Quickblog\n"
    "on:\n  push:\n    branches: [main]\n  pull_request:\n    branches: [main]\n  workflow_dispatch:\n\n"
    "permissions:\n  contents: read\n\n"
    "jobs:\n"
    "  build:\n    runs-on: ubuntu-latest\n"
    "    permissions:\n      contents: read\n      pages: read\n"
    "    steps:\n"
    "      - uses: actions/checkout@v6\n"
    "      - name: Configure Pages\n        id: pages\n        uses: actions/configure-pages@v6\n"
    "      - name: Install Emacs and dependencies\n        env:\n"
    "          QUICKBLOG_REPO: '%s'\n          THTML_REPO: '%s'\n          THEMES_REPO: '%s'\n"
    "        run: |\n"
    "          sudo apt-get update\n"
    "          sudo apt-get install -y emacs-nox git\n"
    "          if [ -d gallery ]; then sudo apt-get install -y imagemagick; fi\n"
    "          mkdir -p \"$RUNNER_TEMP/quickblog-deps\"\n"
    "          git clone --depth 1 \"https://github.com/$QUICKBLOG_REPO.git\" \"$RUNNER_TEMP/quickblog-deps/quickblog\"\n"
    "          git clone --depth 1 \"https://github.com/$THTML_REPO.git\" \"$RUNNER_TEMP/quickblog-deps/org-thtml\"\n"
    "          git clone --depth 1 \"https://github.com/$THEMES_REPO.git\" \"$RUNNER_TEMP/quickblog-deps/themes\"\n"
    "      - name: Build site\n        env:\n          SITE_URL: ${{ steps.pages.outputs.base_url }}\n"
    "        run: emacs --batch -Q -l .github/build.el\n"
    "      - name: Upload Pages artifact\n        if: github.event_name != 'pull_request'\n"
    "        uses: actions/upload-pages-artifact@v4\n"
    "        with:\n          path: ${{ runner.temp }}/quickblog-site\n\n"
    "  deploy:\n    if: github.event_name != 'pull_request'\n"
    "    needs: build\n    runs-on: ubuntu-latest\n"
    "    permissions:\n      pages: write\n      id-token: write\n"
    "    environment:\n      name: github-pages\n      url: ${{ steps.deployment.outputs.page_url }}\n"
    "    steps:\n      - name: Deploy to Pages\n        id: deployment\n        uses: actions/deploy-pages@v4\n")
   quickblog thtml themes))

(defun org-quickblog--github-build-script ()
  "Return the batch build script using the current blog's settings."
  (concat
   ";;; build.el --- Quickblog GitHub Pages build -*- lexical-binding: t; -*-\n"
   "(let* ((tmp (or (getenv \"RUNNER_TEMP\") (error \"RUNNER_TEMP missing\")))\n"
   "       (deps (expand-file-name \"quickblog-deps\" tmp)))\n"
   "  (dolist (name '(\"quickblog\" \"org-thtml\"))\n"
   "    (add-to-list 'load-path (expand-file-name name deps)))\n"
   "  (require 'org-quickblog)\n"
   "  (setq org-quickblog-base-directory (or (getenv \"GITHUB_WORKSPACE\") default-directory)\n"
   "        org-quickblog-publish-directory (expand-file-name \"quickblog-site\" tmp)\n"
   "        org-publish-timestamp-directory (expand-file-name \"quickblog-timestamps/\" tmp)\n"
   "        org-quickblog-themes-directory (expand-file-name \"themes\" deps)\n"
   "        org-quickblog-bloglist nil\n"
   "        org-quickblog-url (concat (string-remove-suffix \"/\" (or (getenv \"SITE_URL\") (error \"SITE_URL missing\"))) \"/\"))\n"
   (mapconcat
    (lambda (variable) (format "  (setq %S '%S)" variable (symbol-value variable)))
    '(org-quickblog-theme org-quickblog-title org-quickblog-description
      org-quickblog-author org-quickblog-navigation
      org-quickblog-recent-posts-limit org-quickblog-generate-indexes
      org-quickblog-edit-url org-quickblog-mathjax-url org-quickblog-giscus
      org-quickblog-gallery-enabled org-quickblog-gallery-thumbnail-width
      org-quickblog-gallery-cover-width org-quickblog-gallery-image-max-width
      org-quickblog-gallery-quality org-quickblog-gallery-lightbox)
    "\n")
   "\n  (org-quickblog-build t))\n"))

;;;###autoload
(defun org-quickblog-create-github-workflow (&optional overwrite)
  "Create GitHub Actions files in the current blog.
With prefix OVERWRITE, ask before replacing existing files."
  (interactive "P")
  (org-quickblog--ensure-blog)
  (org-quickblog--require-theme)
  (let* ((theme (org-quickblog--theme-directory))
         (quickblog (org-quickblog--github-repository-value
                    org-quickblog-github-repository org-quickblog--package-directory
                    "DarkBuffalo/org-quickblog" "Dépôt Quickblog : "))
         (thtml (org-quickblog--github-repository-value
                 org-quickblog-github-thtml-repository
                 (when-let ((library (locate-library "org-thtml")))
                   (file-name-directory library))
                 "DarkBuffalo/org-thtml" "Dépôt org-thtml : "))
         (themes (org-quickblog--github-repository-value
                  org-quickblog-github-themes-repository
                  (file-name-directory (directory-file-name theme))
                  nil "Dépôt GitHub des thèmes (propriétaire/dépôt) : "))
         (workflow (expand-file-name ".github/workflows/publish.yml" org-quickblog-base-directory))
         (script (expand-file-name ".github/build.el" org-quickblog-base-directory))
         (files (list (cons workflow (org-quickblog--github-workflow quickblog thtml themes))
                      (cons script (org-quickblog--github-build-script)))))
    (dolist (file files)
      (when (or (file-exists-p (car file)) (file-symlink-p (car file)))
        (unless (and overwrite (not (file-symlink-p (car file)))
                     (yes-or-no-p (format "Remplacer %s ? " (car file))))
          (user-error "Fichier existant conservé : %s" (car file)))))
    (dolist (file files)
      (make-directory (file-name-directory (car file)) t)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (cdr file) nil (car file) nil 'silent nil
                      (if overwrite nil 'excl))))
    (message "Workflow créé. Activez GitHub Pages avec la source GitHub Actions.")))

(provide 'org-quickblog-github)
;;; org-quickblog-github.el ends here
