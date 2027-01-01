import { useState } from "react";
import Dialog from "./Dialog.jsx";
import { t } from "../i18n.js";

// A window over the app with its pages on the left and the one open on the right: the settings, the connectors
// (pages: { name: { label, icon, about, own } }; about: what the page is for; own: the page writes its title itself). It always opens on the first page
export default function Pages({ title, pages, onClose, children }) {
  const names = Object.keys(pages);
  const [page, setPage] = useState(names[0]);
  // The arrows go from one page to the next, as in any list of tabs
  function onKey(event) {
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (!step) return;
    event.preventDefault();
    const name = names[(names.indexOf(page) + step + names.length) % names.length];
    setPage(name);
    document.getElementById(`tab-${name}`)?.focus();
  }

  return (
    <Dialog title={title} className="paged" onClose={onClose}>
      <div className="pages-body">
        <div className="pages-list" role="tablist" aria-orientation="vertical" aria-label={title} onKeyDown={onKey}>
          {names.map((name) => {
            const Icon = pages[name].icon;
            return (
              <button key={name} type="button" role="tab" id={`tab-${name}`} aria-selected={page === name} aria-controls="page" tabIndex={page === name ? 0 : -1} onClick={() => setPage(name)}>
                <Icon size={16} aria-hidden="true" />
                {t(pages[name].label)}
              </button>
            );
          })}
        </div>
        <div id="page" key={page} className="page" role="tabpanel" aria-labelledby={`tab-${page}`}>
          {!pages[page].own && <h3>{t(pages[page].label)}</h3>}
          {pages[page].about && <p className="settings-about">{t(pages[page].about)}</p>}
          {children(page)}
        </div>
      </div>
    </Dialog>
  );
}
