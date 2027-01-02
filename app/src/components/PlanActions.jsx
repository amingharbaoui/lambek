import { useState } from "react";
import { ChevronRight } from "lucide-react";
import CodeBlock from "./CodeBlock.jsx";
import AuditTimeline from "./AuditTimeline.jsx";
import { useSay } from "../talk.js";
import { formatTime } from "../clock.js";

export const SHOWN_ROWS = 89;

// Column names and values as people read them, not as PowerShell names them (said in the language of the chat)
const HEADERS = {
  FullName: "Path",
  Name: "Name",
  Length: "Size",
  LastWriteTime: "Modified",
  CreationTime: "Created",
  Server: "Server",
  // (the rows of the system: disks, services, processes, entries of the system log)
  Description: "Description",
  Status: "State",
  Id: "Id",
  CPU: "Processor (s)",
  Memory: "Memory",
  Size: "Size",
  Used: "Used",
  Free: "Free",
  UsedPercent: "Used (%)",
  Time: "Time",
  Level: "Level",
  Source: "Source",
  Message: "Message",
};
// Sizes in bytes, said as the app says sizes; and the states and levels of the system, in its words
const BYTES = new Set(["Length", "Memory", "Size", "Used", "Free"]);
const WORDS = {
  Status: { Running: "Started", Stopped: "Stopped", Failed: "Failed", Starting: "Starting", Stopping: "Stopping", Unknown: "Unknown" },
  Level: { Error: "Error", Warning: "Warning", Information: "Information" },
};
export const headerOf = (key, say) => (HEADERS[key] ? say(HEADERS[key]) : key);
const ISO_DATE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/;

export function readable(key, value, say) {
  if (value === null || value === undefined) return "";
  if (BYTES.has(key) && typeof value === "number") {
    const units = ["bytes", "KB", "MB", "GB", "TB"];
    let size = value;
    let unit = 0;
    while (size >= 1024 && unit < units.length - 1) {
      size /= 1024;
      unit++;
    }
    // (in the words of the chat: "120 octets", "1,5 Mo")
    if (unit === 0) return say(size === 1 ? "{0} byte" : "{0} bytes", size);
    return say(`{0} ${units[unit]}`, size.toLocaleString(say.language, { maximumFractionDigits: 1 }));
  }
  if (key === "UsedPercent" && typeof value === "number") return `${value.toLocaleString(say.language)} %`;
  // (seconds of processor in the numbers of the language: "9,8"; an id stays as it is, without spaces)
  if (key === "CPU" && typeof value === "number") return value.toLocaleString(say.language, { maximumFractionDigits: 1 });
  if (WORDS[key]?.[value]) return say(WORDS[key][value]);
  if (typeof value === "string" && ISO_DATE.test(value)) {
    return formatTime(value, { dateStyle: "medium", timeStyle: "short" }, say.language);
  }
  return String(value);
}

function ResultTable({ rows, total }) {
  const say = useSay();
  const columns = Object.keys(rows[0]);
  const count = Math.max(total ?? 0, rows.length);
  return (
    <>
      <div className="table-wrap">
        <table>
          <thead>
            <tr>
              {columns.map((key) => (
                <th key={key} className={typeof rows[0][key] === "number" ? "number" : ""}>
                  {headerOf(key, say)}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {rows.slice(0, SHOWN_ROWS).map((row, index) => (
              <tr key={index} className="row-write" style={{ "--i": Math.min(index, 24) }}>
                {columns.map((key) => (
                  <td key={key} className={typeof row[key] === "number" ? "number" : /^\S*(Time|Date)$/.test(key) ? "whole" : ""}>
                    {readable(key, row[key], say)}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {count > SHOWN_ROWS && (
        <p className="table-note">
          {say("Showing {0} of {1} rows.", SHOWN_ROWS, count)}
        </p>
      )}
    </>
  );
}

// What each entry of the audit log says, in the words of the chat: the step it was, and how it went
function eventOf(row, say) {
  const words = {
    Simulated: say("Simulated"),
    Approved: say("Approved"),
    Refused: say("Refused"),
    StepCompleted: say("Step {0} done", row.Step),
    StepFailed: say("Step {0} failed", row.Step),
    ServerFailed: say("Server failed"),
    Completed: say("Finished"),
    Failed: say("Failed"),
  };
  return words[row.Event] ?? row.Event;
}

// The details the engine writes ("2 item(s), checked", "risk high"), said in the language of the chat; any other as it is
function detailOf(text, say) {
  if (!text) return "";
  const items = /^(\d+) item\(s\)(, checked)?$/.exec(text);
  if (items) {
    const one = Number(items[1]) === 1;
    if (items[2]) return say(one ? "{0} item, checked" : "{0} items, checked", items[1]);
    return say(one ? "{0} item" : "{0} items", items[1]);
  }
  const read = /^(\d+) entry\(ies\) read$/.exec(text);
  if (read) return say(Number(read[1]) === 1 ? "{0} line read" : "{0} lines read", read[1]);
  const risk = /^risk (low|medium|high)$/.exec(text);
  if (risk) return say(`${risk[1]} risk`);
  // How each server or the plan ended ("LNX01 Completed, WIN01 Unreachable", "Ready"); what a server said stays as it said it
  const states = { Ready: say("ready"), Completed: say("finished"), Failed: say("failed"), Unreachable: say("unreachable"), Refused: say("refused"), Skipped: say("skipped") };
  const said = /^(Failed|Unreachable|Refused|Skipped) (.+)$/.exec(text);
  if (said) return say("{0}: {1}", states[said[1]], said[2]);
  return text.replace(/\b(Ready|Completed|Failed|Unreachable|Refused|Skipped)\b/g, (word) => states[word]);
}

// The lines of the audit log: when, where, what, and what came of it; a line the chain no longer vouches for is grey
function AuditTable({ rows }) {
  const say = useSay();
  const doubt = rows.some((row) => !row.Trusted);
  return (
    <>
      <AuditTimeline rows={rows} />
      <div className="table-wrap">
        <table>
          <thead>
            <tr>
              <th scope="col">{say("Time")}</th>
              <th scope="col">{say("Server")}</th>
              <th scope="col">{say("Event")}</th>
              <th scope="col">{say("Action")}</th>
              <th scope="col">{say("Detail")}</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((row, index) => (
              <tr key={index} className={`row-write ${row.Trusted ? "" : "doubt"}`} style={{ "--i": Math.min(index, 24) }}>
                <td className="whole">{readable("Time", row.Time, say)}</td>
                <td className="whole">{row.Server || say("this computer")}</td>
                <td>{eventOf(row, say)}</td>
                <td>{row.Action}</td>
                <td>{detailOf(row.Detail, say)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {doubt && <p className="table-note">{say("The log was changed outside Lambek. Do not trust the grey lines.")}</p>}
    </>
  );
}

// What a change would touch, one item a line, opened on demand: closed it takes one line, however many items there are, and
// opened it scrolls on its own. Not offered for what the question names already ("Restart nginx")
function Preview({ simulation }) {
  const say = useSay();
  const [open, setOpen] = useState(false);
  const steps = simulation?.steps ?? [];
  const items = steps.flatMap((step) => step.affected ?? []);
  const count = steps.reduce((sum, step) => sum + (step.count ?? 0), 0);
  const named = simulation?.confirm ?? "";
  if (simulation?.status !== "Ready" || items.every((line) => named.includes(line.replace(/^[\w-]+: /, "")))) return null;
  return (
    <div className="preview">
      <button className={`toggle ${open ? "open" : ""}`} onClick={() => setOpen(!open)} aria-expanded={open}>
        {say("See what would change ({0})", count)}
        <ChevronRight size={14} />
      </button>
      {open && (
        <ul className="preview-items" tabIndex={0}>
          {items.map((line, index) => (
            <li key={index}>{line}</li>
          ))}
          {count > items.length && <li>{say("and {0} more", count - items.length)}</li>}
        </ul>
      )}
    </div>
  );
}

// What a plan produced: code to copy, rows it read, or the items it will change
export default function PlanActions({ message }) {
  const { plan, execution } = message;
  if (!plan || plan.status !== "Ready") return null;

  // Generated code is shown, never run
  if (plan.steps.every((step) => step.output === "code")) {
    return plan.steps.map((step) => <CodeBlock key={step.step} code={step.script} />);
  }

  if (execution) {
    return execution.steps.map((step) => {
      if (step.action === "audit.show") return step.output.length > 0 ? <AuditTable key={step.step} rows={step.output} /> : null;
      return step.output.length > 0 && typeof step.output[0] === "object" ? <ResultTable key={step.step} rows={step.output} total={step.total} /> : null;
    });
  }

  return <Preview simulation={message.simulation} />;
}
