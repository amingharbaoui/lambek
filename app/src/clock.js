// How the app writes a time: in 24 or 12 hours, in the time zone of the system or another one, both chosen in the
// settings. "Automatic" follows the time zone the computer is set to (not the language of the app: an English app in
// Brussels writes 14:36, not 2:36 PM)
import { load, save } from "./storage.js";
import { language } from "./i18n.js";

const KEY = "lambek.clock";
export const CLOCK_CHANGED = "lambek:clock";

// (the places that write the time in 12 hours, by the start of their time zone)
const TWELVE = ["America/", "US/", "Canada/", "Australia/", "Pacific/Auckland", "Pacific/Honolulu", "Asia/Manila", "Asia/Kolkata", "Asia/Calcutta", "Asia/Karachi", "Asia/Dhaka", "Asia/Riyadh", "Africa/Cairo", "Egypt"];

export function systemZone() {
  try {
    return Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
  } catch {
    return "UTC";
  }
}

export function clock() {
  const saved = load(KEY, {});
  return { hours: saved.hours ?? "auto", zone: saved.zone ?? "auto" };
}

export function setClock(change) {
  save(KEY, { ...clock(), ...change });
  window.dispatchEvent(new Event(CLOCK_CHANGED));
}

// The options of Intl for a time, with the choices of the settings
export function timeOptions(options = {}) {
  const { hours, zone } = clock();
  const shown = zone === "auto" ? systemZone() : zone;
  const twelve = hours === "12" || (hours === "auto" && TWELVE.some((start) => shown.startsWith(start)));
  const result = { ...options };
  // (only where an hour is written: a date alone has no hour cycle)
  if (options.timeStyle || options.hour) result.hourCycle = twelve ? "h12" : "h23";
  if (zone !== "auto") result.timeZone = zone;
  return result;
}

// A day written after a pattern of the system ("dd/MM/yyyy", "d.MM.yy"); with no year, without its place in it
function asPattern(pattern, { year, month, day }) {
  const asked = year ? pattern : pattern.replace(/[^dM]*y+[^dM]*/, (gone, at) => (at === 0 || at + gone.length === pattern.length ? "" : " "));
  return asked.replace(/y+|M+|d+/g, (part) => {
    const value = { y: year, M: month, d: day }[part[0]];
    if (part[0] === "y") return part.length > 2 ? value : value.slice(-2);
    return part.length > 1 ? value : String(Number(value));
  });
}

// How a day is written: as the system does, in the words of the language, or in figures (day, month or year first). The
// engine keeps the choice, for the days it writes in its answers; its last answer is on this computer (useEngine.js)
export function daysAs({ dates = "system", system }) {
  // (a pattern with the name of the month in it is left to the words)
  if (dates === "system") return system && !/MMM|ddd|'/.test(system) ? (day) => asPattern(system, day) : null;
  return DAYS[dates] ?? null;
}

export const DAYS = {
  dmy: ({ year, month, day }) => [day, month, year].filter(Boolean).join("/"),
  mdy: ({ year, month, day }) => [month, day, year].filter(Boolean).join("/"),
  iso: ({ year, month, day }) => [year, month, day].filter(Boolean).join("-"),
};

function inFigures(time, { dateStyle, year }, write) {
  const parts = new Intl.DateTimeFormat("en-US", timeOptions({ year: "numeric", month: "2-digit", day: "2-digit" })).formatToParts(new Date(time));
  const { year: shown, ...rest } = Object.fromEntries(parts.map((part) => [part.type, part.value]));
  return write({ ...rest, year: dateStyle || year ? shown : null });
}

// A date and time, a date, or a time, as the settings want them
export function formatTime(time, options, said = language) {
  const write = daysAs(load("lambek.options", {}));
  if (!write || !(options.dateStyle || options.day)) return new Date(time).toLocaleString(said, timeOptions(options));
  const { dateStyle, year, month, day, ...rest } = options;
  const hour = Object.keys(rest).length > 0 ? new Date(time).toLocaleString(said, timeOptions(rest)) : null;
  return [inFigures(time, { dateStyle, year, month, day }, write), hour].filter(Boolean).join(" ");
}
