import { useEffect, useState } from "react";
import { lambek } from "./lambek.js";
import { load, save } from "./storage.js";

// What the engine last answered on each thing the settings show (settings, memory, access). The engine does one thing at a
// time, and has much to read when the app starts: a page is drawn at once with what is known, then follows its answer
const last = {};
const turns = {};
const watching = { settings: new Set(), memory: new Set(), access: new Set() };

// The options are kept on this computer too (nothing personal in them); each is on until it was turned off
const OPTIONS = { online: true, told: true, requests: true, offline: false, dates: "system", system: null };
const DISK = "lambek.options";

const known = (method) => last[method] ?? (method === "settings" ? load(DISK, OPTIONS) : null);

function show(method, value) {
  last[method] = value;
  if (method === "settings") save(DISK, value);
  for (const set of watching[method]) set(value);
}

// Asks, and shows the answer unless something was asked since: an older answer never undoes a newer choice. What the
// answer will be, when it is known (guess), is shown right away
async function ask(method, params = {}, guess = undefined) {
  const turn = (turns[method] = (turns[method] ?? 0) + 1);
  if (guess !== undefined) show(method, guess);
  const result = await lambek(method, params);
  if (turn === turns[method] && result) show(method, result);
  return result;
}

// Read once when the engine is ready
export function preloadSettings() {
  return Promise.all(["settings", "memory", "access"].map((method) => ask(method).catch(() => {})));
}

export default function useEngine(method) {
  const [value, setValue] = useState(() => known(method));
  const [problem, setProblem] = useState(null);

  // Null when it could not be done: the page then shows why, and what is true again
  async function send(params, guess) {
    setProblem(null);
    try {
      return await ask(method, params, guess);
    } catch (error) {
      setProblem(String(error));
      if (guess !== undefined) ask(method).catch(() => {});
      return null;
    }
  }

  useEffect(() => {
    watching[method].add(setValue);
    send();
    return () => watching[method].delete(setValue);
  }, [method]);

  return [value, send, problem];
}
