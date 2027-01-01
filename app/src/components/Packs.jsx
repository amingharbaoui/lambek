import { useEffect, useRef, useState } from "react";
import { Code, FolderOpen, Package, PackageCheck, PackagePlus, ScrollText, Server, X } from "lucide-react";
import { lambek, openPath } from "../lambek.js";
import { language, t } from "../i18n.js";
import Guide from "./Guide.jsx";

const ICONS = { files: FolderOpen, code: Code, audit: ScrollText, system: Server };

// How often the folder is looked at while the page is open
const LOOK = 2000;

// What the folder of the user's packs last held, kept while the page is closed (as for the servers)
let last = null;

// Read once when the engine is ready, so the page never opens empty
export function preloadPacks() {
  return lambek("userPacks")
    .then((result) => (last = result))
    .catch(() => {});
}

// What the engine says of a pack it could not load, in the language of the app; any other message as it is
const PROBLEMS = [
  [/^This file is not valid JSON: (.*)$/s, "This file is not valid JSON: {0}"],
  [/^This file has no Name\.$/, "This file has no Name."],
  [/^Another of your packs is named '(.*)'\.$/, "Another of your packs is named “{0}”."],
  [/^The action '(.*)' cannot be low risk: (.*) changes something\.$/, "The action “{0}” cannot be low risk: {1} changes something."],
];

function problemOf(error) {
  for (const [pattern, text] of PROBLEMS) {
    const said = pattern.exec(error);
    if (said) return t(text, ...said.slice(1));
  }
  return error;
}

// A pack: its name, and what it is for or why it could not be loaded
function PackRow({ title, summary, problem, icon: Icon = Package, children }) {
  return (
    <div className="setting-row server-row pack-row">
      <Icon size={18} aria-hidden="true" />
      <div className="server-what">
        <b>{title}</b>
        {problem ? <span className="error">{problem}</span> : summary && <span>{summary}</span>}
      </div>
      {children}
    </div>
  );
}

const joined = (folder, ...names) => [folder, ...names].join(folder.includes("\\") ? "\\" : "/");

// How to write a pack: a file to make, a text to paste in it that works as it is, and what to change there
function newPack(path, example) {
  return [
    [t("Create its file in PowerShell. It opens in your editor:"), `New-Item "${joined(path, example.name, "pack.json")}" -Force | Invoke-Item`],
    [t("Paste this example, then save:"), example.text],
    [t("The pack appears above. Try it in the chat:"), example.requests[language] ?? example.requests.en],
    [
      t("Change these parts, then save:"),
      null,
      [
        ["Words", t("what you say in the chat")],
        ["Template", t("the PowerShell to run")],
        ["Commands", t("the commands it may use")],
        ["Risk", t("low if it only reads. With medium or high, Lambek asks first")],
      ],
    ],
  ];
}

// How to start from a pack that came with Lambek: a copy of it, which takes its place once it is changed
function betterPack(path, { name, title, folder }) {
  return [
    [t("Copy the pack {0} in PowerShell. It opens in your editor:", title), `Copy-Item "${folder}" "${joined(path, name)}" -Recurse; Invoke-Item "${joined(path, name, "pack.json")}"`],
    [t("Change it. To add a word, put it in Words and in the Verbs of its action.")],
    [t("Save. Your version replaces the original until you remove it.")],
  ];
}

// What Lambek can do, by pack, then the packs the user writes: folders of files, seen by themselves when one is added,
// changed or taken away. The packs an MCP server makes are on the page of the MCP tools
export default function Packs({ categories, onChanged }) {
  const [own, setOwn] = useState(last);
  const [error, setError] = useState(null);
  // (what the guides start from, kept while one is open: the pack made with it is not to change it on the way)
  const [start, setStart] = useState(null);
  const asking = useRef(false);
  const changed = useRef(onChanged);
  changed.current = onChanged;

  async function ask(params = {}) {
    asking.current = true;
    try {
      const result = await lambek("userPacks", params);
      const moved = result.stamp !== last?.stamp;
      last = result;
      setOwn(result);
      setError(null);
      if (moved) changed.current();
      return result;
    } catch (problem) {
      setError(String(problem));
      return null;
    } finally {
      asking.current = false;
    }
  }

  // (one look at a time: while Lambek works on something else, the next one waits)
  useEffect(() => {
    const look = () => !asking.current && !document.hidden && ask();
    look();
    const timer = setInterval(look, LOOK);
    window.addEventListener("focus", look);
    return () => {
      clearInterval(timer);
      window.removeEventListener("focus", look);
    };
  }, []);

  async function openFolder() {
    const result = await ask({ folder: true });
    if (result) await openPath(result.path);
  }

  // The folder has to be there to copy a pack in it
  async function openGuide(better) {
    const result = better ? await ask({ folder: true }) : last;
    if (result) setStart(result);
  }

  // (a pack with no text in this language is said by its name)
  const titleOf = (name) => categories.find((other) => other.pack === name)?.title ?? name;
  const mine = (own?.packs ?? []).map((pack) => ({
    ...pack,
    title: titleOf(pack.name),
    summary: pack.same ? t("Same as {0}. Change it to use it.", titleOf(pack.same)) : pack.error ? null : categories.find((other) => other.pack === pack.name)?.summary,
  }));
  const given = categories.filter((pack) => !pack.pack.startsWith("mcp-") && !mine.some((other) => !other.error && !other.same && other.name === pack.pack));
  const from = start ?? own;

  return (
    <>
      <div className="settings-card">
        {given.map((pack) => (
          <PackRow key={pack.pack} title={pack.title} summary={pack.summary} icon={ICONS[pack.pack]} />
        ))}
      </div>

      <h4 className="settings-title">{t("Your packs")}</h4>
      <div className="settings-card">
        <div className="setting-row file-row">
          <div className="server-what">
            <b>{t("Folder")}</b>
            <span className="path" title={own?.path}>
              {own?.path}
            </span>
          </div>
          <button className="button" onClick={openFolder}>
            <FolderOpen size={14} /> {t("Open folder")}
          </button>
        </div>

        {error && (
          <div className="setting-row">
            <p className="error">{error}</p>
          </div>
        )}

        {mine.map((pack) => (
          <PackRow key={pack.file} title={pack.title} summary={pack.summary} problem={pack.error && problemOf(pack.error)}>
            <button className="icon-button" onClick={() => ask({ remove: pack.file })} aria-label={t("Remove {0}", pack.title)} title={t("Remove")}>
              <X size={16} />
            </button>
          </PackRow>
        ))}
        {own && mine.length === 0 && <div className="setting-row settings-none">{t("No pack yet.")}</div>}
      </div>

      {own && (
        <>
          <h4 className="settings-title">{t("Add a pack")}</h4>
          <div className="settings-card">
            <Guide icon={PackagePlus} title={t("New pack")} steps={newPack(from.path, from.example)} onOpen={() => openGuide(false)} />
            {from.given && <Guide icon={PackageCheck} title={t("Improve a pack")} steps={betterPack(from.path, { ...from.given, title: titleOf(from.given.name) })} onOpen={() => openGuide(true)} />}
          </div>
        </>
      )}
    </>
  );
}
