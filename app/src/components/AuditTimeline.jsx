import { useSay } from "../talk.js";
import Caption from "./Caption.jsx";
import { formatTime } from "../clock.js";

// The audit log read from the chat, drawn when it shows what its table cannot: which run reached which place, and how
// each ended there. A lane for each place (this machine, each server), a column for each run, in the order they were
// written; in each column a mark where the run went (done, only simulated, failed), the marks of one run joined by a
// line. It sits on the same small sheet as the plan and the questions of Lambek, and draws itself as they do: the
// lanes first, then each run in turn. Shown only when there are two runs or more over two places or more: otherwise
// the table says it all. Every size is fixed, so nothing is measured, and nothing moves for those who ask for less.
const LABEL = 128;
const COLUMN = 64;
const LANE = 26;
const TOP = 38;
// Pen timing: the lanes, then one run after another
const LANES = 360;
const STAGGER = 140;
const RUN = 200;
// At most the last runs; the table has every line
const MOST = 12;

// Each run: the places it reached, and how it ended on each (failed above done above only simulated)
export function readRuns(rows) {
  const runs = [];
  const byPlan = new Map();
  for (const row of rows) {
    let run = byPlan.get(row.Plan);
    if (!run) {
      run = { plan: row.Plan, time: row.Time, places: new Map(), refused: false, failed: false, doubt: false };
      byPlan.set(row.Plan, run);
      runs.push(run);
    }
    if (!row.Trusted) run.doubt = true;
    const place = row.Server || "";
    const set = (state) => {
      const rank = { simulated: 1, done: 2, failed: 3 };
      const now = run.places.get(place);
      if (!now || rank[state] > rank[now]) run.places.set(place, state);
    };
    if (row.Event === "Simulated") set("simulated");
    else if (row.Event === "StepCompleted") set("done");
    else if (row.Event === "StepFailed" || row.Event === "ServerFailed") set("failed");
    else if (row.Event === "Refused" && !row.Server) run.refused = true;
    else if (row.Event === "Failed" && !row.Server) run.failed = true;
  }
  // A run refused or failed as a whole: failed wherever it went, or here when it went nowhere else
  for (const run of runs) {
    if (!run.refused && !(run.failed && run.places.size === 0)) continue;
    if (run.places.size === 0) run.places.set("", "failed");
    else if (run.refused) for (const place of run.places.keys()) run.places.set(place, "failed");
  }
  return runs.filter((run) => run.places.size > 0);
}

function placesOf(runs) {
  const places = [];
  for (const run of runs) for (const place of run.places.keys()) if (!places.includes(place)) places.push(place);
  return places;
}

export function showsMore(rows) {
  const runs = readRuns(rows);
  return runs.length >= 2 && placesOf(runs).length >= 2;
}

function dayOf(iso, say) {
  return formatTime(iso, { day: "numeric", month: "short" }, say.language);
}

function hourOf(iso, say) {
  return formatTime(iso, { hour: "2-digit", minute: "2-digit" }, say.language);
}

function Mark({ state, x, y }) {
  if (state === "done") return <circle className="audit-mark done" cx={x} cy={y} r={4} />;
  if (state === "simulated") return <circle className="audit-mark simulated" cx={x} cy={y} r={4} />;
  return <path className="audit-mark failed" d={`M ${x - 4} ${y - 4} L ${x + 4} ${y + 4} M ${x + 4} ${y - 4} L ${x - 4} ${y + 4}`} />;
}

export default function AuditTimeline({ rows }) {
  const say = useSay();
  const runs = readRuns(rows).slice(-MOST);
  const places = placesOf(runs);
  if (runs.length < 2 || places.length < 2) return null;

  const width = LABEL + runs.length * COLUMN;
  const height = TOP + places.length * LANE;
  const laneY = (index) => TOP + index * LANE + LANE / 2;
  const columnX = (index) => LABEL + index * COLUMN + COLUMN / 2;
  const name = (place) => place || say("this computer");
  const shown = new Set(runs.flatMap((run) => [...run.places.values()]));

  return (
    <figure className="plan-graph audit-graph" aria-label={say("Runs of the audit log, by place")}>
      <Caption text={say("Runs by place, the oldest on the left.")} />
      <div className="plan-graph-board" style={{ width, height }}>
        <svg className="plan-graph-lines" width={width} height={height} aria-hidden="true">
          {places.map((place, index) => (
            <path key={place} className="audit-lane draw" pathLength="1" d={`M ${LABEL - 8} ${laneY(index)} H ${width - 8}`} style={{ "--delay": `${index * 60}ms`, "--draw": `${LANES}ms` }} />
          ))}
          {runs.map((run, column) => {
            const reached = places.map((place, index) => (run.places.has(place) ? index : -1)).filter((index) => index >= 0);
            const delay = LANES + column * STAGGER;
            return (
              <g key={run.plan} className={`audit-run ${run.doubt ? "doubt" : ""}`} style={{ "--delay": `${delay}ms`, "--draw": `${RUN}ms` }}>
                {reached.length > 1 && (
                  <path className="audit-join draw" pathLength="1" d={`M ${columnX(column)} ${laneY(reached[0])} V ${laneY(reached.at(-1))}`} />
                )}
                <g className="audit-marks">
                  {reached.map((index) => (
                    <Mark key={index} state={run.places.get(places[index])} x={columnX(column)} y={laneY(index)} />
                  ))}
                </g>
              </g>
            );
          })}
        </svg>
        {places.map((place, index) => (
          <span key={place} className="audit-place" style={{ top: laneY(index) - 9, width: LABEL - 16, "--i": index }}>
            {name(place)}
          </span>
        ))}
        {runs.map((run, column) => {
          const day = dayOf(run.time, say);
          const newDay = column === 0 || dayOf(runs[column - 1].time, say) !== day;
          return (
            <span key={run.plan} className="audit-time" style={{ left: LABEL + column * COLUMN, width: COLUMN, "--delay": `${LANES + column * STAGGER}ms` }}>
              <span className="audit-day">{newDay ? day : ""}</span>
              <span>{hourOf(run.time, say)}</span>
            </span>
          );
        })}
      </div>
      <figcaption className="audit-legend">
        {shown.has("done") && <span>● {say("done")}</span>}
        {shown.has("simulated") && <span>○ {say("simulated only")}</span>}
        {shown.has("failed") && <span>× {say("failed")}</span>}
      </figcaption>
    </figure>
  );
}
