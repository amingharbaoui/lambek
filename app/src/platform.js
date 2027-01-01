import { t } from "./i18n.js";

// The desktop system, for its fonts, shortcuts, and window buttons
function detect() {
  const agent = navigator.userAgent;
  if (/Mac/.test(agent)) return "mac";
  if (/Windows/.test(agent)) return "windows";
  return "linux";
}

export const platform = detect();

// "Ctrl+Shift+N" as each system writes it: ⇧⌘N on macOS, modifiers in the order ⌃⌥⇧⌘; elsewhere the names written on the
// keys in the language of the app ("Ctrl+Maj+N"), an arrow for an arrow
const ARROWS = { Left: "←", Right: "→", Up: "↑", Down: "↓" };
const KEY_NAMES = { Shift: () => t("Shift"), Enter: () => t("Enter"), Esc: () => t("Esc") };
const MAC_KEYS = { Control: "⌃", Alt: "⌥", Shift: "⇧", Ctrl: "⌘", Enter: "↩", Esc: "⎋", Tab: "⇥" };
const MAC_ORDER = ["⌃", "⌥", "⇧", "⌘"];

export function keys(text) {
  if (!text) return text;
  if (platform !== "mac") return text.replace(/[A-Za-z]{2,}/g, (key) => ARROWS[key] ?? KEY_NAMES[key]?.() ?? key);
  return text
    .split(" / ")
    .map((combo) => {
      const parts = combo.split("+").map((part) => MAC_KEYS[part] ?? ARROWS[part] ?? part);
      const modifiers = parts.filter((part) => MAC_ORDER.includes(part)).sort((a, b) => MAC_ORDER.indexOf(a) - MAC_ORDER.indexOf(b));
      return [...modifiers, ...parts.filter((part) => !MAC_ORDER.includes(part))].join("");
    })
    .join(" / ");
}
