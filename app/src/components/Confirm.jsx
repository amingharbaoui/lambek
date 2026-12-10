import { useId, useState } from "react";
import { language, t } from "../i18n.js";

const plurals = new Intl.PluralRules(language);

// What a yes would do, asked right under the answer, in three levels:
// - a change that can be brought back (to the trash), or that only moves or adds: one link that says what it does;
// - a change for good: a small field where the user types the number of items that would go, and the link only works
//   when it is right, so the yes says the items were counted;
// - Cancel beside it. No dialog, no big button: the words say what happens, and a mark never stands for them alone.
export default function Confirm({ simulation, onRun, onCancel }) {
  const [typed, setTyped] = useState("");
  const field = useId();
  const changing = simulation.steps.filter((step) => step.count > 0);
  const count = changing.reduce((sum, step) => sum + step.count, 0);
  // (the steps are in the drawing above: the link only says to run them)
  const label = simulation.confirm ?? t("Run");

  if (simulation.final && simulation.confirmationCode) {
    const code = simulation.confirmationCode;
    const right = typed.trim().toUpperCase() === code;
    const what = simulation.confirm ? simulation.confirm.charAt(0).toLocaleLowerCase(language) + simulation.confirm.slice(1) : null;
    return (
      <div className="confirm final">
        <label htmlFor={field}>{what ? t("Type {0} to {1} for good:", code, what) : t("This cannot be undone. Type {0} to confirm:", code)}</label>
        <input
          id={field}
          className="confirm-code"
          value={typed}
          size={Math.max(2, code.length + 1)}
          autoComplete="off"
          spellCheck={false}
          onChange={(event) => setTyped(event.target.value)}
          onKeyDown={(event) => event.key === "Enter" && right && onRun(code)}
        />
        <button className="confirm-go danger" disabled={!right} onClick={() => onRun(code)}>
          {simulation.confirmVerb ?? t("Confirm")}
        </button>
        <span className="confirm-sep" aria-hidden="true">
          ·
        </span>
        <button className="confirm-cancel" onClick={onCancel}>
          {t("Cancel")}
        </button>
      </div>
    );
  }

  return (
    <div className="confirm">
      <button className="confirm-go" onClick={() => onRun(null)}>
        {label}
        {simulation.recoverable && ` ${t(plurals.select(count) === "one" ? "(it can be restored)" : "(they can be restored)")}`}
      </button>
      <span className="confirm-sep" aria-hidden="true">
        ·
      </span>
      <button className="confirm-cancel" onClick={onCancel}>
        {t("Cancel")}
      </button>
    </div>
  );
}
