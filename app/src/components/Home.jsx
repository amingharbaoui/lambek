import { useEffect, useRef, useState } from "react";
import { ChevronDown, Lightbulb, Plug } from "lucide-react";
import { GhostNodes } from "./Icons.jsx";
import ProofLine from "./ProofLine.jsx";
import { Disclaimer } from "./Composer.jsx";
import { language, t } from "../i18n.js";

const plurals = new Intl.PluralRules(language);

// A small button with a list that closes on a click outside or Escape
function Menu({ label, icon, align, children }) {
  const [open, setOpen] = useState(false);
  const box = useRef(null);

  useEffect(() => {
    if (!open) return;
    const close = (event) => {
      if (event.type === "keydown" ? event.key === "Escape" : !box.current?.contains(event.target)) setOpen(false);
    };
    document.addEventListener("mousedown", close);
    document.addEventListener("keydown", close);
    return () => {
      document.removeEventListener("mousedown", close);
      document.removeEventListener("keydown", close);
    };
  }, [open]);

  return (
    <div className="menu" ref={box}>
      <button className="menu-button" onClick={() => setOpen(!open)} aria-expanded={open}>
        {icon}
        {label}
        <ChevronDown size={13} />
      </button>
      {open && (
        <div className={`popover ${align === "right" ? "right" : ""}`} onClick={() => setOpen(false)}>
          {children}
        </div>
      )}
    </div>
  );
}

// The packs shown together, as one connector: files, services and logs are one system; a pack alone is its own group
// (in the order the engine gives them; the examples of a group taken from each of its packs in turn)
function groupsOf(categories) {
  const groups = new Map();
  for (const category of categories) {
    const id = category.group ?? category.pack;
    if (!groups.has(id)) groups.set(id, { id, title: category.groupTitle ?? category.title, packs: [] });
    groups.get(id).packs.push(category);
  }
  return [...groups.values()].map((group) => {
    const examples = [];
    const most = Math.max(...group.packs.map((pack) => pack.examples.length));
    for (let i = 0; i < most && examples.length < 4; i++) {
      for (const pack of group.packs) if (pack.examples[i] && examples.length < 4) examples.push(pack.examples[i]);
    }
    return {
      ...group,
      examples: group.packs.length === 1 ? group.packs[0].examples.slice(0, 3) : examples,
      actions: group.packs.reduce((sum, pack) => sum + pack.actions.length, 0),
      mcp: group.packs.every((pack) => pack.pack.startsWith("mcp-")),
      // (what the group holds, said under the pointer: "Fichiers, Journal d'audit, Système")
      summary: group.packs.length === 1 ? group.packs[0].summary : group.packs.map((pack) => pack.title).join(", "),
    };
  });
}

// On the home page, a sentence read as Lambek reads every sentence: its types written one letter after the other
// until they cancel and leave s, the sentence that holds
const MARK = "n n^r s o^l o";

// New chat: the sentence of Lambek, the composer, and one line of menus
export default function Home({ incognito, categories, engineError, onExample, onTools, children }) {
  const groups = groupsOf(categories);
  return (
    <section className="home">
      <div className="home-inner">
        {incognito ? (
          <div className="mark">
            <h1 className="wordmark incognito-mark">
              <GhostNodes size={28} strokeWidth={1.6} className="greeting-icon" />
              <span>{t("You're incognito")}</span>
            </h1>
          </div>
        ) : (
          <div className="mark">
            <h1 className="visually-hidden">Lambek</h1>
            <div className="mark-proof" aria-hidden="true">
              <ProofLine types={MARK} typing />
            </div>
          </div>
        )}

        {children}

        <div className="home-bar">
          <Menu label={t("Examples")} icon={<Lightbulb size={14} />}>
            {groups.map((group) => (
              <div key={group.id}>
                <div className="popover-group">{group.title}</div>
                {group.examples.map((example) => (
                  <button key={example} className="popover-item" onClick={() => onExample(example)}>
                    {example}
                  </button>
                ))}
              </div>
            ))}
          </Menu>
          <Disclaimer />
          <Menu label={t("Connectors")} icon={<Plug size={14} />} align="right">
            {groups.map((group) => (
              <div key={group.id} className="popover-item" title={group.summary}>
                {group.title}{" "}
                <span className="status-time">
                  {t("{0}, {1}", group.mcp ? "MCP" : t("Built in"), t(plurals.select(group.actions) === "one" ? "{0} action" : "{0} actions", group.actions))}
                </span>
              </div>
            ))}
            <button className="popover-item" onClick={onTools}>
              {t("Manage connectors…")}
            </button>
          </Menu>
        </div>

        {engineError && <p className="notice">{t("The engine did not start:")} {engineError}</p>}
      </div>
    </section>
  );
}
