import { useSay } from "../talk.js";
import { SHOWN_ROWS } from "./PlanActions.jsx";

// Where a server is, in words: waiting its turn, working, then what it answered
const STATES = {
  Waiting: "Waiting",
  Working: "Working…",
  Ready: "Ready",
  Completed: "Done",
  Skipped: "Not done",
  Refused: "Refused",
  Failed: "Failed",
  Dropped: "Left out",
};

// Where a server is fine: it may go into the one line of the others when there are many. (A server the user left out
// is not one to look at either: its row stays in the color of the margin)
const FINE = new Set(["Ready", "Completed"]);
const MANY = 12;

// The reason a server gave, without its own name in front ("LNX01: the server did not answer" → "The server did not
// answer"; a program named first keeps its name as it is, "ssh: connect to host…")
function reasonOf(server) {
  const reason = server.reason ?? "";
  const said = reason.startsWith(`${server.name}: `) ? reason.slice(server.name.length + 2) : reason;
  return said.replace(/^\p{Ll}(?=\S* )(?!\S*:)/u, (letter) => letter.toUpperCase());
}

function detailOf(server, say) {
  if (FINE.has(server.state) && server.count >= 0) {
    return say(say.one(server.count) ? "{0} item" : "{0} items", server.count);
  }
  // (skipped: after the one failure allowed, or once too many servers had failed, said with the numbers)
  if (server.state === "Skipped") {
    if (server.limit > 0) return say("{0} of {1} servers failed", server.failed, server.of);
    return server.reason ? say("Another server failed first") : "";
  }
  return reasonOf(server);
}

// True when the result under the answer already says it all: every server is done, and each one is named in a row
// that is shown. The rows of the servers would then only say it again
function saidByResult(message, servers, targets) {
  if (message.busy || servers.length < targets.length) return false;
  if (!servers.every((server) => server.state === "Completed")) return false;
  const named = new Set(
    (message.execution?.steps ?? [])
      .filter((step) => step.action !== "audit.show" && Array.isArray(step.output))
      .flatMap((step) => step.output.slice(0, SHOWN_ROWS).map((row) => row?.Server)),
  );
  return targets.every((name) => named.has(name));
}

// A row for each server of a plan for two servers or more, as a recap of where each one is: written as the answers
// come (waiting, working, then done or not answering), each state rewritten in place when it changes. With many
// servers, those that went well are gathered in one line that counts them, and the rows left are those to look at
export default function ServerRows({ message }) {
  const say = useSay();
  const targets = (message.plan?.targets ?? []).map((target) => target.name);
  if (targets.length < 2) return null;

  const live = message.busy?.servers ?? {};
  const done = message.execution?.servers ?? message.simulation?.servers ?? [];
  const byName = Object.fromEntries(done.map((server) => [server.name, server]));
  const servers = targets
    .map((name) => {
      if (live[name]) return { name, state: live[name].state, count: live[name].count ?? -1, reason: "" };
      const last = byName[name];
      return last
        ? { name, state: last.status, count: last.count, reason: last.reason, failed: last.failed, of: last.of, limit: last.limit }
        : null;
    })
    .filter(Boolean);
  if (servers.length === 0) return null;

  // (servers that do not answer are off: no row for them, one line that names them, so the answer is never taken for
  // that of all the servers)
  const off = servers.filter((server) => server.state === "Unreachable").map((server) => server.name);
  const others = servers.filter((server) => server.state !== "Unreachable");
  const offLine = off.length > 0 && (
    <p className="note">
      {off.length === 1 ? say("{0} does not answer.", off[0]) : say("These servers do not answer: {0}.", off.join(", "))}
    </p>
  );
  if (others.length === 0 || saidByResult(message, others, others.map((server) => server.name))) return offLine || null;

  // (many servers: those that went well in one line, and those still waiting their turn in another)
  const many = others.length > MANY;
  const gathered = many ? others.filter((server) => FINE.has(server.state)) : [];
  const waiting = many ? others.filter((server) => server.state === "Waiting") : [];
  // (servers not done because others failed all say the same: one line for them, from two on)
  const notDone = others.filter((server) => server.state === "Skipped");
  const skipped = notDone.length >= 2 ? notDone : [];
  const shown = others.filter((server) => !gathered.includes(server) && !waiting.includes(server) && !skipped.includes(server));
  const allDone = gathered.every((server) => server.state === "Completed");

  return (
    <>
    <div className="table-wrap server-rows">
      <table>
        <thead>
          <tr>
            <th>{say("Server")}</th>
            <th>{say("State")}</th>
            <th>{say("Detail")}</th>
          </tr>
        </thead>
        <tbody>
          {shown.map((server, index) => (
            <tr key={server.name} className={`row-write ${FINE.has(server.state) || server.state === "Dropped" ? "" : "server-open"}`} style={{ "--i": Math.min(index, 24) }}>
              <td>{server.name}</td>
              <td key={server.state} className="cell-write">
                {STATES[server.state] ? say(STATES[server.state]) : server.state}
              </td>
              <td key={`${server.state}${server.count}`} className="cell-write">
                {detailOf(server, say)}
              </td>
            </tr>
          ))}
          {waiting.length > 0 && (
            <tr key="waiting" className="row-write server-rest" style={{ "--i": Math.min(shown.length, 24) }}>
              <td colSpan={3} key={waiting.length} className="cell-write">
                {say("and {0} more: waiting", waiting.length)}
              </td>
            </tr>
          )}
          {skipped.length > 0 && (
            <tr key="skipped" className="row-write server-rest server-open" style={{ "--i": Math.min(shown.length + 1, 24) }}>
              <td colSpan={3} key={skipped.length} className="cell-write">
                {say("and {0} more: not done, {1}", skipped.length, detailOf(skipped[0], say).toLowerCase())}
              </td>
            </tr>
          )}
          {gathered.length > 0 && (
            <tr key="gathered" className="row-write server-rest" style={{ "--i": Math.min(shown.length + 1, 24) }}>
              <td colSpan={3} key={`${gathered.length}${allDone}`} className="cell-write">
                {say(allDone ? "and {0} more: done" : "and {0} more: ready", gathered.length)}
              </td>
            </tr>
          )}
        </tbody>
      </table>
    </div>
    {offLine}
    </>
  );
}
