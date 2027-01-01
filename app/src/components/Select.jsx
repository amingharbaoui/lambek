import { useEffect, useLayoutEffect, useMemo, useRef, useState } from "react";
import { Check, ChevronDown, Search } from "lucide-react";
import { language, t } from "../i18n.js";
import { boxOf, windowSize } from "../zoom.js";

// A list longer than this can be searched
const SEARCHED = 12;
const plain = (text) => text.toLocaleLowerCase(language).normalize("NFD").replace(/\p{M}/gu, "");

// One choice among several, in a menu of the app (never the list of the system): the choice made, then the others under it,
// the one made with its check. The arrows, Home, End and Enter choose, a letter goes to the first one that starts with
// it, Escape or a click outside closes; a long list opens on a field to search it
export default function Select({ id, value, options, onChange }) {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState("");
  const [at, setAt] = useState(0);
  const [up, setUp] = useState(false);
  const box = useRef(null);
  const list = useRef(null);
  const button = useRef(null);
  const search = useRef(null);
  const long = options.length > SEARCHED;
  const made = options.find((option) => option.value === value);
  const shown = useMemo(() => (query.trim() ? options.filter((option) => plain(option.label).includes(plain(query.trim()))) : options), [options, query]);

  function show() {
    setQuery("");
    setAt(Math.max(0, options.findIndex((option) => option.value === value)));
    setOpen(true);
  }
  function close() {
    setOpen(false);
    button.current?.focus();
  }
  function choose(option) {
    close();
    if (option && option.value !== value) onChange(option.value);
  }

  useEffect(() => {
    if (!open) return;
    const outside = (event) => !box.current?.contains(event.target) && setOpen(false);
    // (heard on its way down: a window over the app stops the click on its way up)
    document.addEventListener("mousedown", outside, true);
    return () => document.removeEventListener("mousedown", outside, true);
  }, [open]);

  // (over the button when there is more room there)
  useLayoutEffect(() => {
    if (!open) return;
    const here = boxOf(button.current);
    const below = windowSize().height - here.bottom;
    setUp(below < 320 && here.top > below);
    (long ? search.current : list.current)?.focus({ preventScroll: true });
  }, [open, long]);

  // (the row reached stays in view, inside the list only)
  useLayoutEffect(() => {
    const row = open && list.current?.children[at];
    if (!row) return;
    const room = list.current;
    if (row.offsetTop < room.scrollTop) room.scrollTop = row.offsetTop - 4;
    else if (row.offsetTop + row.offsetHeight > room.scrollTop + room.clientHeight) room.scrollTop = row.offsetTop + row.offsetHeight - room.clientHeight + 4;
  }, [open, at, shown]);

  function onKey(event) {
    if (!open) {
      if (["ArrowDown", "ArrowUp"].includes(event.key)) {
        event.preventDefault();
        show();
      }
      return;
    }
    const last = shown.length - 1;
    if (event.key === "ArrowDown") setAt((row) => Math.min(last, row + 1));
    else if (event.key === "ArrowUp") setAt((row) => Math.max(0, row - 1));
    else if (event.key === "Home" && !long) setAt(0);
    else if (event.key === "End" && !long) setAt(last);
    else if (event.key === "Enter" || (event.key === " " && !long)) choose(shown[at]);
    else if (event.key === "Escape") close();
    else if (event.key === "Tab") return setOpen(false);
    else {
      if (!long && event.key.length === 1) {
        const found = shown.findIndex((option) => plain(option.label).startsWith(plain(event.key)));
        if (found >= 0) setAt(found);
      }
      return;
    }
    event.preventDefault();
    event.stopPropagation();
  }

  return (
    <div className="select" ref={box} onKeyDown={onKey}>
      <button type="button" id={id} ref={button} className="select-button" aria-haspopup="listbox" aria-expanded={open} onClick={() => (open ? close() : show())}>
        <span>{made?.label ?? ""}</span>
        <ChevronDown size={14} aria-hidden="true" />
      </button>
      {open && (
        <div className={`select-menu ${up ? "up" : ""}`}>
          {long && (
            <label className="select-search">
              <Search size={14} aria-hidden="true" />
              <input
                ref={search}
                value={query}
                placeholder={t("Search")}
                aria-label={t("Search")}
                onChange={(event) => {
                  setQuery(event.target.value);
                  setAt(0);
                }}
              />
            </label>
          )}
          <ul className="select-list" role="listbox" ref={list} tabIndex={-1} aria-labelledby={id}>
            {shown.map((option, index) => (
              <li
                key={option.value}
                role="option"
                aria-selected={option.value === value}
                lang={option.lang}
                className={index === at ? "at" : ""}
                onMouseMove={() => at !== index && setAt(index)}
                onClick={() => choose(option)}
              >
                <span>{option.label}</span>
                {option.value === value && <Check size={14} aria-hidden="true" />}
              </li>
            ))}
          </ul>
          {shown.length === 0 && <p className="select-none">{t("Nothing found. Try another word.")}</p>}
        </div>
      )}
    </div>
  );
}
