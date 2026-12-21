import { language, t } from "../i18n.js";
import { formatTime } from "../clock.js";

// The line over a drawing or a table that says what it is and where it comes from, as a comment of the page
// ("// 3 files found on LNX01 in /srv/lambek-lab, at 16:22"): short, made from the same data as the drawing, never a
// sentence about itself. Written once it is there, and written again in place when it changes
export default function Caption({ text }) {
  if (!text) return null;
  return (
    <p className="graph-caption">
      <span key={text} className="caption-write">
        {text}
      </span>
    </p>
  );
}

// "16:22", the time of an answer
export function timeOf(at) {
  return formatTime(at ?? Date.now(), { hour: "2-digit", minute: "2-digit" });
}

// Where something comes from: "LNX01 in /srv/lambek-lab and WIN01 in C:\LambekLab", "LNX01 and WIN01", or this
// machine, with its folder when there is one
export function placeOf(names, targets = [], folder = null) {
  const and = t("and");
  const join = (items) => (items.length > 1 ? `${items.slice(0, -1).join(", ")} ${and} ${items[items.length - 1]}` : items[0] ?? "");
  if (names.length === 0) return folder ? t("{0} in {1}", t("this machine"), folder) : t("this machine");
  // (many servers: their number, the names would make the line too long to read)
  if (names.length > 4) return t("{0} servers", names.length);
  return join(
    names.map((name) => {
      const where = targets.find((target) => target.name === name)?.folder;
      return where ? t("{0} in {1}", name, where) : name;
    }),
  );
}
