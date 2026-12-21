import CodeBlock from "./CodeBlock.jsx";
import AuditTimeline from "./AuditTimeline.jsx";
import Caption, { placeOf, timeOf } from "./Caption.jsx";
import { language, t } from "../i18n.js";
import { formatTime } from "../clock.js";

export const SHOWN_ROWS = 89;

// Column names and values as people read them, not as PowerShell names them
export const HEADERS = {
  FullName: t("Path"),
  Name: t("Name"),
  Length: t("Size"),
  LastWriteTime: t("Modified"),
  CreationTime: t("Created"),
  Server: t("Server"),
  // (the rows of the system: disks, services, processes, entries of the system log)
  Description: t("Description"),
  Status: t("State"),
  Id: t("Id"),
  CPU: t("Processor (s)"),
  Memory: t("Memory"),
  Size: t("Size"),
  Used: t("Used"),
  Free: t("Free"),
  UsedPercent: t("Used (%)"),
  Time: t("Time"),
  Level: t("Level"),
  Source: t("Source"),
  Message: t("Message"),
};
// Sizes in bytes, said as the app says sizes; and the states and levels of the system, in its words
const BYTES = new Set(["Length", "Memory", "Size", "Used", "Free"]);
const WORDS = {
  Status: { Running: t("Started"), Stopped: t("Stopped"), Failed: t("Failed"), Starting: t("Starting"), Stopping: t("Stopping"), Unknown: t("Unknown") },
  Level: { Error: t("Error"), Warning: t("Warning"), Information: t("Information") },
};
const ISO_DATE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/;

export function readable(key, value) {
  if (value === null || value === undefined) return "";
  if (BYTES.has(key) && typeof value === "number") {
    const units = ["bytes", "KB", "MB", "GB", "TB"];
    let size = value;
    let unit = 0;
    while (size >= 1024 && unit < units.length - 1) {
      size /= 1024;
      unit++;
    }
    // (in the words of the app: "120 octets", "1,5 Mo")
    if (unit === 0) return t(size === 1 ? "{0} byte" : "{0} bytes", size);
    return t(`{0} ${units[unit]}`, size.toLocaleString(language, { maximumFractionDigits: 1 }));
  }
  if (key === "UsedPercent" && typeof value === "number") return `${value.toLocaleString(language)} %`;
  // (seconds of processor in the numbers of the language: "9,8"; an id stays as it is, without spaces)
  if (key === "CPU" && typeof value === "number") return value.toLocaleString(language, { maximumFractionDigits: 1 });
  if (WORDS[key]?.[value]) return WORDS[key][value];
  if (typeof value === "string" && ISO_DATE.test(value)) {
    return formatTime(value, { dateStyle: "medium", timeStyle: "short" });
  }
  return String(value);
}

function ResultTable({ rows, total, message, step }) {
  const columns = Object.keys(rows[0]);
  const count = Math.max(total ?? 0, rows.length);
  // Where the rows come from: the servers they name (each with its folder), or this machine and the folder read
  const targets = message.plan?.targets ?? [];
  const servers = [...new Set(rows.map((row) => row.Server).filter(Boolean))];
  const folder = message.plan?.steps.find((item) => item.step === step)?.parameters?.Path ?? null;
  const where = servers.length > 0 ? placeOf(servers, targets) : placeOf([], [], folder);
  const files = "FullName" in rows[0];
  const one = count === 1;
  const caption = files
    ? t(one ? "{0} file found on {1}, at {2}." : "{0} files found on {1}, at {2}.", count, where, timeOf(message.at))
    : t(one ? "{0} line read on {1}, at {2}." : "{0} lines read on {1}, at {2}.", count, where, timeOf(message.at));
  return (
    <>
      <Caption text={caption} />
      <div className="table-wrap">
        <table>
          <thead>
            <tr>
              {columns.map((key) => (
                <th key={key} className={typeof rows[0][key] === "number" ? "number" : ""}>
                  {HEADERS[key] ?? key}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {rows.slice(0, SHOWN_ROWS).map((row, index) => (
              <tr key={index} className="row-write" style={{ "--i": Math.min(index, 24) }}>
                {columns.map((key) => (
                  <td key={key} className={typeof row[key] === "number" ? "number" : ""}>
                    {readable(key, row[key])}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {count > SHOWN_ROWS && (
        <p className="table-note">
          {t("Showing")} {SHOWN_ROWS} {t("of")} {count} {t("rows.")}
        </p>
      )}
    </>
  );
}

// What each entry of the audit log says, in the words of the app: the step it was, and how it went
function eventOf(row) {
  const words = {
    Simulated: t("Simulated"),
    Approved: t("Approved"),
    Refused: t("Refused"),
    StepCompleted: t("Step {0} done", row.Step),
    StepFailed: t("Step {0} failed", row.Step),
    ServerFailed: t("Server failed"),
    Completed: t("Finished"),
    Failed: t("Failed"),
  };
  return words[row.Event] ?? row.Event;
}

// The details the engine writes ("2 item(s), checked", "risk high"), said in the language of the app; any other as it is
function detailOf(text) {
  if (!text) return "";
  const items = /^(\d+) item\(s\)(, checked)?$/.exec(text);
  if (items) {
    const one = Number(items[1]) === 1;
    if (items[2]) return t(one ? "{0} item, checked" : "{0} items, checked", items[1]);
    return t(one ? "{0} item" : "{0} items", items[1]);
  }
  const read = /^(\d+) entry\(ies\) read$/.exec(text);
  if (read) return t(Number(read[1]) === 1 ? "{0} line read" : "{0} lines read", read[1]);
  const risk = /^risk (low|medium|high)$/.exec(text);
  if (risk) return t(`${risk[1]} risk`);
  // How each server or the plan ended ("LNX01 Completed, WIN01 Unreachable", "Ready"); what a server said stays as it said it
  const states = { Ready: t("ready"), Completed: t("finished"), Failed: t("failed"), Unreachable: t("unreachable"), Refused: t("refused"), Skipped: t("skipped") };
  const said = /^(Failed|Unreachable|Refused|Skipped) (.+)$/.exec(text);
  if (said) return t("{0}: {1}", states[said[1]], said[2]);
  return text.replace(/\b(Ready|Completed|Failed|Unreachable|Refused|Skipped)\b/g, (word) => states[word]);
}

// The lines of the audit log: when, where, what, and what came of it; a line the chain no longer vouches for is grey
function AuditTable({ rows }) {
  const doubt = rows.some((row) => !row.Trusted);
  const one = rows.length === 1;
  return (
    <>
      <AuditTimeline rows={rows} />
      <Caption text={t(one ? "Lambek's audit log, on this machine: {0} entry." : "Lambek's audit log, on this machine: {0} entries.", rows.length)} />
      <div className="table-wrap">
        <table>
          <thead>
            <tr>
              <th scope="col">{t("Time")}</th>
              <th scope="col">{t("Server")}</th>
              <th scope="col">{t("Event")}</th>
              <th scope="col">{t("Action")}</th>
              <th scope="col">{t("Detail")}</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((row, index) => (
              <tr key={index} className={`row-write ${row.Trusted ? "" : "doubt"}`} style={{ "--i": Math.min(index, 24) }}>
                <td>{readable("Time", row.Time)}</td>
                <td>{row.Server || t("this machine")}</td>
                <td>{eventOf(row)}</td>
                <td>{row.Action}</td>
                <td>{detailOf(row.Detail)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {doubt && <p className="table-note">{t("The log was changed outside Lambek: the grey lines can no longer be trusted.")}</p>}
    </>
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
      return step.output.length > 0 && typeof step.output[0] === "object" ? <ResultTable key={step.step} rows={step.output} total={step.total} message={message} step={step.step} /> : null;
    });
  }

  // The files a change would touch are listed with the stages, under the arrow
  return null;
}
