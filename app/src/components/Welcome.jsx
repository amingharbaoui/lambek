import { useEffect, useRef, useState } from "react";
import { chooseLanguage, chosen, LANGUAGES, t } from "../i18n.js";
import { load, save } from "../storage.js";
import { COLORS } from "../useTheme.js";
import ProofLine from "./ProofLine.jsx";
import Select from "./Select.jsx";
import WindowControls from "./WindowControls.jsx";

// Where the welcome is: a page while it is open (kept, for the change of language starts the app again), "done" once it
// was seen
const PLACE = "lambek.welcome";
export const welcomes = () => load(PLACE, 0) !== "done";
export const leaveWelcome = () => save(PLACE, "done");
export const openWelcome = () => save(PLACE, 0);

const THEMES = { light: "Light", dark: "Dark", system: "System" };
const COLOR_NAMES = { blue: "Blue", green: "Green", purple: "Purple", pink: "Pink", orange: "Orange", grey: "Grey" };

// The sentence of the home page: its types are written, cancel two by two, and leave s
const SENTENCE = "n n^r s o^l o";

function Start() {
  return (
    <div className="welcome-start">
      <div className="welcome-proof" aria-hidden="true">
        <ProofLine types={SENTENCE} typing />
      </div>
      <h1 className="wordmark">Lambek</h1>
      <p className="welcome-lede">{t("Say what you want, in your own words.")}</p>
    </div>
  );
}

// Lambek as it looks in a theme, drawn small: a sentence in the color chosen, how it is read, and the box one writes in
function Small({ look }) {
  return (
    <span className={`welcome-small ${look}`}>
      <b>Lambek</b>
      <span className="welcome-said">{t("show my files")}</span>
      <span className="welcome-read">
        s o<sup>l</sup> o <u>⊢ s</u>
      </span>
      <span className="welcome-box" />
    </span>
  );
}

// How the app looks: what is chosen is seen at once, on the page itself
function Look({ theme, onTheme, color, onColor }) {
  return (
    <>
      <h1>{t("Make it yours")}</h1>
      <div className="welcome-themes" role="radiogroup" aria-label={t("Theme")}>
        {Object.entries(THEMES).map(([name, label]) => (
          <label key={name} className="welcome-theme">
            <input type="radio" name="theme" value={name} checked={theme === name} onChange={() => onTheme(name)} />
            <span className={`welcome-window ${name}`} aria-hidden="true">
              {(name === "system" ? ["light", "dark"] : [name]).map((look) => (
                <Small key={look} look={look} />
              ))}
            </span>
            <span>{t(label)}</span>
          </label>
        ))}
      </div>
      <div className="settings-rows">
        <div className="setting-row">
          <span id="welcome-color">{t("Color")}</span>
          <div className="colors" role="radiogroup" aria-labelledby="welcome-color">
            {Object.entries(COLORS).map(([name, shade]) => (
              <input key={name} type="radio" name="color" value={name} checked={color === name} onChange={() => onColor(name)} style={{ "--shade": shade }} aria-label={t(COLOR_NAMES[name])} title={t(COLOR_NAMES[name])} />
            ))}
          </div>
        </div>
        <div className="setting-row">
          <label htmlFor="welcome-language">{t("Language")}</label>
          <Select id="welcome-language" value={chosen} onChange={chooseLanguage} options={[{ value: "system", label: t("System") }, ...Object.entries(LANGUAGES).map(([value, label]) => ({ value, label, lang: value }))]} />
        </div>
      </div>
    </>
  );
}

const PAGES = [Start, Look];

// The first time the app opens: its name, then how it looks. Each page can be passed, and what is chosen stays in the settings.
// What Lambek may do is asked in the chat, when it needs it
export default function Welcome({ theme, onTheme, color, onColor, onClose }) {
  const [page, setPage] = useState(() => Math.min(Number(load(PLACE, 0)) || 0, PAGES.length - 1));
  const box = useRef(null);
  const Page = PAGES[page];
  const last = page === PAGES.length - 1;

  const go = (to) => {
    save(PLACE, to);
    setPage(to);
  };
  const leave = () => {
    leaveWelcome();
    onClose();
  };

  // (the keyboard starts from the page, not from the button of the one before)
  useEffect(() => box.current?.focus(), [page]);

  const onKeyDown = (event) => {
    if (event.key === "Escape") leave();
    if (event.key === "Enter" && event.target === box.current) last ? leave() : go(page + 1);
  };

  return (
    <div className="app welcome">
      <header className="titlebar" data-tauri-drag-region>
        <span className="titlebar-title" data-tauri-drag-region />
        <WindowControls />
      </header>
      <main className="welcome-page" ref={box} tabIndex={-1} onKeyDown={onKeyDown}>
        <div className="welcome-inner" key={page}>
          <Page theme={theme} onTheme={onTheme} color={color} onColor={onColor} />
        </div>
        <footer className="welcome-foot">
          {page > 0 ? (
            <button type="button" className="button ghost" onClick={() => go(page - 1)}>
              {t("Back")}
            </button>
          ) : (
            <button type="button" className="button ghost" onClick={leave}>
              {t("Skip")}
            </button>
          )}
          <button type="button" className="button welcome-next" onClick={() => (last ? leave() : go(page + 1))}>
            {last ? t("Open Lambek") : t("Get started")}
          </button>
        </footer>
      </main>
    </div>
  );
}
