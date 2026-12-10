import { useEffect, useId, useRef, useState } from "react";
import { PiArrowElbowDownLeftBold } from "react-icons/pi";
import { language, t } from "../i18n.js";

const plurals = new Intl.PluralRules(language);
const SHOWN = 4;

// A question of Lambek over the chat box, written as a page is: the question, the lines it would touch, then the
// choices as numbered lines, the chosen one on a light row. Chosen with the arrows and Enter, with its number, or with a
// click; Esc cancels. A question that is more than yes or no ends with a free line, to answer otherwise or say more.
// A choice that changes things for good asks, once chosen, for the number of items it would take, typed.
export function Decision({
  question,
  note,
  lines = [],
  choices,
  free = false,
  code = null,
  onPick,
  onSay,
  onCancel,
}) {
  const [chosen, setChosen] = useState(0);
  const [typing, setTyping] = useState(false);
  const [typed, setTyped] = useState("");
  const [said, setSaid] = useState("");
  const panel = useRef(null);
  const freeField = useRef(null);
  const field = useId();
  const count = choices.length + (free ? 1 : 0);
  const freeIndex = free ? choices.length : -1;
  // (where each part starts, line after line, as the page is written)
  const shown = 1 + Math.min(lines.length, SHOWN + 1);

  // The keys go to the question as soon as it is asked
  useEffect(() => {
    panel.current?.focus();
  }, []);

  // On the free line, the keys write in it
  useEffect(() => {
    if (chosen === freeIndex) freeField.current?.focus();
    else if (document.activeElement === freeField.current) panel.current?.focus();
  }, [chosen, freeIndex]);

  function choose(index) {
    if (index === freeIndex) return setChosen(index);
    if (index === 0 && code) return setTyping(true);
    onPick(index);
  }

  function onKey(event) {
    const key = event.key;
    if (event.target.tagName === "INPUT") {
      if (key === "Escape") {
        event.preventDefault();
        setTyping(false);
        setChosen(0);
        panel.current?.focus();
      } else if ((key === "ArrowUp" || key === "ArrowDown") && event.target === freeField.current) {
        event.preventDefault();
        setChosen(key === "ArrowUp" ? freeIndex - 1 : 0);
      }
      return;
    }
    // (a letter on a question with a free line starts writing in it; without one, it goes to the chat box)
    if (
      free &&
      key.length === 1 &&
      !/^[1-9]$/.test(key) &&
      !event.ctrlKey &&
      !event.metaKey &&
      !event.altKey
    ) {
      setChosen(freeIndex);
      freeField.current?.focus();
      return;
    }
    if (key === "ArrowDown" || key === "ArrowUp")
      setChosen((index) => (index + (key === "ArrowDown" ? 1 : count - 1)) % count);
    else if (key === "Enter") choose(chosen);
    else if (key === "Escape") onCancel();
    else if (/^[1-9]$/.test(key) && Number(key) <= count) choose(Number(key) - 1);
    else return;
    event.preventDefault();
    event.stopPropagation();
  }

  const right = code && typed.trim().toUpperCase() === code;

  return (
    <div
      className="decision"
      ref={panel}
      tabIndex={-1}
      onKeyDown={onKey}
      role="group"
      aria-label={question}
    >
      <p className="decision-question" style={{ "--i": 0 }}>
        {question}
        {note && <span className="decision-note"> {note}</span>}
      </p>
      {lines.length > 0 && (
        <ul className="decision-lines" style={{ "--i": 1 }}>
          {lines.slice(0, SHOWN).map((line, index) => (
            <li key={line} style={{ "--i": 1 + index }}>
              {line}
            </li>
          ))}
          {lines.length > SHOWN && (
            <li className="decision-more" style={{ "--i": 1 + SHOWN }}>
              {t(
                plurals.select(lines.length - SHOWN) === "one" ? "and {0} other" : "and {0} more",
                lines.length - SHOWN,
              )}
            </li>
          )}
        </ul>
      )}
      <div
        className="decision-choices"
        role="listbox"
        aria-label={question}
        style={{ "--i": shown }}
      >
        {choices.map((label, index) => (
          <div
            key={label}
            role="option"
            aria-selected={chosen === index}
            className={`decision-choice ${chosen === index ? "chosen" : ""}`}
            style={{ "--i": shown + index }}
            onMouseEnter={() => !typing && chosen !== freeIndex && setChosen(index)}
            onClick={() => choose(index)}
          >
            <span className="decision-number">{index + 1}</span>
            <span>{label}</span>
          </div>
        ))}
        {free && (
          <div
            role="option"
            aria-selected={chosen === freeIndex}
            className={`decision-choice decision-free ${chosen === freeIndex ? "chosen" : ""}`}
            style={{ "--i": shown + choices.length }}
            onClick={() => setChosen(freeIndex)}
          >
            <span className="decision-number">{freeIndex + 1}</span>
            <input
              ref={freeField}
              value={said}
              placeholder={t("Answer otherwise, or say more…")}
              aria-label={t("Answer otherwise, or say more…")}
              onFocus={() => setChosen(freeIndex)}
              onChange={(event) => setSaid(event.target.value)}
              onKeyDown={(event) => event.key === "Enter" && said.trim() && onSay(said.trim())}
            />
          </div>
        )}
      </div>
      {typing && (
        <div className="decision-code">
          <label htmlFor={field}>{t("Type {0} to confirm:", code)}</label>
          <input
            id={field}
            autoFocus
            value={typed}
            size={Math.max(2, code.length + 1)}
            autoComplete="off"
            spellCheck={false}
            onChange={(event) => setTyped(event.target.value)}
            onKeyDown={(event) => event.key === "Enter" && right && onPick(0, code)}
          />
        </div>
      )}
      <p className="decision-keys" aria-hidden="true" style={{ "--i": shown + count }}>
        <kbd className="keycap">↑</kbd>
        <kbd className="keycap">↓</kbd>
        <span>{t("choose")}</span>
        <kbd className="keycap">
          <PiArrowElbowDownLeftBold size={11} />
        </kbd>
        <span>{t("confirm")}</span>
        <kbd className="keycap">Esc</kbd>
        <span>{t("cancel")}</span>
      </p>
    </div>
  );
}

// What a yes to a plan would do, asked with the words of the engine: yes or cancel, so no free line
export default function Approval({ simulation, onRun, onCancel }) {
  const code = simulation.final ? simulation.confirmationCode : null;
  const count = simulation.steps.reduce((sum, step) => sum + (step.count ?? 0), 0);
  const what = simulation.confirm ?? t("Run");
  // (what the question does not say already: where the items go when they can come back)
  const note =
    !code && simulation.recoverable
      ? t(
          plurals.select(count) === "one"
            ? "It goes to the trash and can be restored."
            : "They go to the trash and can be restored.",
        )
      : null;
  return (
    <Decision
      question={t("{0}?", what)}
      note={note}
      lines={simulation.steps.flatMap((step) => step.affected ?? [])}
      choices={[what, t("Cancel")]}
      code={code}
      onPick={(index, typedCode) => (index === 0 ? onRun(typedCode ?? null) : onCancel())}
      onCancel={onCancel}
    />
  );
}
