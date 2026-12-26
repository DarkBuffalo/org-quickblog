;;; org-quickblog-ui.el --- Interface utilisateur pour org-quickblog -*- lexical-binding: t; -*-

;; Author: DarkBuffalo
;; Version: 0.3.0

;;; Commentary:
;; Interface utilisateur interactive pour org-quickblog

;;; Code:

(require 'cl-lib)

;; ========================================
;; Configuration UI
;; ========================================

(defgroup org-quickblog-ui nil
  "Interface utilisateur pour org-quickblog."
  :group 'org-quickblog
  :prefix "org-quickblog-ui-")

(defcustom org-quickblog-sort-method 'date
  "Méthode de tri par défaut."
  :type '(choice (const :tag "Par date" date)
                 (const :tag "Par nom" name)
                 (const :tag "Par modification" time))
  :group 'org-quickblog-ui)

;; ========================================
;; Faces
;; ========================================

(defface org-quickblog-title-face
  '((t :inherit font-lock-function-name-face :bold t))
  "Face pour les titres."
  :group 'org-quickblog-ui)

(defface org-quickblog-date-face
  '((t :inherit font-lock-comment-face))
  "Face pour les dates."
  :group 'org-quickblog-ui)

(defface org-quickblog-draft-face
  '((t :inherit font-lock-warning-face))
  "Face pour les brouillons."
  :group 'org-quickblog-ui)

;; ========================================
;; Variables
;; ========================================

(defvar org-quickblog--buffer-name "*Org Quickblog*"
  "Nom du buffer principal.")

(defvar org-quickblog--ui-state nil
  "État actuel de l'interface.")

(defvar org-quickblog--search-posts nil
  "Posts cached while the search minibuffer is active.")

;; ========================================
;; Macros et fonctions utilitaires
;; ========================================

(defun org-quickblog--in-blog-post-p ()
  "Vérifie si le buffer actuel est un post."
  (and buffer-file-name
       (string-match-p (regexp-quote
                       (expand-file-name "posts" org-quickblog-base-directory))
                      buffer-file-name)))

;; ========================================
;; Mode principal
;; ========================================

(defvar org-quickblog-mode-map
  (let ((map (make-sparse-keymap)))
    ;; Posts
    (define-key map "n" #'org-quickblog-new-post-ui)
    (define-key map "e" #'org-quickblog-open-post)
    (define-key map (kbd "RET") #'org-quickblog-open-post)
    (define-key map "d" #'org-quickblog-delete-post)
    (define-key map "r" #'org-quickblog-refresh)
    (define-key map "g" #'org-quickblog-refresh)

    ;; Tri et filtrage
    (define-key map "s" #'org-quickblog-sort-cycle)
    (define-key map "S" #'org-quickblog-toggle-sort-order)
    (define-key map "f" #'org-quickblog-filter-by-tag)
    (define-key map "D" #'org-quickblog-filter-drafts)
    (define-key map "F" #'org-quickblog-clear-filters)
    (define-key map "/" #'org-quickblog-search)

    ;; Publication
    (define-key map "p" #'org-quickblog-preview-start)
    (define-key map "P" #'org-quickblog-publish-site)
    (define-key map "b" #'org-quickblog-build-only)

    ;; Navigation
    (define-key map "?" #'org-quickblog-help)
    (define-key map "q" #'org-quickblog-quit)
    map)
  "Keymap pour org-quickblog mode.")

;; Clear the old preview binding when this file is reloaded.
(define-key org-quickblog-mode-map "v" #'undefined)

(define-derived-mode org-quickblog-mode special-mode "QuickBlog"
  "Mode pour gérer un blog avec org-quickblog.

\\{org-quickblog-mode-map}"
  (setq truncate-lines t)
  (setq buffer-read-only t)
  (unless org-quickblog--ui-state
    (setq org-quickblog--ui-state
          (list :sort-method org-quickblog-sort-method
                :sort-reverse nil :filter-draft nil :filter-tag nil :query nil))))

;; ========================================
;; Interface principale
;; ========================================


(defun org-quickblog-refresh ()
  "Rafraîchit la liste des posts."
  (interactive)
  (let ((inhibit-read-only t)
        (selected (get-text-property (point) 'org-quickblog-file)))
    (erase-buffer)
    (org-quickblog--insert-header)
    (let ((first (point)))
      (org-quickblog--insert-posts)
      (goto-char first)
      (when selected
        (while (and (not (eobp))
                    (not (equal selected (get-text-property (point) 'org-quickblog-file))))
          (forward-line 1))
        (when (eobp) (goto-char first))))))

(defun org-quickblog--insert-header ()
  "Insère l'en-tête."
  (insert (propertize "Org QuickBlog\n" 'face 'org-quickblog-title-face))
  (insert (format "Blog: %s\n" org-quickblog-title))
  (insert (format "Directory: %s\n" org-quickblog-base-directory))
  (insert "\n")
  (insert "Commandes: n-nouveau e-éditer d-supprimer p-prévisualisation P-publier s-trier /-rechercher\n")
  (insert "           D-état f-tag F-effacer les filtres q-quitter\n")
  (when-let* ((query (plist-get org-quickblog--ui-state :query)))
    (insert (format "Recherche: %s\n" query)))
  (when-let* ((draft (plist-get org-quickblog--ui-state :filter-draft)))
    (insert (format "État: %s\n" (if (eq draft 'draft) "brouillons" "prêts"))))
  (when-let* ((tag (plist-get org-quickblog--ui-state :filter-tag)))
    (insert (format "Tag: %s\n" tag)))
  (insert (make-string 80 ?─) "\n")
  (insert (format "%-12s %-40s %-20s %s\n" "Date" "Titre" "Tags" "État"))
  (insert (make-string 80 ?─) "\n"))

(defun org-quickblog--insert-posts ()
  "Insère la liste des posts."
  (let ((posts (copy-sequence
                (or org-quickblog--search-posts (org-quickblog--get-posts)))))
    (setq posts (org-quickblog--sort-posts posts))
    (setq posts (org-quickblog--filter-posts posts))
    (if posts
        (dolist (post posts)
          (org-quickblog--insert-post-line post))
      (insert "\nAucun post trouvé. Appuyez sur 'n' pour créer un nouveau post.\n"))))

(defun org-quickblog--get-posts ()
  "Récupère la liste des posts avec métadonnées."
  (let ((posts-dir (org-quickblog--posts-directory))
        posts)
    (when (file-directory-p posts-dir)
      (dolist (file (directory-files posts-dir t "\\.org$"))
        (when (file-regular-p file)
          (let ((metadata (org-quickblog--parse-post file)))
            (setq metadata (plist-put metadata :file (file-name-nondirectory file)))
            (push metadata posts)))))
    posts))

(defun org-quickblog--sort-posts (posts)
  "Trie POSTS selon la méthode actuelle."
  (let ((method (or (plist-get org-quickblog--ui-state :sort-method)
                    org-quickblog-sort-method))
        (reverse (plist-get org-quickblog--ui-state :sort-reverse)))
    (setq posts
          (sort posts
                (pcase method
                  ('date (lambda (a b)
                          (string> (or (plist-get a :date) "")
                                  (or (plist-get b :date) ""))))
                  ('name (lambda (a b)
                          (string< (or (plist-get a :title) "")
                                  (or (plist-get b :title) ""))))
                  ('time (lambda (a b)
                          (time-less-p
                           (nth 5 (file-attributes
                                  (expand-file-name (plist-get b :file)
                                                   (expand-file-name "posts"
                                                                    org-quickblog-base-directory))))
                           (nth 5 (file-attributes
                                  (expand-file-name (plist-get a :file)
                                                   (expand-file-name "posts"
                                                                    org-quickblog-base-directory))))))))))
    (if reverse (nreverse posts) posts)))

(defun org-quickblog--filter-posts (posts)
  "Filtre POSTS selon les filtres actifs."
  (let ((tag (plist-get org-quickblog--ui-state :filter-tag))
        (state (plist-get org-quickblog--ui-state :filter-draft))
        (query (plist-get org-quickblog--ui-state :query))
        (case-fold-search t))
    (cl-remove-if-not
     (lambda (post)
       (and (or (not tag) (member tag (plist-get post :tags)))
            (pcase state
              ('draft (plist-get post :draft))
              ('ready (not (plist-get post :draft)))
              (_ t))
            (or (not query)
                (string-match-p
                 (regexp-quote query)
                 (mapconcat #'identity
                            (delq nil (append (list (plist-get post :title)
                                                   (plist-get post :file))
                                             (plist-get post :tags)))
                            " ")))))
     posts)))

(defun org-quickblog--insert-post-line (post)
  "Insère une ligne pour POST."
  (let ((date (or (plist-get post :date) ""))
        (title (or (plist-get post :title) "Sans titre"))
        (tags (mapconcat 'identity (plist-get post :tags) ", "))
        (file (plist-get post :file)))
    (insert (propertize
            (format "%-12s %-40s %-20s %s\n"
                   (if (string= date "") "—" date)
                   (truncate-string-to-width title 40)
                   (truncate-string-to-width tags 20)
                   (if (plist-get post :draft)
                       (propertize "Brouillon" 'face 'org-quickblog-draft-face)
                     "Prêt"))
            'org-quickblog-file file))))

;; ========================================
;; Commandes UI
;; ========================================

(defun org-quickblog-preview-selected ()
  "Prévisualise l'article de la ligne courante."
  (interactive)
  (let ((file (or (get-text-property (point) 'org-quickblog-file)
                  (get-text-property (line-beginning-position) 'org-quickblog-file))))
    (unless file
      (user-error "Placez le curseur sur un article à prévisualiser"))
    (org-quickblog-preview-post (list :file file))))

(defun org-quickblog-open-post ()
  "Ouvre le post sous le curseur."
  (interactive)
  (when-let* ((file (get-text-property (point) 'org-quickblog-file)))
    (find-file (expand-file-name file
                                (expand-file-name "posts"
                                               org-quickblog-base-directory)))))

(defun org-quickblog-delete-post ()
  "Supprime le post sous le curseur."
  (interactive)
  (when-let* ((file (get-text-property (point) 'org-quickblog-file)))
    (when (yes-or-no-p (format "Supprimer %s ? " file))
      (delete-file (expand-file-name file
                                    (expand-file-name "posts"
                                                     org-quickblog-base-directory)))
      (org-quickblog-refresh))))

(defun org-quickblog-new-post-ui (title)
  "Crée un nouveau post avec interface."
  (interactive "sTitre du post: ")
  (org-quickblog-new-post title))

(defun org-quickblog-sort-cycle ()
  "Cycle entre les méthodes de tri."
  (interactive)
  (let ((current (plist-get org-quickblog--ui-state :sort-method))
        (methods '(date name time)))
    (plist-put org-quickblog--ui-state :sort-method
              (nth (mod (1+ (cl-position current methods))
                       (length methods))
                  methods))
    (org-quickblog-refresh)
    (message "Tri par %s" (plist-get org-quickblog--ui-state :sort-method))))

(defun org-quickblog-toggle-sort-order ()
  "Inverse l'ordre de tri."
  (interactive)
  (plist-put org-quickblog--ui-state :sort-reverse
            (not (plist-get org-quickblog--ui-state :sort-reverse)))
  (org-quickblog-refresh))

(defun org-quickblog-filter-by-tag (tag)
  "Filtre par TAG."
  (interactive
   (list (completing-read "Tag: " (org-quickblog--get-all-tags))))
  (setq org-quickblog--ui-state
        (plist-put org-quickblog--ui-state :filter-tag (unless (string-empty-p tag) tag)))
  (org-quickblog-refresh))

(defun org-quickblog-filter-drafts ()
  "Cycle entre tous les articles, les brouillons et les articles prêts."
  (interactive)
  (setq org-quickblog--ui-state
        (plist-put org-quickblog--ui-state :filter-draft
                   (pcase (plist-get org-quickblog--ui-state :filter-draft)
                     ('nil 'draft) ('draft 'ready) (_ nil))))
  (org-quickblog-refresh))

(defun org-quickblog-clear-filters ()
  "Efface tous les filtres."
  (interactive)
  (setq org-quickblog--ui-state
        (plist-put (plist-put (plist-put org-quickblog--ui-state :filter-tag nil)
                              :filter-draft nil)
                   :query nil))
  (org-quickblog-refresh))

(defun org-quickblog--get-all-tags ()
  "Récupère tous les tags utilisés."
  (let (tags)
    (dolist (post (org-quickblog--get-posts))
      (dolist (tag (plist-get post :tags))
        (cl-pushnew tag tags :test #'string=)))
    tags))

(defun org-quickblog-search ()
  "Filtre en direct les titres, noms de fichiers et tags."
  (interactive)
  (let ((target (current-buffer))
        (previous (plist-get org-quickblog--ui-state :query))
        (org-quickblog--search-posts (org-quickblog--get-posts))
        accepted)
    (unwind-protect
        (let ((query
               (minibuffer-with-setup-hook
                   (lambda ()
                     (add-hook
                      'post-command-hook
                      (lambda ()
                        (let ((input (minibuffer-contents-no-properties)))
                          (with-current-buffer target
                            (setq org-quickblog--ui-state
                                  (plist-put org-quickblog--ui-state :query
                                             (unless (string-empty-p input) input)))
                            (org-quickblog-refresh))))
                      nil t))
                 (read-string "Rechercher: " previous))))
          (setq org-quickblog--ui-state
                (plist-put org-quickblog--ui-state :query
                           (unless (string-empty-p query) query))
                accepted t))
      (unless accepted
        (setq org-quickblog--ui-state
              (plist-put org-quickblog--ui-state :query previous)))
      (when (buffer-live-p target)
        (with-current-buffer target (org-quickblog-refresh))))))

(defun org-quickblog-build-only ()
  "Construit le blog sans publier."
  (interactive)
  (org-quickblog-publish))

(defun org-quickblog-help ()
  "Affiche l'aide."
  (interactive)
  (describe-mode))

(defun org-quickblog-quit ()
  "Quitte org-quickblog."
  (interactive)
  (when (and org-quickblog--preview-process
            (process-live-p org-quickblog--preview-process))
    (delete-process org-quickblog--preview-process))
  (quit-window t))

;; ========================================
;; Preview avec simple-httpd
;; ========================================

(defun org-quickblog-preview-start ()
  "Démarre le serveur de preview."
  (interactive)
  (org-quickblog-preview-server))

(provide 'org-quickblog-ui)
;;; org-quickblog-ui.el ends here
