import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { ChevronDown, Lightbulb } from "lucide-react";
import { GhostNodes } from "./Icons.jsx";
import ProofLine from "./ProofLine.jsx";
import { Disclaimer } from "./Composer.jsx";
import { answeringServer } from "./Servers.jsx";
import { t } from "../i18n.js";
import { boxOf, windowSize } from "../zoom.js";

// A small button with a list that closes on a click outside or Escape
function Menu({ label, icon, children }) {
  const [open, setOpen] = useState(false);
  const box = useRef(null);
  // As tall as the room under its button, never past the edge of the window; it scrolls when long
  const [room, setRoom] = useState(360);
  useLayoutEffect(() => {
    if (open) setRoom(Math.min(360, windowSize().height - boxOf(box.current).bottom - 16));
  }, [open]);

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
        <div className="popover" style={{ maxHeight: room }} onClick={() => setOpen(false)}>
          {children}
        </div>
      )}
    </div>
  );
}

// The examples of the packs shown together: files, services and logs are one system; a pack alone is its own group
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
    };
  });
}

// What to ask of a server, with the name of one that answers; each one works as it is
const ON_SERVER = [
  "How much space is left on {0}?",
  "Which services are stopped on {0}?",
  "Which programs use the most memory on {0}?",
  "Show the last errors of the system log of {0}",
  "Delete the .log files older than 30 days on {0}",
];

// The examples of the packs, then, when a server answers, those of the servers after the system
function examplesOf(categories) {
  const groups = groupsOf(categories);
  const server = answeringServer();
  if (server) groups.splice(1, 0, { id: "servers", title: t("Servers"), examples: ON_SERVER.map((example) => t(example, server)) });
  return groups;
}

// On the home page, a sentence read as Lambek reads every sentence: its types written one letter after the other
// until they cancel and leave s, the sentence that holds
const MARK = "n n^r s o^l o";

// New chat: the sentence of Lambek, the composer, the examples and the note
export default function Home({ incognito, categories, engineError, onExample, children }) {
  const groups = examplesOf(categories);
  return (
    <section className="home">
      <div className="home-inner">
        {incognito ? (
          <div className="mark">
            <h1 className="wordmark incognito-mark">
              <GhostNodes size={28} strokeWidth={1.6} className="greeting-icon" />
              <span>{t("You're incognito")}</span>
            </h1>
            <p className="incognito-about">{t("This chat disappears when you leave it.")}</p>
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
        </div>

        {engineError && <p className="notice">{t("The engine did not start:")} {engineError}</p>}
      </div>
    </section>
  );
}
