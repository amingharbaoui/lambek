import { useEffect, useState } from "react";
import { chooseLanguage, chosen, LANGUAGES, t } from "../i18n.js";
import { lambek } from "../lambek.js";
import { clock, setClock, systemZone } from "../clock.js";

// Every time zone the system knows, for the one chosen in place of its own
const ZONES = (() => {
  try {
    return Intl.supportedValuesOf("timeZone");
  } catch {
    return [];
  }
})();

const THEMES = { system: "System", light: "Light", dark: "Dark" };

// The settings of the app, one row each: what it is on the left, its choice on the right
export default function Settings({ theme, onTheme }) {
  // The folders of this computer Lambek may work in: given when a request needed them, taken back here
  const [folders, setFolders] = useState(null);
  const [problem, setProblem] = useState(null);
  // How times are written (24 or 12 hours, the time zone): kept on this computer, the whole app follows at once
  const [time, setTime] = useState(clock);
  const change = (choice) => {
    setClock(choice);
    setTime(clock());
  };
  useEffect(() => {
    lambek("access", {}).then(setFolders, (error) => setProblem(String(error)));
  }, []);
  function revoke(path) {
    lambek("access", { path, revoke: true }).then(setFolders, (error) => setProblem(String(error)));
  }

  return (
    <section className="tools">
      <div className="tools-inner">
        <h1>{t("Settings")}</h1>

        <section className="connector-section">
          <div className="setting-row">
            <label htmlFor="setting-theme">{t("Theme")}</label>
            <select
              id="setting-theme"
              value={theme}
              onChange={(event) => onTheme(event.target.value)}
            >
              {Object.entries(THEMES).map(([value, label]) => (
                <option key={value} value={value}>
                  {t(label)}
                </option>
              ))}
            </select>
          </div>

          <div className="setting-row">
            <label htmlFor="setting-language">{t("Language")}</label>
            <select
              id="setting-language"
              value={chosen}
              onChange={(event) => chooseLanguage(event.target.value)}
            >
              <option value="system">{t("System")}</option>
              {Object.entries(LANGUAGES).map(([value, label]) => (
                <option key={value} value={value} lang={value}>
                  {label}
                </option>
              ))}
            </select>
          </div>

          <div className="setting-row">
            <label htmlFor="setting-hours">{t("Time format")}</label>
            <select id="setting-hours" value={time.hours} onChange={(event) => change({ hours: event.target.value })}>
              <option value="auto">{t("Automatic, as in the time zone")}</option>
              <option value="24">{t("24 hours (14:36)")}</option>
              <option value="12">{t("12 hours (2:36 PM)")}</option>
            </select>
          </div>

          <div className="setting-row">
            <label htmlFor="setting-zone">{t("Time zone")}</label>
            <select id="setting-zone" value={time.zone} onChange={(event) => change({ zone: event.target.value })}>
              <option value="auto">{t("Automatic ({0})", systemZone().replace(/_/g, " "))}</option>
              {ZONES.map((zone) => (
                <option key={zone} value={zone}>
                  {zone.replace(/_/g, " ")}
                </option>
              ))}
            </select>
          </div>
        </section>

        <section className="connector-section">
          <div className="section-head">
            <h2>{t("Folders Lambek may work in")}</h2>
            <p className="lede">
              {folders?.length === 0
                ? t("None yet. Lambek asks when a request needs a folder.")
                : t("Lambek reads and changes nothing on this computer outside these folders.")}
            </p>
          </div>
          {problem && <p className="error">{problem}</p>}
          {folders?.map((folder) => (
            <div className="setting-row" key={folder.path}>
              <span className="path">{folder.path}</span>
              <button type="button" className="button ghost" onClick={() => revoke(folder.path)}>
                {t("Remove")}
              </button>
            </div>
          ))}
        </section>
      </div>
    </section>
  );
}
