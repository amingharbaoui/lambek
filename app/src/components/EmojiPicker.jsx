import { startTransition, useEffect, useLayoutEffect, useMemo, useRef, useState } from "react";
import { Search } from "lucide-react";
import { appVersion, lambek } from "../lambek.js";
import { load, save } from "../storage.js";
import { language, t } from "../i18n.js";
import { boxOf, windowSize } from "../zoom.js";

// The emoji of Unicode, by group, with their names and keywords in the language of the app: Lambek gives them
// (Data/Forms/<language>.emoji, from Unicode CLDR), read once and kept with the version of the app: the engine is busy
// when it starts, and the picker opens full without waiting for it
const KEPT = "lambek.emoji.list";
let known = null;
let emojis = null;
function knownGroups() {
  if (!known) {
    const kept = load(KEPT, null);
    if (kept?.version === appVersion && kept.language === language && kept.groups?.length > 0) known = kept.groups;
  }
  return known;
}
function emojiList() {
  if (knownGroups()) return Promise.resolve(known);
  if (!emojis) {
    emojis = lambek("emojis", { language })
      .then((list) => {
        if (list?.groups?.length > 0) {
          known = list.groups;
          save(KEPT, { version: appVersion, language, groups: known });
        }
        return known ?? [];
      })
      // (not read this time: asked again at the next opening)
      .catch(() => {
        emojis = null;
        return [];
      });
  }
  return emojis;
}

// (asked for once the app is ready, so the picker opens full)
export function preloadEmoji() {
  emojiList();
}

const RECENT = "lambek.emoji.recent";
const COLUMNS = 8;
const SEEN = 48;
// (before any is chosen: the six most used in chats, then the ones chosen, the last first)
const FIRST = ["👍", "👎", "❤️", "😂", "🙏", "🤔"];
export function recentEmoji() {
  return load(RECENT, FIRST);
}
export function rememberEmoji(emoji) {
  save(RECENT, [emoji, ...recentEmoji().filter((other) => other !== emoji)].slice(0, 16));
}

// A grid of emoji by group, with a search on their names and keywords and the ones used last at the top; Escape or a
// click outside closes it, Enter takes the first one found
export default function EmojiPicker({ at, onPick, onClose }) {
  const [groups, setGroups] = useState(() => knownGroups() ?? []);
  // (the panel opens with the emoji in view, the two thousand others are written just after)
  const [full, setFull] = useState(false);
  const [query, setQuery] = useState("");
  const [place, setPlace] = useState(at);
  const box = useRef(null);
  const field = useRef(null);
  const sections = useRef([]);

  useEffect(() => {
    let live = true;
    emojiList().then((list) => live && setGroups(list));
    const rest = setTimeout(() => startTransition(() => setFull(true)), 60);
    field.current?.focus();
    const close = (event) => {
      if (event.type === "keydown" ? event.key === "Escape" : !box.current?.contains(event.target)) onClose();
    };
    document.addEventListener("mousedown", close);
    document.addEventListener("keydown", close);
    return () => {
      live = false;
      clearTimeout(rest);
      document.removeEventListener("mousedown", close);
      document.removeEventListener("keydown", close);
    };
  }, [onClose]);

  // (kept inside the window, above the button when there is no room under it)
  useLayoutEffect(() => {
    const element = box.current;
    if (!element) return;
    const { width, height } = boxOf(element);
    const room = windowSize();
    const left = Math.max(8, Math.min(at.x, room.width - width - 8));
    const top = at.y + height + 8 > room.height ? Math.max(8, at.top - height - 6) : at.y;
    setPlace({ x: left, y: top });
  }, [at, groups.length]);

  // What is searched: each word typed is the start of a word of the name or of a keyword
  const found = useMemo(() => {
    const words = query
      .toLocaleLowerCase(language)
      .normalize("NFD")
      .replace(/\p{M}/gu, "")
      .split(/\s+/)
      .filter(Boolean);
    if (words.length === 0) return null;
    const plain = (text) => text.toLocaleLowerCase(language).normalize("NFD").replace(/\p{M}/gu, "");
    return groups
      .flatMap((group) => group.emojis)
      .filter((item) => {
        const said = [item.label, ...(item.tags ?? [])].map(plain).join(" ").split(/[\s'’-]+/);
        return words.every((word) => said.some((part) => part.startsWith(word)));
      })
      .slice(0, 120);
  }, [query, groups]);

  const pick = (emoji) => {
    rememberEmoji(emoji);
    onPick(emoji);
  };
  const cell = (item) => (
    <button key={item.emoji} className="emoji-cell" onClick={() => pick(item.emoji)} title={item.label} aria-label={item.label}>
      {item.emoji}
    </button>
  );
  const recent = recentEmoji();

  return (
    <div className="emoji-picker" ref={box} role="dialog" aria-label={t("React")} style={{ left: place.x, top: place.y }}>
      <label className="emoji-search">
        <Search size={14} aria-hidden="true" />
        <input
          ref={field}
          value={query}
          placeholder={t("Search emoji")}
          onChange={(event) => setQuery(event.target.value)}
          onKeyDown={(event) => {
            if (event.key === "Enter" && found?.length) pick(found[0].emoji);
          }}
        />
      </label>
      {!found && groups.length > 0 && (
        <nav className="emoji-groups" aria-label={t("Groups")}>
          {groups.map((group, index) => (
            <button
              key={group.name}
              className="emoji-group"
              title={group.name}
              aria-label={group.name}
              onClick={() => sections.current[index]?.scrollIntoView({ block: "start" })}
            >
              {group.emojis[0]?.emoji}
            </button>
          ))}
        </nav>
      )}
      <div className="emoji-grid-wrap">
        {found ? (
          found.length > 0 ? (
            <div className="emoji-grid">{found.map(cell)}</div>
          ) : (
            <p className="emoji-none">{t("No emoji found. Try another word.")}</p>
          )
        ) : (
          <>
            <p className="emoji-heading">{t("Frequently used")}</p>
            <div className="emoji-grid">
              {recent.map((emoji) => (
                <button key={emoji} className="emoji-cell" onClick={() => pick(emoji)} aria-label={emoji}>
                  {emoji}
                </button>
              ))}
            </div>
            {groups.map((group, index) => (
              <section key={group.name} className="emoji-section" style={{ "--rows": Math.ceil(group.emojis.length / COLUMNS) }} ref={(node) => (sections.current[index] = node)}>
                <p className="emoji-heading">{group.name}</p>
                <div className="emoji-grid">{(full ? group.emojis : index === 0 ? group.emojis.slice(0, SEEN) : []).map(cell)}</div>
              </section>
            ))}
          </>
        )}
      </div>
    </div>
  );
}
