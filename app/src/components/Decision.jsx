import { useEffect, useRef, useState } from "react";
import { PiArrowElbowDownLeftBold } from "react-icons/pi";
import { useSay } from "../talk.js";

const SHOWN = 4;

// A question of Lambek, at the top of the box one writes in: the question, the lines it would touch, then the choices, the
// chosen one on a light row. One picks with a click, or with the arrows and Enter while nothing is written; what one
// writes under them answers otherwise. Esc cancels, or skips (as the button beside the field, Composer.jsx) a question
// that Lambek can answer itself. A choice that
// changes things for good (code) asks for the number of items it would take, typed in the same box.
export function Decision({ question, note, lines = [], choices, quiet = false, keys, onSkip = null, onPick, onCancel = null }) {
  const say = useSay();
  const [chosen, setChosen] = useState(0);
  // (where each part starts, as it writes itself line after line)
  const shown = 1 + Math.min(lines.length, SHOWN + 1);

  // The keys of the box while nothing is written in it; whether the question took this one
  keys.current = (event) => {
    if (event.shiftKey || event.ctrlKey || event.metaKey || event.altKey || event.nativeEvent?.isComposing || event.isComposing) return false;
    if (event.key === "ArrowDown" || event.key === "ArrowUp") setChosen((index) => (index + (event.key === "ArrowDown" ? 1 : choices.length - 1)) % choices.length);
    else if (event.key === "Enter") onPick(chosen);
    else if (event.key === "Escape" && onSkip) onSkip();
    else if (event.key === "Escape" && onCancel) onCancel();
    else return false;
    return true;
  };

  // The same keys after a click elsewhere: never in another field, a menu or a dialog, and Enter is left to a button that
  // has the focus
  const own = useRef(keys);
  useEffect(() => {
    const held = own.current;
    function onAway(event) {
      const here = document.activeElement;
      if (event.defaultPrevented) return;
      if (here && (here.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(here.tagName))) return;
      if (here?.closest?.("[role=menu], [role=dialog]")) return;
      if (event.key === "Enter" && here && ["BUTTON", "A"].includes(here.tagName)) return;
      if (held.current?.(event)) {
        event.preventDefault();
        event.stopPropagation();
      }
    }
    window.addEventListener("keydown", onAway, true);
    return () => window.removeEventListener("keydown", onAway, true);
  }, []);

  return (
    <div className="decision" role="group" aria-label={question}>
      {/* (a question already asked in the chat is not asked again here: only its choices are) */}
      {!quiet && (
        <p className="decision-question" style={{ "--i": 0 }}>
          {question}
          {note && <span className="decision-note"> {note}</span>}
        </p>
      )}
      {lines.length > 0 && (
        <ul className="decision-lines" style={{ "--i": 1 }}>
          {lines.slice(0, SHOWN).map((line, index) => (
            <li key={line} style={{ "--i": 1 + index }}>
              {line}
            </li>
          ))}
          {lines.length > SHOWN && (
            <li style={{ "--i": 1 + SHOWN }}>
              {say(say.one(lines.length - SHOWN) ? "and {0} other" : "and {0} more", lines.length - SHOWN)}
            </li>
          )}
        </ul>
      )}
      <div className="decision-choices" role="listbox" aria-label={question} style={{ "--i": shown }}>
        {choices.map((label, index) => (
          <div
            key={label}
            role="option"
            aria-selected={chosen === index}
            className={`decision-choice ${chosen === index ? "chosen" : ""}`}
            style={{ "--i": shown + index }}
            onMouseEnter={() => setChosen(index)}
            // (the box keeps the focus: one goes on writing in it)
            onMouseDown={(event) => event.preventDefault()}
            onClick={() => onPick(index)}
          >
            <span className="decision-label">{label}</span>
            {chosen === index && <PiArrowElbowDownLeftBold size={13} aria-hidden="true" />}
          </div>
        ))}
      </div>
    </div>
  );
}

// What a yes to a plan would do, asked with the words of the engine: yes or cancel. The items it would change are not
// listed here, there may be thousands: they open under the answer (PlanActions.jsx)
export default function Approval({ simulation, keys, onRun, onCode, onCancel }) {
  const say = useSay();
  const code = simulation.final ? simulation.confirmationCode : null;
  const count = simulation.steps.reduce((sum, step) => sum + (step.count ?? 0), 0);
  const what = simulation.confirm ?? say("Run");
  // (what the question does not say already: where the items go when they can come back)
  const note =
    !code && simulation.recoverable
      ? say(say.one(count) ? "It goes to the trash and can be restored." : "They go to the trash and can be restored.")
      : null;
  return (
    <Decision
      question={say("{0}?", what)}
      note={note}
      choices={[what, say("Cancel")]}
      keys={keys}
      onPick={(index) => (index > 0 ? onCancel() : code ? onCode(code) : onRun())}
      onCancel={onCancel}
    />
  );
}
