(() => {
  const root = new URL("../", document.currentScript.src);
  const nav = document.querySelector(".quickblog-navigation");
  if (!nav) return;
  document.querySelectorAll(".qb-gallery-photo img").forEach(img => {
    const sizeRow = () => {
      if (!img.naturalWidth || !img.naturalHeight) return;
      const ratio = img.naturalWidth / img.naturalHeight;
      img.parentElement.style.setProperty("--qb-photo-ratio", ratio);
    };
    if (img.complete) sizeRow();
    else img.addEventListener("load", sizeRow, {once: true});
  });
  const galleryLinks = [...document.querySelectorAll("[data-qb-lightbox]")];
  if (galleryLinks.length) {
    const box = document.createElement("dialog");
    box.className = "qb-lightbox";
    box.setAttribute("aria-label", "Visionneuse de photos");
    box.innerHTML = '<div class="qb-lightbox-controls"><button type="button" data-prev>Précédente</button><button type="button" data-next>Suivante</button><button type="button" data-close>Fermer</button></div><img alt=""><p aria-live="polite"></p>';
    document.body.append(box);
    const image = box.querySelector("img"), caption = box.querySelector("p");
    let current = 0, opener;
    const show = index => {
      current = (index + galleryLinks.length) % galleryLinks.length;
      const link = galleryLinks[current], alt = link.querySelector("img")?.alt || "";
      image.src = link.href; image.alt = alt;
      caption.textContent = alt + " · " + (current + 1) + " / " + galleryLinks.length;
    };
    galleryLinks.forEach((link, index) => link.addEventListener("click", event => {
      if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || event.button !== 0) return;
      event.preventDefault(); opener = link; show(index); box.showModal();
    }));
    box.querySelector("[data-prev]").addEventListener("click", () => show(current - 1));
    box.querySelector("[data-next]").addEventListener("click", () => show(current + 1));
    box.querySelector("[data-close]").addEventListener("click", () => box.close());
    box.addEventListener("keydown", event => {
      if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
        event.preventDefault(); show(current + (event.key === "ArrowRight" ? 1 : -1));
      }
    });
    box.addEventListener("close", () => { image.removeAttribute("src"); opener?.focus(); });
  }
  const toggle = nav.querySelector(".menu-toggle");
  if (toggle && nav.querySelector(".nav-menu")) {
    nav.dataset.qbMenuReady = "";
    toggle.addEventListener("click", () => {
      toggle.setAttribute("aria-expanded", toggle.getAttribute("aria-expanded") !== "true");
    });
  }
  const theme = nav.querySelector("[data-qb-theme]");
  const themeToggle = document.querySelector("[data-qb-theme-toggle]");
  const systemDark = window.matchMedia("(prefers-color-scheme: dark)");
  const applyTheme = value => {
    document.documentElement.dataset.qbTheme = value;
    if (theme) theme.value = value;
    const dark = value === "dark" || (value === "system" && systemDark.matches);
    themeToggle?.setAttribute("aria-pressed", String(dark));
  };
  let saved = "system";
  try { saved = localStorage.getItem("quickblog-theme") || saved; } catch (_) {}
  applyTheme(saved);
  const toggleTheme = () => {
    const current = document.documentElement.dataset.qbTheme;
    const dark = current === "dark" || (current === "system" && systemDark.matches);
    const next = dark ? "light" : "dark";
    applyTheme(next);
    try { localStorage.setItem("quickblog-theme", next); } catch (_) {}
  };
  themeToggle?.addEventListener("click", toggleTheme);
  systemDark.addEventListener("change", () => {
    if (document.documentElement.dataset.qbTheme === "system") applyTheme("system");
  });
  const normalizePath = path => path.replace(/index\.html$/, "").replace(/\/$/, "");
  nav.querySelectorAll("a[href]").forEach(link => {
    const url = new URL(link.href);
    if (url.origin === location.origin && normalizePath(url.pathname) === normalizePath(location.pathname)) {
      link.setAttribute("aria-current", "page");
    }
  });
  theme?.addEventListener("change", () => {
    applyTheme(theme.value);
    try { localStorage.setItem("quickblog-theme", theme.value); } catch (_) {}
  });
  const dialog = document.createElement("dialog");
  dialog.className = "quickblog-palette";
  dialog.setAttribute("aria-label", "Recherche");
  dialog.innerHTML = '<form method="dialog"><button aria-label="Fermer">×</button></form><label>Rechercher <input type="search" autocomplete="off" placeholder="Rechercher un article"></label><ul></ul>';
  document.body.append(dialog);
  const input = dialog.querySelector("input"), list = dialog.querySelector("ul");
  const searchPage = document.querySelector("[data-qb-search-page]");
  const pageInput = searchPage?.querySelector("input");
  const pageResults = searchPage?.querySelector("[data-qb-search-results]");
  let entries = [...nav.querySelectorAll("a[href]")].map(a => ({title: a.textContent, url: a.href}));
  const renderPage = () => {
    if (!pageInput || !pageResults) return;
    const query = pageInput.value.trim().toLocaleLowerCase();
    pageResults.replaceChildren();
    if (!query) return;
    entries.filter(e => (e.title + " " + (e.tags || "")).toLocaleLowerCase().includes(query))
      .slice(0, 50).forEach(e => {
        const li = document.createElement("li"), a = document.createElement("a");
        a.href = e.url; a.textContent = e.title; li.append(a); pageResults.append(li);
      });
    if (!pageResults.children.length) {
      const li = document.createElement("li");
      li.textContent = "Aucun résultat"; pageResults.append(li);
    }
  };
  pageInput?.addEventListener("input", renderPage);
  const render = () => {
    const query = input.value.toLocaleLowerCase();
    list.replaceChildren();
    entries.filter(e => (e.title + " " + (e.tags || "")).toLocaleLowerCase().includes(query))
      .slice(0, 30).forEach(e => {
        const li = document.createElement("li"), a = document.createElement("a");
        a.href = e.url; a.textContent = e.title; li.append(a); list.append(li);
      });
  };
  fetch(new URL(nav.dataset.qbIndex || "search-index.json", root)).then(r => r.ok ? r.json() : [])
    .then(posts => {
      entries.push(...posts.map(p => ({...p, url: new URL(p.url, root).href})));
      render(); renderPage();
    })
    .catch(() => {});
  let selected = -1;
  const select = index => {
    const links = [...list.querySelectorAll("a")];
    selected = Math.max(-1, Math.min(index, links.length - 1));
    links.forEach((link, i) => link.classList.toggle("selected", i === selected));
    if (selected >= 0) links[selected].scrollIntoView({block: "nearest"});
  };
  const open = () => { if (!dialog.open) dialog.showModal(); input.focus(); render(); select(-1); };
  nav.querySelector("[data-qb-search]")?.addEventListener("click", open);
  document.addEventListener("keydown", e => {
    if (themeToggle && e.altKey && !e.ctrlKey && !e.metaKey && e.key.toLowerCase() === "t") {
      e.preventDefault();
      if (!e.repeat) toggleTheme();
    }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "k") { e.preventDefault(); open(); }
  });
  input.addEventListener("input", () => { render(); select(-1); });
  dialog.addEventListener("keydown", e => {
    if (e.key === "ArrowDown" || e.key === "ArrowUp") {
      e.preventDefault();
      select(selected + (e.key === "ArrowDown" ? 1 : -1));
    } else if (e.key === "Enter" && selected >= 0 && e.target === input) {
      e.preventDefault();
      list.querySelectorAll("a")[selected]?.click();
    }
  });
  if (["localhost", "127.0.0.1", "[::1]"].includes(location.hostname)) {
    let version;
    setInterval(() => fetch(new URL(nav.dataset.qbVersion || "build-version.txt", root), {cache: "no-store"})
      .then(r => r.ok ? r.text() : null).then(v => {
        if (v && version && v !== version) location.reload();
        if (v) version = v;
      }).catch(() => {}), 2500);
  }
})();
