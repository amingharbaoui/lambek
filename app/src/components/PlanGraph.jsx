import { useRef } from "react";
import { parameterName } from "../i18n.js";
import { useSay } from "../talk.js";
import Caption, { placeOf } from "./Caption.jsx";

// The plan of an answer, drawn in the answer itself, to look at only: what is changed is said in the chat. It sits on
// the same small sheet as a question of Lambek over the chat box: a box per step with its number in the color of the
// margin, in the order the steps depend on each other (left to right, or top to bottom past three), an arrow for each
// dependency. A new plan draws
// itself, box after box and then its arrows, the words of a box written from left to right once it is closed; while
// Lambek simulates or runs it, the state of each step changes in place and the step at work is on a light row, as the
// chosen line of a question; a plan changed from the chat draws again only the boxes it changed. Every size is fixed,
// so nothing is measured, and nothing moves for those who ask for less motion.
// (wide and tall enough for a title and two lines of values: a word cut in half says nothing)
const WIDEST = 260;
const HEIGHT = 66;
const BOARD = 694;
const ACROSS = 3;
const ARROW_GAP = 24;
const ROW_GAP = 12;
// Drawn as a pen would: the outline of one box, then the next, each line once its two boxes are there; the words
// come once their box is closed
const STAGGER = 300;
const DRAW = 360;
const LINE = 240;

// Where each step stands: a column for each level, the whole drawing within the width of an answer; past three levels, a
// row for each one instead
function place(plan) {
  const levels = plan.levels?.length ? [...plan.levels] : [plan.steps.map((step) => step.step)];
  // (a step that no level names goes after the others)
  const named = new Set(levels.flat());
  levels.push(...plan.steps.filter((step) => !named.has(step.step)).map((step) => [step.step]));
  const down = levels.length > ACROSS;
  const across = down ? Math.min(ACROSS, Math.max(...levels.map((level) => level.length))) : levels.length;
  const gap = down ? ROW_GAP : ARROW_GAP;
  const box = Math.min(WIDEST, Math.floor((BOARD - (across - 1) * gap) / across));
  const at = new Map();
  levels.forEach((level, i) => level.forEach((number, j) => at.set(number, down ? { x: j * (box + gap), y: i * (HEIGHT + ARROW_GAP) } : { x: i * (box + gap), y: j * (HEIGHT + ROW_GAP) })));
  const width = Math.max(...[...at.values()].map((point) => point.x)) + box;
  const height = Math.max(...[...at.values()].map((point) => point.y)) + HEIGHT;
  return { at, box, down, width, height };
}

// From the edge of one box to the facing edge of the next; a box out of line turns the arrow once, half way
function arrow(from, to, box, down) {
  if (down) {
    const x1 = from.x + box / 2;
    const y1 = from.y + HEIGHT;
    const x2 = to.x + box / 2;
    const y2 = to.y - 1;
    const middle = y2 - ARROW_GAP / 2;
    return {
      line: x1 === x2 ? `M ${x1} ${y1} V ${y2 - 5}` : `M ${x1} ${y1} V ${middle} H ${x2} V ${y2 - 5}`,
      head: `${x2 - 3.5},${y2 - 6} ${x2},${y2} ${x2 + 3.5},${y2 - 6}`,
    };
  }
  const x1 = from.x + box;
  const y1 = from.y + HEIGHT / 2;
  const x2 = to.x - 1;
  const y2 = to.y + HEIGHT / 2;
  const middle = x2 - ARROW_GAP / 2;
  return {
    line: y1 === y2 ? `M ${x1} ${y1} H ${x2 - 5}` : `M ${x1} ${y1} H ${middle} V ${y2} H ${x2 - 5}`,
    head: `${x2 - 6},${y2 - 3.5} ${x2},${y2} ${x2 - 6},${y2 + 3.5}`,
  };
}

// What the step has become: running, run, simulated, or only read. A mark and a word, never a color: all neutral
function stateOf(step, message, say) {
  const ran = message.execution?.steps.find((item) => item.step === step.step);
  if (ran) {
    if (ran.status === "Completed") return { mark: "✓", word: say("Done"), count: ran.count };
    if (ran.status === "Skipped") return { mark: "–", word: say("Skipped") };
    return { mark: "✗", word: say("Failed"), kind: "bad" };
  }
  const busy = message.busy;
  if (busy && ["Simulate", "Run"].includes(busy.stage) && busy.step === step.step) return { mark: "●", word: say("in progress"), kind: "now" };
  const simulated = message.simulation?.steps.find((item) => item.step === step.step);
  if (simulated) {
    if (simulated.status === "Ready") return { mark: "○", word: say("ready"), count: simulated.count };
    return { mark: "✗", word: say("Failed"), kind: "bad" };
  }
  if (!step.action) return { mark: "?", word: say("needs input"), kind: "ask" };
  if (step.status === "Ready") return { mark: "○", word: say("ready") };
  if (["Blocked", "Invalid", "Unsupported"].includes(step.status)) return { mark: "✗", word: say("blocked"), kind: "bad" };
  return { mark: "?", word: say("needs input"), kind: "ask" };
}

function valuesOf(step, say) {
  return Object.entries(step.parameters ?? {})
    .map(([name, value]) => `${parameterName(name, say)} ${value}`)
    .join(", ");
}

// What a box shows: its words; a box draws again only when they change
const shapeOf = (step) => `${step.step}|${step.action}|${step.title}|${JSON.stringify(step.parameters ?? {})}`;

export default function PlanGraph({ message, before = null }) {
  const say = useSay();
  const { plan } = message;
  const { at, box, down, width, height } = place(plan);
  // Drawn once, when it is new (an answer opened later is simply there)
  const live = useRef(Boolean(message.busy) || Date.now() - (message.at ?? 0) < 8000).current;
  // A plan changed from the chat: the boxes that did not change are already there
  const kept = new Set((before?.steps ?? []).map(shapeOf));
  const order = plan.steps.filter((step) => !kept.has(shapeOf(step))).map((step) => step.step);
  const delayOf = (number) => Math.max(0, order.indexOf(number)) * STAGGER;
  const drawn = (number) => live && order.includes(number);

  const states = plan.steps.map((step) => ({ step, state: stateOf(step, message, say), values: valuesOf(step, say) }));
  const where = placeOf(say, (plan.targets ?? []).map((target) => target.name));
  const caption = captionOf(say, plan, message, states, where);
  // (only the marks the drawing shows, each with its word, in the order a plan goes through them; when they are all the
  // same, the line over the drawing says it)
  const marks = [...new Set(states.map(({ state }) => state.mark))]
    .sort((a, b) => MARKS.indexOf(a) - MARKS.indexOf(b))
    .map((mark) => [mark, LEGEND[mark](say)]);
  const said = states.map(({ step, state, values }) => `${step.step}. ${step.title ?? step.clause}${values ? ` (${values})` : ""}: ${state.word}${state.count > 0 ? ` ${state.count}` : ""}`).join("; ");

  return (
    <div className="plan-graph">
      <Caption text={caption} />
      <div className="plan-graph-board" role="img" aria-label={`${say("Plan")}: ${said}`} style={{ width, height }}>
        <svg className="plan-graph-lines" width={width} height={height} aria-hidden="true">
          {plan.steps.map((step) => {
            const point = at.get(step.step);
            return (
              <rect
                key={shapeOf(step)}
                className={`plan-box ${drawn(step.step) ? "draw" : ""} ${stateOf(step, message, say).kind === "now" ? "now" : ""}`}
                x={point.x + 0.5}
                y={point.y + 0.5}
                width={box - 1}
                height={HEIGHT - 1}
                rx="4"
                pathLength="1"
                style={{ "--delay": `${delayOf(step.step)}ms`, "--draw": `${DRAW}ms` }}
              />
            );
          })}
          {plan.edges.map((edge) => {
            if (!at.has(edge.from) || !at.has(edge.to)) return null;
            const { line, head } = arrow(at.get(edge.from), at.get(edge.to), box, down);
            const fresh = drawn(edge.from) || drawn(edge.to);
            const delay = Math.max(delayOf(edge.from), delayOf(edge.to)) + DRAW;
            return (
              <g key={`${edge.from}-${edge.to}-${line}`} className={`plan-arrow ${live && fresh ? "draw" : ""}`} style={{ "--delay": `${delay}ms`, "--draw": `${LINE}ms` }}>
                <path d={line} pathLength="1" />
                <polygon points={head} />
              </g>
            );
          })}
        </svg>
        {states.map(({ step, state, values }) => {
          const point = at.get(step.step);
          return (
            <div
              key={shapeOf(step)}
              className={`plan-step ${drawn(step.step) ? "draw" : ""}`}
              style={{ left: point.x, top: point.y, width: box, height: HEIGHT, "--delay": `${delayOf(step.step) + DRAW}ms` }}
              aria-hidden="true"
            >
              <span className="plan-step-head">
                <span className="plan-step-number">{step.step}</span>
                <span className="plan-step-title" title={step.title ?? step.clause}>{step.title ?? step.clause}</span>
                <span key={state.mark} className={`plan-step-state ${state.kind ?? ""}`}>
                  {state.mark}
                  {state.count > 0 && <span> {state.count}</span>}
                </span>
              </span>
              <span className="plan-step-values">{values}</span>
            </div>
          );
        })}
      </div>
      {marks.length > 1 && (
        <p className="plan-graph-legend" aria-hidden="true">
          {marks.map(([mark, word]) => (
            <span key={mark}>
              <span className="plan-graph-mark">{mark}</span> {word}
            </span>
          ))}
        </p>
      )}
    </div>
  );
}

const MARKS = ["?", "○", "●", "✓", "–", "✗"];
const LEGEND = {
  "?": (say) => say("needs input"),
  "○": (say) => say("ready"),
  "●": (say) => say("in progress"),
  "✓": (say) => say("done"),
  "–": (say) => say("skipped"),
  "✗": (say) => say("failed"),
};

// What the drawing is, where, and how it ended: a failure first, then what was done, else what it is
function captionOf(say, plan, message, states, where) {
  const count = plan.steps.length;
  const failed = states.find(({ state }) => state.kind === "bad");
  if (message.execution && failed) return say("Step {0} failed on {1}. The next steps did not run.", failed.step.step, where);
  if (message.execution) return say("{0} steps done on {1}.", states.filter(({ state }) => state.mark === "✓").length, where);
  return say("{0} steps on {1}, in the order of the arrows.", count, where);
}
