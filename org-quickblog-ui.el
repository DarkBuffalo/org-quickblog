;;; org-quickblog-ui.el --- Interface utilisateur pour org-quickblog -*- lexical-binding: t; -*-

;; Author: DarkBuffalo
;; Version: 0.1.0

;;; Commentary:
;; Interface utilisateur interactive pour org-quickblog

;;; Code:

;; ========================================
;; Configuration UI
;; ========================================

(defgroup org-quickblog-ui nil
  "Interface utilisateur pour org-quickblog."
  :group 'org-quickblog
  :prefix "org-quickblog-ui-")

(defcustom org-quickblog-preview-port 8080
  "Port pour le serveur de preview."
  :type 'integer
  :group 'org-quickblog-ui)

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

(defvar org-quickblog--ui-state
  '(:sort-method date
    :sort-reverse nil
    :filter-draft nil
    :filter-tag nil)
  "État actuel de l'interface.")

(defvar org-quickblog--preview-process nil
  "Processus du serveur de preview.")

;; ========================================
;; Macros et fonctions utilitaires
;; ========================================

(defmacro org-quickblog-with-env (&rest body)
  "Execute BODY dans l'environnement du blog."
  `(let ((default-directory ,org-quickblog-base-directory))
     ,@body))

(defun org-quickblog-initialize ()
  "Initialise l'environnement du blog."
  (org-quickblog-setup-project))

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
    (define-key map "F" #'org-quickblog-clear-filters)
    (define-key map "/" #'org-quickblog-search)

    ;; Publication
    (define-key map "p" #'org-quickblog-preview-start)
    (define-key map "P" #'org-quickblog-publish)
    (define-key map "b" #'org-quickblog-build-only)

    ;; Navigation
    (define-key map "?" #'org-quickblog-help)
    (define-key map "q" #'org-quickblog-quit)
    map)
  "Keymap pour org-quickblog mode.")

(define-derived-mode org-quickblog-mode special-mode "QuickBlog"
  "Mode pour gérer un blog avec org-quickblog.

\\{org-quickblog-mode-map}"
  (setq truncate-lines t)
  (setq buffer-read-only t))

;; ========================================
;; Interface principale
;; ========================================

;;;###autoload
(defun org-quickblog ()
  "Ouvre l'interface org-quickblog."
  (interactive)
  ;(org-quickblog-initialize)
  (switch-to-buffer (get-buffer-create org-quickblog--buffer-name))
  (org-quickblog-mode)
  (org-quickblog-refresh))

(defun org-quickblog-refresh ()
  "Rafraîchit la liste des posts."
  (interactive)
  (let ((inhibit-read-only t))
    (erase-buffer)
    (org-quickblog--insert-header)
    (org-quickblog--insert-posts)
    (goto-char (point-min))))

(defun org-quickblog--insert-header ()
  "Insère l'en-tête."
  (insert (propertize "Org QuickBlog\n" 'face 'org-quickblog-title-face))
  (insert (format "Blog: %s\n" org-quickblog-title))
  (insert (format "Directory: %s\n" org-quickblog-base-directory))
  (insert "\n")
  (insert "Commandes: n-nouveau e-éditer d-supprimer p-preview P-publier s-trier /-rechercher q-quitter\n")
  (insert (make-string 80 ?─) "\n")
  (insert (format "%-12s %-40s %-20s %s\n" "Date" "Titre" "Tags" "État"))
  (insert (make-string 80 ?─) "\n"))

(defun org-quickblog--insert-posts ()
  "Insère la liste des posts."
  (let ((posts (org-quickblog--get-posts)))
    (setq posts (org-quickblog--sort-posts posts))
    (setq posts (org-quickblog--filter-posts posts))
    (if posts
        (dolist (post posts)
          (org-quickblog--insert-post-line post))
      (insert "\nAucun post trouvé. Appuyez sur 'n' pour créer un nouveau post.\n"))))

(defun org-quickblog--get-posts ()
  "Récupère la liste des posts avec métadonnées."
  (let ((posts-dir (expand-file-name "posts" org-quickblog-base-directory))
        posts)
    (when (file-directory-p posts-dir)
      (dolist (file (directory-files posts-dir nil "\\.org$"))
        (let ((filepath (expand-file-name file posts-dir))
              metadata)
          (with-temp-buffer
            (insert-file-contents filepath)
            (goto-char (point-min))
            (let ((title (when (re-search-forward "^#\\+TITLE: \\(.*\\)" nil t)
                          (match-string 1)))
                  (date (progn
                         (goto-char (point-min))
                         (when (re-search-forward "^#\\+DATE: \\(.*\\)" nil t)
                           (match-string 1))))
                  (tags (progn
                         (goto-char (point-min))
                         (when (re-search-forward "^#\\+KEYWORDS: \\(.*\\)" nil t)
                           (split-string (match-string 1) ", ")))))
              (setq metadata (list :title title :date date :tags tags :file file))))
          (push metadata posts))))
    posts))

(defun org-quickblog--sort-posts (posts)
  "Trie POSTS selon la méthode actuelle."
  (let ((method (plist-get org-quickblog--ui-state :sort-method))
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
  (let ((tag-filter (plist-get org-quickblog--ui-state :filter-tag)))
    (when tag-filter
      (setq posts (cl-remove-if-not
                  (lambda (post)
                    (member tag-filter (plist-get post :tags)))
                  posts)))
    posts))

(defun org-quickblog--insert-post-line (post)
  "Insère une ligne pour POST."
  (let ((date (or (plist-get post :date) ""))
        (title (or (plist-get post :title) "Sans titre"))
        (tags (mapconcat 'identity (plist-get post :tags) ", "))
        (file (plist-get post :file)))
    (insert (propertize
            (format "%-12s %-40s %-20s\n"
                   (if (string= date "") "—" date)
                   (truncate-string-to-width title 40)
                   (truncate-string-to-width tags 20))
            'org-quickblog-file file))))

;; ========================================
;; Commandes UI
;; ========================================

(defun org-quickblog-open-post ()
  "Ouvre le post sous le curseur."
  (interactive)
  (when-let ((file (get-text-property (point) 'org-quickblog-file)))
    (find-file (expand-file-name file
                                (expand-file-name "posts"
                                               org-quickblog-base-directory)))))

(defun org-quickblog-delete-post ()
  "Supprime le post sous le curseur."
  (interactive)
  (when-let ((file (get-text-property (point) 'org-quickblog-file)))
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
  (plist-put org-quickblog--ui-state :filter-tag tag)
  (org-quickblog-refresh))

(defun org-quickblog-clear-filters ()
  "Efface tous les filtres."
  (interactive)
  (plist-put org-quickblog--ui-state :filter-tag nil)
  (org-quickblog-refresh))

(defun org-quickblog--get-all-tags ()
  "Récupère tous les tags utilisés."
  (let (tags)
    (dolist (post (org-quickblog--get-posts))
      (dolist (tag (plist-get post :tags))
        (cl-pushnew tag tags :test #'string=)))
    tags))

(defun org-quickblog-search ()
  "Recherche dans les titres."
  (interactive)
  (let ((query (read-string "Rechercher: ")))
    (org-quickblog-refresh)
    (goto-char (point-min))
    (search-forward query nil t)))

(defun org-quickblog-build-only ()
  "Construit le blog sans publier."
  (interactive)
  (org-quickblog-publish)
  (message "Blog construit"))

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
  (unless (featurep 'simple-httpd)
    (user-error "simple-httpd n'est pas installé"))

  (require 'simple-httpd)

  ;; Publier d'abord
  (org-quickblog-publish)

  ;; Configurer et démarrer le serveur
  (setq httpd-root org-quickblog-publish-directory)
  (setq httpd-port org-quickblog-preview-port)

  ;; Arrêter le serveur existant
  (when (process-live-p (get-process "httpd"))
    (httpd-stop))

  ;; Démarrer le nouveau serveur
  (httpd-start)
  (setq org-quickblog--preview-process (get-process "httpd"))

  ;; Ouvrir dans le navigateur
  (browse-url (format "http://localhost:%d/" org-quickblog-preview-port))
  (message "Serveur de preview démarré sur http://localhost:%d/"
          org-quickblog-preview-port))

(defun org-quickblog-preview-stop ()
  "Arrête le serveur de preview."
  (interactive)
  (when (process-live-p (get-process "httpd"))
    (httpd-stop))
  (message "Serveur de preview arrêté"))

(provide 'org-quickblog-ui)
;;; org-quickblog-ui.el ends here
