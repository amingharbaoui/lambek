import { useState } from "react";
import { Brain, Palette, ShieldCheck, SlidersHorizontal } from "lucide-react";
import { chooseLanguage, chosen, language, LANGUAGES, t } from "../i18n.js";
import Memory from "./Memory.jsx";
import Pages from "./Pages.jsx";
import Permissions from "./Permissions.jsx";
import Select from "./Select.jsx";
import useEngine from "../useEngine.js";
import { COLORS } from "../useTheme.js";
import { clock, CLOCK_CHANGED, DAYS, setClock } from "../clock.js";

// Every time zone the system knows, for the one chosen in place of its own
const ZONES = (() => {
  try {
    return Intl.supportedValuesOf("timeZone");
  } catch {
    return [];
  }
})();

// The day the date formats are shown with: nobody takes its 31 for a month
const LAST_DAY = { year: "2027", month: "12", day: "31" };
const inWords = () => new Date(2027, 11, 31).toLocaleString(language, { dateStyle: "medium" });

const THEMES = { system: "System", light: "Light", dark: "Dark" };
const COLOR_NAMES = { blue: "Blue", green: "Green", purple: "Purple", pink: "Pink", orange: "Orange", grey: "Grey" };

const PAGES = {
  general: { label: "General", icon: SlidersHorizontal },
  appearance: { label: "Appearance", icon: Palette },
  memory: { label: "Memory", icon: Brain, own: true },
  permissions: { label: "Permissions", icon: ShieldCheck, own: true },
};

// The settings of the app: one row each, what it is on the left, its choice on the right
export default function Settings({ theme, onTheme, color, onColor, textSize, textSizes, onTextSize, onClose }) {
  const [options, choose, problem] = useEngine("settings");
  // How times are written (24 or 12 hours, the time zone): kept on this computer, the whole app follows at once
  const [time, setTime] = useState(clock);
  const change = (choice) => {
    setClock(choice);
    setTime(clock());
  };

  const appearance = [
    { id: "setting-theme", label: t("Theme"), value: theme, onChange: onTheme, options: Object.entries(THEMES).map(([value, label]) => ({ value, label: t(label) })) },
    { id: "setting-color", label: t("Color"), colors: true },
    { id: "setting-text", label: t("Text size"), value: textSize, onChange: onTextSize, options: textSizes.map((size) => ({ value: size, label: `${size} px` })) },
  ];
  const general = [
    {
      id: "setting-language",
      label: t("Language"),
      value: chosen,
      onChange: chooseLanguage,
      options: [{ value: "system", label: t("System") }, ...Object.entries(LANGUAGES).map(([value, label]) => ({ value, label, lang: value }))],
    },
    {
      id: "setting-dates",
      label: t("Date format"),
      value: options.dates ?? "system",
      onChange: (dates) => {
        choose({ dates }, { ...options, dates });
        window.dispatchEvent(new Event(CLOCK_CHANGED));
      },
      options: [
        { value: "system", label: t("System") },
        { value: "words", label: inWords() },
        ...Object.entries(DAYS).map(([value, write]) => ({ value, label: write(LAST_DAY) })),
      ],
    },
    {
      id: "setting-hours",
      label: t("Time format"),
      value: time.hours,
      onChange: (hours) => change({ hours }),
      options: [
        { value: "auto", label: t("System") },
        { value: "24", label: t("24 hours (14:36)") },
        { value: "12", label: t("12 hours (2:36 PM)") },
      ],
    },
    {
      id: "setting-zone",
      label: t("Time zone"),
      value: time.zone,
      onChange: (zone) => change({ zone }),
      options: [{ value: "auto", label: t("System") }, ...ZONES.map((zone) => ({ value: zone, label: zone.replace(/_/g, " ") }))],
    },
  ];
  const rowsOf = { general, appearance };

  return (
    <Pages title={t("Settings")} pages={PAGES} onClose={onClose}>
      {(page) => (
        <>
          {page === "general" && problem && <p className="error">{problem}</p>}
          {rowsOf[page] && (
            <div className="settings-rows">
              {rowsOf[page].map((row) => (
                <div className="setting-row" key={row.id}>
                  {row.colors ? (
                    <>
                      <span id={row.id}>{row.label}</span>
                      <div className="colors" role="radiogroup" aria-labelledby={row.id}>
                        {Object.entries(COLORS).map(([name, shade]) => (
                          <input key={name} type="radio" name="color" value={name} checked={color === name} onChange={() => onColor(name)} style={{ "--shade": shade }} aria-label={t(COLOR_NAMES[name])} title={t(COLOR_NAMES[name])} />
                        ))}
                      </div>
                    </>
                  ) : (
                    <>
                      <label htmlFor={row.id}>{row.label}</label>
                      <Select id={row.id} value={row.value} options={row.options} onChange={row.onChange} />
                    </>
                  )}
                </div>
              ))}
            </div>
          )}

          {page === "memory" && <Memory />}

          {page === "permissions" && <Permissions />}
        </>
      )}
    </Pages>
  );
}
