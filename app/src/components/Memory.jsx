import { useEffect, useRef, useState } from "react";
import { X } from "lucide-react";
import { lambek } from "../lambek.js";
import { t } from "../i18n.js";
import { formatTime } from "../clock.js";
import useEngine from "../useEngine.js";
import Row from "./Row.jsx";
import SubPage from "./SubPage.jsx";
import Switch from "./Switch.jsx";
import { notify } from "./Toast.jsx";

const sentence = (text) => `${text.charAt(0).toUpperCase()}${text.slice(1)}${/[.!?…]$/.test(text) ? "" : "."}`;

// Things under one title, each on a line, and a cross to take it back
function List({ title, items }) {
  if (items.length === 0) return null;
  return (
    <>
      <h4 className="settings-title">{title}</h4>
      <ul className="settings-rows memory-list">
        {items.map((item) => (
          <li key={item.id} className="setting-row">
            <span className="memory-text">{item.text}</span>
            <small>{item.detail}</small>
            <button className="icon-button" onClick={item.onRemove} aria-label={t("Remove {0}", item.text)} title={t("Remove")}>
              <X size={16} />
            </button>
          </li>
        ))}
      </ul>
    </>
  );
}

const isEmpty = (data) => data.facts.length + data.words.length + data.requests === 0;

// All that Lambek keeps, opened from the page: what was told, the words taught and the requests run
function Kept({ data, ask, problem, onBack }) {
  return (
    <SubPage title={t("Lambek's memory")} onBack={onBack}>
      {problem && <p className="error">{problem}</p>}
      {data && isEmpty(data) && <p className="settings-none">{t("Nothing yet.")}</p>}
      {data && (
        <>
          <List
            title={t("What you said")}
            items={data.facts.map((fact) => ({ id: fact.id, text: sentence(fact.text), detail: formatTime(`${fact.told}T12:00:00`, { dateStyle: "medium" }), onRemove: () => ask({ forget: fact.id }, { ...data, facts: data.facts.filter((other) => other !== fact) }) }))}
          />
          <List
            title={t("Words you taught")}
            items={data.words.map((taught) => ({ id: `${taught.language} ${taught.word}`, text: taught.word, detail: taught.means && t("Means {0}", taught.means), onRemove: () => ask({ word: taught.word, language: taught.language }, { ...data, words: data.words.filter((other) => other !== taught) }) }))}
          />
          {data.requests > 0 && (
            <div className="settings-rows memory-all">
              <Row title={t("Past requests")} about={t(data.requests === 1 ? "{0} request" : "{0} requests", data.requests)}>
                <button className="button" onClick={() => ask({ forgetRequests: true }, { ...data, requests: 0 })}>
                  {t("Clear")}
                </button>
              </Row>
            </div>
          )}
        </>
      )}
    </SubPage>
  );
}

// What Lambek remembers of the user: a field to tell it something, what it may keep by itself, and all that it keeps, which
// opens in the place of the page
export default function Memory() {
  const [data, ask, failed] = useEngine("memory");
  const [options, choose, refused] = useEngine("settings");
  const [open, setOpen] = useState(false);
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState(null);
  const [said, setSaid] = useState(null);
  // Forgetting everything cannot be undone: it is asked first
  const [sure, setSure] = useState(false);

  // What is written is kept by itself, one sentence a line: on Enter, when the field is left, and when the page closes.
  // A line that was not understood stays in the field, and is not tried again until it changes
  const written = useRef("");
  const tried = useRef("");

  function write(text) {
    written.current = text;
    setNote(text);
  }

  async function keep() {
    const text = written.current.trim();
    if (!text || busy || text === tried.current) return;
    setBusy(true);
    setProblem(null);
    setSaid(null);
    // (once, even when leaving the field also closes the page)
    written.current = "";
    const left = [];
    let result = null;
    for (const line of text.split("\n").map((item) => item.trim()).filter(Boolean)) {
      result = await ask({ add: line });
      if (!result?.kept) left.push(line);
    }
    tried.current = left.join("\n");
    write(tried.current);
    setBusy(false);
    if (left.length === 0) setSaid(t("Lambek will remember it."));
    else if (result) setProblem(t("Not understood. Write one simple sentence, like the example."));
  }

  useEffect(
    () => () => {
      const text = written.current.trim();
      if (!text || text === tried.current) return;
      const lines = text.split("\n").filter((line) => line.trim());
      Promise.all(lines.map((line) => lambek("memory", { add: line.trim() }))).then(
        (results) => notify(t(results.every((result) => result.kept) ? "Lambek will remember it." : "Not understood: {0}", text)),
        (error) => notify(String(error)),
      );
    },
    [],
  );

  if (open) return <Kept data={data} ask={ask} problem={failed} onBack={() => setOpen(false)} />;

  return (
    <>
      <h3>{t("Memory")}</h3>
      <p className="settings-about">{t("Tell Lambek something it should know in every chat.")}</p>
      <textarea
        className="note-box"
        rows={3}
        value={note}
        readOnly={busy}
        onChange={(event) => write(event.target.value)}
        onKeyDown={(event) => {
          if (event.key !== "Enter" || event.shiftKey || event.nativeEvent.isComposing) return;
          event.preventDefault();
          keep();
        }}
        // (going to another window leaves the sentence as it is: one comes back to finish it)
        onBlur={(event) => document.activeElement !== event.target && keep()}
        placeholder={t("Example: my server is called WIN01")}
        aria-label={t("Something Lambek should know")}
      />
      <p className={(problem ?? failed) ? "note-said error" : "note-said"} role="status">
        {problem ?? failed ?? (busy ? t("Reading your sentence…") : said)}
      </p>

      {refused && <p className="error">{refused}</p>}
      <div className="settings-rows">
        <Row title={t("Remember what you say")} about={t("What you tell Lambek in a chat is known in the others.")}>
          <Switch label={t("Remember what you say")} on={options.told} onChange={(on) => choose({ told: on }, { ...options, told: on })} />
        </Row>
        <Row title={t("Remember your requests")} about={t("You can ask to do them again.")}>
          <Switch label={t("Remember your requests")} on={options.requests} onChange={(on) => choose({ requests: on }, { ...options, requests: on })} />
        </Row>
        <Row title={t("Lambek's memory")} about={t("See or remove what Lambek remembers.")}>
          <button
            className="button"
            onClick={() => {
              setSaid(null);
              setOpen(true);
            }}
          >
            {t("Manage")}
          </button>
        </Row>
        <Row title={t("Reset memory")} about={sure ? t("Remove all of it? This cannot be undone.") : t("Remove everything Lambek remembers.")}>
          {sure && (
            <button className="button ghost" onClick={() => setSure(false)} autoFocus>
              {t("Cancel")}
            </button>
          )}
          <button
            className="button"
            disabled={Boolean(data) && isEmpty(data)}
            onClick={() => {
              if (sure) ask({ reset: true }, { facts: [], words: [], requests: 0 });
              setSure(!sure);
            }}
          >
            {t("Reset")}
          </button>
        </Row>
      </div>
    </>
  );
}
