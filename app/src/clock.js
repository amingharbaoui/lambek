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

// A date and time, a date, or a time, as the settings want them
export function formatTime(time, options) {
  return new Date(time).toLocaleString(language, timeOptions(options));
}
