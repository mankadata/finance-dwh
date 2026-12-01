// Chapters of the build log. To add a page: create site/content/<file>.md and add a line here.
const TABS = [
  { id: "overview", title: "0 Overview", file: "00-overview.md" },
  { id: "setup", title: "1 Setup", file: "01-setup.md" },
  { id: "source-data", title: "2 Source data", file: "02-source-data.md" },
  { id: "ingestion", title: "3 Ingestion", file: "03-ingestion.md" },
  { id: "data-model", title: "4 Data model", file: "04-data-model.md" },
  { id: "stored-procedures", title: "5 Stored procedures", file: "05-stored-procedures.md" },
  { id: "data-quality", title: "6 Data quality", file: "06-data-quality.md" },
  { id: "performance", title: "7 Performance", file: "07-performance.md" },
  { id: "glossary", title: "Glossary", file: "90-glossary.md" },
  { id: "learn", title: "Learn more", file: "91-learn-more.md" },
];

mermaid.initialize({ startOnLoad: false, theme: "neutral" });

function currentTab() {
  const id = location.hash.replace("#", "");
  return TABS.find((t) => t.id === id) || TABS[0];
}

function renderTabs(active) {
  const nav = document.getElementById("tabs");
  nav.innerHTML = TABS.map(
    (t) => `<a href="#${t.id}" class="${t.id === active.id ? "active" : ""}">${t.title}</a>`
  ).join("");
}

function renderPager(active) {
  const i = TABS.indexOf(active);
  const prev = TABS[i - 1];
  const next = TABS[i + 1];
  document.getElementById("pager").innerHTML =
    (prev ? `<a href="#${prev.id}">&larr; ${prev.title}</a>` : "<span></span>") +
    (next ? `<a href="#${next.id}">${next.title} &rarr;</a>` : "<span></span>");
}

async function renderContent(active) {
  const el = document.getElementById("content");
  try {
    const res = await fetch(`content/${active.file}`, { cache: "no-cache" });
    if (!res.ok) throw new Error(res.status);
    const md = await res.text();
    el.innerHTML = marked.parse(md);
    // turn ```mermaid code blocks into diagrams
    el.querySelectorAll("code.language-mermaid").forEach((code) => {
      const div = document.createElement("div");
      div.className = "mermaid";
      div.textContent = code.textContent;
      code.parentElement.replaceWith(div);
    });
    await mermaid.run({ nodes: el.querySelectorAll(".mermaid") });
  } catch (err) {
    el.innerHTML = `<p>Could not load <code>${active.file}</code> (${err.message}).</p>`;
  }
  window.scrollTo(0, 0);
}

function render() {
  const active = currentTab();
  renderTabs(active);
  renderPager(active);
  renderContent(active);
}

window.addEventListener("hashchange", render);
render();
