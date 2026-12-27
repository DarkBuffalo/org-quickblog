(() => {
  const root = new URL("../", document.currentScript.src);
  const nav = document.querySelector(".quickblog-navigation");
  if (!nav) return;
  const toggle = nav.querySelector(".menu-toggle");
  if (toggle && nav.querySelector(".nav-menu")) {
    nav.dataset.qbMenuReady = "";
    toggle.addEventListener("click", () => {
      toggle.setAttribute("aria-expanded", toggle.getAttribute("aria-expanded") !== "true");
    });
  }
  const theme = nav.querySelector("[data-qb-theme]");
  const applyTheme = value => {
    document.documentElement.dataset.qbTheme = value;
    if (theme) theme.value = value;
  };
  let saved = "system";
  try { saved = localStorage.getItem("quickblog-theme") || saved; } catch (_) {}
  applyTheme(saved);
  theme?.addEventListener("change", () => {
    applyTheme(theme.value);
    try { localStorage.setItem("quickblog-theme", theme.value); } catch (_) {}
  });
  const dialog = document.createElement("dialog");
  dialog.className = "quickblog-palette";
  dialog.innerHTML = '<form method="dialog"><button aria-label="Fermer">×</button></form><label>Rechercher <input type="search" autocomplete="off"></label><ul></ul>';
  document.body.append(dialog);
  const input = dialog.querySelector("input"), list = dialog.querySelector("ul");
  let entries = [...nav.querySelectorAll("a[href]")].map(a => ({title: a.textContent, url: a.href}));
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
    .then(posts => { entries.push(...posts.map(p => ({...p, url: new URL(p.url, root).href}))); render(); })
    .catch(() => {});
  const open = () => { if (!dialog.open) dialog.showModal(); input.focus(); render(); };
  nav.querySelector("[data-qb-search]")?.addEventListener("click", open);
  document.addEventListener("keydown", e => {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "k") { e.preventDefault(); open(); }
  });
  input.addEventListener("input", render);
  if (["localhost", "127.0.0.1", "[::1]"].includes(location.hostname)) {
    let version;
    setInterval(() => fetch(new URL(nav.dataset.qbVersion || "build-version.txt", root), {cache: "no-store"})
      .then(r => r.ok ? r.text() : null).then(v => {
        if (v && version && v !== version) location.reload();
        if (v) version = v;
      }).catch(() => {}), 2500);
  }
})();
