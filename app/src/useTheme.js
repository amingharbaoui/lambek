import { useLayoutEffect, useEffect, useState } from "react";
import { flushSync } from "react-dom";
import { load, save } from "./storage.js";
import { isDesktop } from "./lambek.js";

const query = "(prefers-color-scheme: dark)";
const ORDER = ["system", "light", "dark"];

// The colors of the chat (colors.css), each with the shade of its bubble
export const COLORS = { blue: "#3f62be", green: "#2b7a4b", purple: "#7350b8", pink: "#b23a72", orange: "#b0501c", grey: "#5a5d63" };

// The page fades from one look to the other, where the window can
function fade(change) {
  if (document.startViewTransition) document.startViewTransition(() => flushSync(change));
  else change();
}

// "system", "light", or "dark"; incognito follows it with its own frame
export default function useTheme(incognito) {
  const [preference, setPreference] = useState(() => load("lambek.theme", "system"));
  const [color, setColor] = useState(() => load("lambek.color", "blue"));
  const [systemDark, setSystemDark] = useState(() => window.matchMedia(query).matches);

  useEffect(() => {
    const media = window.matchMedia(query);
    const listener = (event) => setSystemDark(event.matches);
    media.addEventListener("change", listener);
    return () => media.removeEventListener("change", listener);
  }, []);

  const theme = preference === "system" ? (systemDark ? "dark" : "light") : preference;

  useLayoutEffect(() => {
    const root = document.documentElement;
    root.dataset.theme = theme;
    root.dataset.color = color;
    if (incognito) root.dataset.mode = "incognito";
    else delete root.dataset.mode;
  }, [theme, color, incognito]);

  // The glass of the window follows the chosen theme, so a light page is not laid on a dark blur. With "system" the
  // window is given back to the system: pinning it would also pin what the page reads as the system theme
  useEffect(() => {
    if (!isDesktop) return;
    import("@tauri-apps/api/window")
      .then(({ getCurrentWindow }) => getCurrentWindow().setTheme(preference === "system" ? null : preference))
      .catch(() => {});
  }, [preference]);

  function choose(value) {
    save("lambek.theme", value);
    fade(() => setPreference(value));
  }

  function chooseColor(value) {
    save("lambek.color", value);
    fade(() => setColor(value));
  }

  function next() {
    choose(ORDER[(ORDER.indexOf(preference) + 1) % ORDER.length]);
  }

  return { preference, theme, choose, next, color, chooseColor };
}
