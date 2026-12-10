import { useState } from "react";
import { parameterName, t } from "../i18n.js";

// The plan of an answer, drawn in the answer itself: one box per step, in the order the steps depend on each other
// (left to right), an arrow for each dependency. Every size is fixed, so the arrows need no measuring.
const WIDTH = 280;
const HEIGHT = 52;
const COLUMN_GAP = 56;
const ROW_GAP = 12;

// Where each step stands: its column is its level, its row its place in that level
function place(plan) {
  const levels = plan.levels?.length ? plan.levels : [plan.steps.map((step) => step.step)];
  const at = new Map();
  levels.forEach((level, column) => level.forEach((number, row) => at.set(number, { x: column * (WIDTH + COLUMN_GAP), y: row * (HEIGHT + ROW_GAP) })));
  // (a step that no level names goes after the others, on the first row)
  plan.steps.forEach((step) => {
    if (!at.has(step.step)) at.set(step.step, { x: levels.length * (WIDTH + COLUMN_GAP), y: 0 });
  });
  const width = Math.max(...[...at.values()].map((point) => point.x)) + WIDTH;
  const height = Math.max(...[...at.values()].map((point) => point.y)) + HEIGHT;
  return { at, width, height };
}

// From the right edge of one box to the left edge of the next; a step down or up turns once, half way
function arrow(from, to) {
  const x1 = from.x + WIDTH;
  const y1 = from.y + HEIGHT / 2;
  const x2 = to.x - 2;
  const y2 = to.y + HEIGHT / 2;
  if (y1 === y2) return `M ${x1} ${y1} H ${x2}`;
  const middle = x1 + (x2 - x1) / 2;
  return `M ${x1} ${y1} H ${middle} V ${y2} H ${x2}`;
}

// What the step has become: run, simulated, or only read. A mark and a word, never a color alone
function stateOf(step, message) {
  const ran = message.execution?.steps.find((item) => item.step === step.step);
  if (ran) {
    if (ran.status === "Completed") return { mark: "✓", word: t("Done"), count: ran.count };
    if (ran.status === "Skipped") return { mark: "–", word: t("Skipped") };
    return { mark: "✗", word: t("Failed"), kind: "bad" };
  }
  const simulated = message.simulation?.steps.find((item) => item.step === step.step);
  if (simulated) {
    if (simulated.status === "Ready") return { mark: "○", word: t("ready"), count: simulated.count };
    return { mark: "✗", word: t("Failed"), kind: "bad" };
  }
  if (!step.action) return { mark: "?", word: t("needs input"), kind: "ask" };
  if (step.status === "Ready") return { mark: "○", word: t("ready") };
  if (["Blocked", "Invalid", "Unsupported"].includes(step.status)) return { mark: "✗", word: t("blocked"), kind: "bad" };
  return { mark: "?", word: t("needs input"), kind: "ask" };
}

function parametersOf(step) {
  return Object.entries(step.parameters ?? {})
    .map(([name, value]) => `${parameterName(name)} ${value}`)
    .join(" · ");
}

export default function PlanGraph({ message, selected, onSelect, onEdit }) {
  const { plan } = message;
  const { at, width, height } = place(plan);
  const step = plan.steps.find((item) => item.step === selected);

  return (
    <div className="plan-graph">
      <div className="plan-graph-board" role="group" aria-label={t("Plan")} style={{ width, height }}>
        <svg className="plan-graph-arrows" width={width} height={height} aria-hidden="true">
          <defs>
            <marker id={`plan-head-${plan.id}`} orient="auto" markerWidth="6" markerHeight="6" refX="5" refY="3">
              <path d="M0 0 L6 3 L0 6 Z" />
            </marker>
          </defs>
          {plan.edges.map((edge) =>
            at.has(edge.from) && at.has(edge.to) ? (
              <path key={`${edge.from}-${edge.to}`} d={arrow(at.get(edge.from), at.get(edge.to))} markerEnd={`url(#plan-head-${plan.id})`} />
            ) : null,
          )}
        </svg>
        {plan.steps.map((item) => {
          const point = at.get(item.step);
          const state = stateOf(item, message);
          const values = parametersOf(item);
          return (
            <button
              key={item.step}
              className={`plan-step ${item.step === selected ? "selected" : ""}`}
              style={{ left: point.x, top: point.y, width: WIDTH, height: HEIGHT }}
              aria-pressed={item.step === selected}
              title={values || item.clause}
              onClick={() => onSelect(item.step === selected ? null : item.step)}
            >
              <span className="plan-step-head">
                <span className="plan-step-number">{item.step}</span>
                <span className="plan-step-title">{item.title ?? item.clause}</span>
                <span className={`plan-step-state ${state.kind ?? ""}`} title={state.word}>
                  {state.mark}
                  {state.count > 0 && <span className="tk-number"> {state.count}</span>}
                  <span className="visually-hidden"> {state.word}</span>
                </span>
              </span>
              <span className="plan-step-values">{values || "—"}</span>
            </button>
          );
        })}
      </div>
      {step && <StepEditor key={`${plan.id}-${step.step}`} step={step} onEdit={onEdit} />}
    </div>
  );
}

// Choices use their exact value, other fields the readable one (5 GB, 30 days)
function initialValue(step, item) {
  const source = item.kind === "choice" ? step.exact : step.parameters;
  return source?.[item.name] ?? "";
}

// The values of the chosen step, to change one: those it has and those it needs first, the others on demand
function StepEditor({ step, onEdit }) {
  const [values, setValues] = useState(() => Object.fromEntries(step.schema.map((item) => [item.name, initialValue(step, item)])));
  const [all, setAll] = useState(false);
  const [saving, setSaving] = useState(null);
  const [error, setError] = useState(null);
  const shown = step.schema.filter((item) => all || item.required || initialValue(step, item) !== "");
  const hidden = step.schema.length - shown.length;

  async function apply(name) {
    setSaving(name);
    setError(null);
    try {
      await onEdit(step.step, name, values[name]);
    } catch (problem) {
      setError(String(problem));
    } finally {
      setSaving(null);
    }
  }

  return (
    <div className="plan-editor" aria-label={`${t("Step")} ${step.step}`}>
      {shown.map((item) => (
        <div key={item.name} className="plan-field">
          <label htmlFor={`field-${step.step}-${item.name}`}>
            {parameterName(item.name)}
            {item.required && <span className="visually-hidden"> ({t("Required")})</span>}
            {item.required && <span aria-hidden="true">*</span>}
          </label>
          {item.kind === "choice" ? (
            <select id={`field-${step.step}-${item.name}`} value={values[item.name]} onChange={(event) => setValues({ ...values, [item.name]: event.target.value })}>
              <option value="">—</option>
              {item.choices.map((choice) => (
                <option key={choice} value={choice}>
                  {choice}
                </option>
              ))}
            </select>
          ) : (
            <input
              id={`field-${step.step}-${item.name}`}
              value={values[item.name]}
              placeholder={item.kind === "size" ? "5 GB" : item.kind === "duration" ? "30 days" : ""}
              onChange={(event) => setValues({ ...values, [item.name]: event.target.value })}
              onKeyDown={(event) => event.key === "Enter" && apply(item.name)}
            />
          )}
          <button className="plan-set" onClick={() => apply(item.name)} disabled={saving !== null || values[item.name] === initialValue(step, item)}>
            {saving === item.name ? "…" : t("Set")}
          </button>
        </div>
      ))}
      {hidden > 0 && (
        <button className="plan-more" onClick={() => setAll(true)}>
          {t("{0} more", hidden)}
        </button>
      )}
      {error && <p className="plan-error">{error}</p>}
      {step.questions.length > 0 && <p className="plan-question">{step.questions.join(" ")}</p>}
    </div>
  );
}
