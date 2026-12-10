import { chooseLanguage, chosen, LANGUAGES, t } from "../i18n.js";

const THEMES = { system: "System", light: "Light", dark: "Dark" };

// The settings of the app, one row each: what it is on the left, its choice on the right
export default function Settings({ theme, onTheme }) {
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
        </section>
      </div>
    </section>
  );
}
